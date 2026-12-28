import { z } from "zod";
import type { AiState } from "../adapters/aiCredentialStore";
import type { EligibilityStore } from "../adapters/eligibilityStore";
import { createTransport } from "../adapters/aiTransports";
import { StructuredAiProvider } from "../adapters/structuredAiProvider";
import { aiPolicy, type AiConfig, type AiPolicyMetadata } from "../config/aiConfig";
import { providerIds, providers, type CredentialProvider, type ProviderId } from "../config/providerPolicies";
import { ChatGptLinks, restriction, reconnectMarker } from "./chatgptLinks";
import { chatUnavailable, giftEnded, ownNotAllowed, reconnect, invalidKey, invalidModel, missingKey, unreachable } from "../contracts/aiErrors";
import { DomainError } from "../contracts/errors";
import { seal, unseal } from "./aiCredentials";

const providerSchema = z.enum(providerIds);
const sourceSchema = z.discriminatedUnion("source", [
  z.strictObject({ source: z.literal("system") }),
  z.strictObject({ source: z.literal("own"), provider: z.enum([...providerIds, "chatgpt"]) }),
]);
const credentialSchema = z.strictObject({ apiKey: z.unknown().optional(), model: z.unknown() });
const disclosure = ({ policyVersion, recipients, dataTerms, reviewed }: AiPolicyMetadata) =>
  ({ policyVersion, dataRecipients: recipients, dataTerms, reviewed });
const unavailable = () => new DomainError("ai_own_key_unavailable", "目前無法使用這家供應商的個人金鑰。", 503);
type Reason = "declaration-required" | "age-restricted" | "not-configured" | null;
interface Snapshot extends AiState {
  keys: Map<CredentialProvider, string>;
  createdAt?: string;
  reason: Reason;
}

export class AiSettings {
  readonly chatgpt: ChatGptLinks;
  constructor(private readonly config: AiConfig, private readonly store: EligibilityStore,
    private readonly transport = createTransport, private readonly now: () => number = Date.now,
    private readonly dailyLimit = 30, fetch: typeof globalThis.fetch = globalThis.fetch) {
    this.chatgpt = new ChatGptLinks(config, store, now, fetch);
  }

  publicOptions() {
    return { giftDays: this.config.aiProvider === "demo" ? 0 : this.config.giftDays,
      chatgpt: Boolean(this.config.chatgpt), appLinks: this.config.appLinks };
  }

  private gift(state: Snapshot) {
    const days = this.publicOptions().giftDays;
    if (!days || !state.createdAt) return null;
    const end = Date.parse(state.createdAt) + days * 86400000;
    return { active: this.now() < end, days, endsAt: new Date(end).toISOString(), dailyLimit: this.dailyLimit };
  }

  /** Providers this deployment currently offers, for the public privacy page. */
  offeredProviders(): ProviderId[] { return providerIds.filter(id => this.enabled(id)); }

  private enabled(provider: ProviderId) {
    return Boolean(this.config.encryptionKey && this.config.enabled.includes(provider));
  }

  private requireAccess(state: Snapshot, provider: CredentialProvider) {
    if (state.reason && state.reason !== "not-configured") {
      throw ownNotAllowed();
    }
    if (provider === "chatgpt") {
      if (!this.config.chatgpt) throw chatUnavailable();
      return;
    }
    if (!this.enabled(provider)) throw unavailable();
  }

  private async snapshot(userId: string, mutate?: (state: Snapshot) => void) {
    return this.store.withUserTransaction(userId, async tx => {
      const record = await tx.get(userId);
      const reason = restriction(record, this.config);
      const createdAt = this.publicOptions().giftDays ? await tx.accountCreatedAt?.(userId) : undefined;
      const before = await tx.aiCredentials.read(userId);
      const state: Snapshot = { ...before, createdAt, credentials: new Map(before.credentials), reason, keys: new Map() };
      if (!reason) {
        for (const [provider, row] of state.credentials) {
          const secret = unseal(this.config, userId, row);
          if (!secret || (provider === "chatgpt" && secret.value === reconnectMarker)) continue;
          // Keep only a connection identifier in the ChatGPT snapshot. Resolve tokens after consent and admission.
          state.keys.set(provider, provider === "chatgpt" ? JSON.parse(secret.value).linkId : secret.value);
          if (secret.rotate) state.credentials.set(provider, { ...row, ...seal(this.config.encryptionKey!, userId, provider, secret.value) });
        }
      }
      // Compare the AI actually in use. Deleting the leftover key of a provider that is
      // no longer offered changes nothing for a user already on the system default.
      const previous = this.resolve(state);
      mutate?.(state);
      const current = this.resolve(state);
      const activeChanged = previous.source !== current.source ||
        previous.policy.policyVersion !== current.policy.policyVersion;
      // A round trip A -> B -> A must not revive the old grant. Key rotation alone is immaterial.
      if (activeChanged && record?.aiConsentRevision != null) await tx.save({ ...record, aiConsentRevision: null });
      // Persist only encrypted fields. Plaintext and clients live for this operation only.
      await tx.aiCredentials.save(userId, before, { selected: state.selected, credentials: state.credentials });
      return state;
    });
  }

  private ownPolicy(provider: CredentialProvider, model: string, connectionId?: string) {
    return aiPolicy("own", provider, model, this.config.privacyVersion, undefined, connectionId);
  }

  private resolve(state: Snapshot) {
    const provider = state.selected;
    if (provider === "chatgpt") {
      const row = state.credentials.get(provider)!;
      const supported = providers.openai.models.some(m => m.id === row.model);
      return { source: "own" as const, policy: this.ownPolicy(provider, row.model, state.keys.get(provider)),
        key: this.config.chatgpt && supported && !state.reason ? state.keys.get(provider) : undefined };
    }
    if (provider && !state.reason && this.enabled(provider)) {
      const row = state.credentials.get(provider);
      // A key that can no longer be decrypted, or a retired model, stays "own" and unavailable.
      // Reporting "system" here would hide why requests stop, and never spend the system quota.
      if (row) {
        const supported = providers[provider].models.some(m => m.id === row.model);
        return { source: "own" as const, policy: this.ownPolicy(provider, row.model), key: supported ? state.keys.get(provider) : undefined };
      }
    }
    return { source: "system" as const, policy: this.config.policy, key: this.config.apiKey };
  }

  private settings(state: Snapshot) {
    const { source, policy, key } = this.resolve(state);
    const describe = (p: AiPolicyMetadata, configured: boolean) => ({
      provider: p.provider, providerName: p.providerName, model: p.model,
      available: p.reviewed && (p.provider === "demo" || configured),
    });
    const gift = this.gift(state);
    const system = describe(this.config.policy, Boolean(this.config.apiKey));
    const active = describe(policy, Boolean(key));
    if (gift && !gift.active) {
      system.available = false;
      if (source === "system") active.available = false;
    }
    const row = state.credentials.get("chatgpt");
    const model = providers.openai.models.find(m => m.id === row?.model);
    // Keys are only read for accounts that may use them, so a restricted account is never "connected".
    const connected = Boolean(model && state.keys.has("chatgpt"));
    const needsReconnect = Boolean(row && !state.reason && !connected);
    const unavailableReason = active.available ? null : source === "system" && gift?.active === false
      ? "gift-ended" : policy.provider === "chatgpt" && needsReconnect && this.config.chatgpt ? "reconnect" : "not-configured";
    return {
      source, gift,
      active: { source, ...active, unavailableReason, policy: disclosure(policy) },
      system,
      own: {
        chatgpt: {
          enabled: Boolean(this.config.chatgpt), connected, needsReconnect,
          model: row?.model ?? null, modelName: model?.name ?? null, connectedAt: row?.verifiedAt ?? null,
          policy: disclosure(this.ownPolicy("chatgpt", row?.model ?? providers.openai.models[0].id, state.keys.get("chatgpt"))),
        },
        allowed: !state.reason, reason: state.reason,
        providers: providerIds.map(id => {
          const info = providers[id];
          const row = state.credentials.get(id);
          const value = state.keys.get(id);
          return {
            id, ...info, enabled: this.enabled(id),
            policy: disclosure(this.ownPolicy(id, row?.model ?? info.models[0].id)),
            // Lets a restricted account see and delete a key it can no longer use.
            stored: Boolean(row),
            credential: row && value ? { lastFour: value.slice(-4), model: row.model,
              verifiedAt: row.verifiedAt, updatedAt: row.updatedAt } : null,
          };
        }),
      },
    };
  }

  async get(userId: string) { return this.settings(await this.snapshot(userId)); }
  async policy(userId: string) { return this.resolve(await this.snapshot(userId)).policy; }

  async operation(userId: string) {
    const state = await this.snapshot(userId);
    const { source, policy, key } = this.resolve(state);
    if (policy.provider === "demo") return { source, policy };
    if (source === "system" && this.gift(state)?.active === false) throw giftEnded();
    if (policy.provider === "chatgpt") {
      this.requireAccess(state, "chatgpt");
      if (!key) throw reconnect();
    }
    if (!key && source === "own") throw missingKey();
    if (!key) throw new DomainError("ai_not_configured", "系統 AI 尚未設定，仍可使用手動功能。", 503);
    return { source, policy, provider: new StructuredAiProvider({
      provider: policy.provider, policy, model: policy.model,
      transport: policy.provider === "chatgpt" ? this.chatgpt.transport(userId, key)
        : this.transport(policy.provider, key, source === "own"),
      totalBudgetMs: this.config.totalBudgetMs, maxOutputTokens: this.config.maxOutputTokens,
      logger: event => console.info("futuremint_ai_provider", event),
    }) };
  }

  async select(userId: string, body: unknown) {
    const selection = sourceSchema.parse(body);
    return this.settings(await this.snapshot(userId, state => {
      if (selection.source === "system") { state.selected = null; return; }
      this.requireAccess(state, selection.provider);
      if (!state.keys.has(selection.provider)) throw selection.provider === "chatgpt" ? reconnect() : missingKey();
      state.selected = selection.provider;
    }));
  }

  async remove(userId: string, id: unknown) {
    const provider = providerSchema.parse(id);
    return this.settings(await this.snapshot(userId, state => {
      if (!state.credentials.delete(provider)) throw missingKey();
      state.keys.delete(provider);
      if (state.selected === provider) state.selected = null;
    }));
  }

  async verify(userId: string, id: unknown, action: "save" | "test", body?: unknown) {
    const provider = providerSchema.parse(id);
    const start = await this.snapshot(userId);
    this.requireAccess(start, provider);
    const previous = start.credentials.get(provider);
    const input = action === "save" ? credentialSchema.parse(body) : undefined;
    const apiKey = input?.apiKey === undefined ? start.keys.get(provider) : input.apiKey;
    if (apiKey === undefined) throw missingKey();
    if (typeof apiKey !== "string" || !/^[A-Za-z0-9._~+/=-]{16,512}$/u.test(apiKey)) throw invalidKey();
    const model = input ? input.model : previous?.model;
    if (typeof model !== "string" || !providers[provider].models.some(m => m.id === model)) throw invalidModel();

    // Do not occupy a DB connection while the vendor verifies the key.
    const signal = AbortSignal.timeout(Math.min(this.config.totalBudgetMs, 8000));
    try {
      await Promise.race([
        this.transport(provider, apiKey, true).verify(model, signal),
        new Promise<never>((_, reject) => signal.addEventListener("abort", () => reject(unreachable()), { once: true })),
      ]);
    } catch (error) { throw error instanceof DomainError ? error : unreachable(); }
    return this.settings(await this.snapshot(userId, state => {
      this.requireAccess(state, provider);
      const current = state.credentials.get(provider);
      // Recheck the snapshot before reusing a key. Never resurrect a deleted or replaced secret.
      if (previous && !current) throw missingKey();
      if (input?.apiKey === undefined && (!current || !previous?.iv.equals(current.iv))) throw missingKey();
      const now = new Date().toISOString();
      state.credentials.set(provider, action === "test" ? { ...current!, verifiedAt: now }
        : { provider, model, verifiedAt: now, updatedAt: now, ...seal(this.config.encryptionKey!, userId, provider, apiKey) });
      state.keys.set(provider, apiKey);
    }));
  }
}
