import { z } from "zod";
import type { AiState } from "../adapters/aiCredentialStore";
import type { EligibilityStore } from "../adapters/eligibilityStore";
import { createTransport } from "../adapters/aiTransports";
import { StructuredAiProvider } from "../adapters/structuredAiProvider";
import { aiPolicy, type AiConfig, type AiPolicyMetadata } from "../config/aiConfig";
import { providerIds, providers, type ProviderId } from "../config/providerPolicies";
import { invalidKey, invalidModel, missingKey, unreachable } from "../contracts/aiErrors";
import { DomainError } from "../contracts/errors";
import { servicePolicyVersion, type EligibilityRecord } from "../contracts/servicePolicy";
import { seal, unseal } from "./aiCredentials";

const providerSchema = z.enum(providerIds);
const sourceSchema = z.discriminatedUnion("source", [
  z.strictObject({ source: z.literal("system") }),
  z.strictObject({ source: z.literal("own"), provider: providerSchema }),
]);
const credentialSchema = z.strictObject({ apiKey: z.unknown().optional(), model: z.unknown() });
const disclosure = ({ policyVersion, recipients, dataTerms, reviewed }: AiPolicyMetadata) =>
  ({ policyVersion, dataRecipients: recipients, dataTerms, reviewed });
const unavailable = () => new DomainError("ai_own_key_unavailable", "目前無法使用這家供應商的個人金鑰。", 503);
type Reason = "declaration-required" | "age-restricted" | "not-configured" | null;
interface Snapshot extends AiState {
  keys: Map<ProviderId, string>;
  reason: Reason;
}

export class AiSettings {
  constructor(private readonly config: AiConfig, private readonly store: EligibilityStore,
    private readonly transport = createTransport) {}

  private restriction(record: EligibilityRecord | null): Reason {
    if (!record || record.policyVersion !== servicePolicyVersion) return "declaration-required";
    if (record.ageBand !== "18-plus" || record.guardianStatus !== "not-required") return "age-restricted";
    if (!this.config.encryptionKey) return "not-configured";
    return null;
  }

  /** Providers this deployment currently offers, for the public privacy page. */
  offeredProviders(): ProviderId[] { return providerIds.filter(id => this.enabled(id)); }

  private enabled(provider: ProviderId) {
    return Boolean(this.config.encryptionKey && this.config.enabled.includes(provider));
  }

  private requireAccess(state: Snapshot, provider: ProviderId) {
    if (state.reason && state.reason !== "not-configured") {
      throw new DomainError("ai_own_key_not_allowed", "僅完成服務聲明的成年人可使用自己的 API 金鑰。", 403);
    }
    if (!this.enabled(provider)) throw unavailable();
  }

  private async snapshot(userId: string, mutate?: (state: Snapshot) => void) {
    return this.store.withUserTransaction(userId, async tx => {
      const record = await tx.get(userId);
      const reason = this.restriction(record);
      const before = await tx.aiCredentials.read(userId);
      const state: Snapshot = { ...before, credentials: new Map(before.credentials), reason, keys: new Map() };
      if (!reason) {
        for (const [provider, row] of state.credentials) {
          const secret = unseal(this.config, userId, row);
          if (!secret) continue;
          state.keys.set(provider, secret.value);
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

  private ownPolicy(provider: ProviderId, model: string) {
    return aiPolicy("own", provider, model, this.config.privacyVersion);
  }

  private resolve(state: Snapshot) {
    const provider = state.selected;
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
    return {
      source,
      active: { source, ...describe(policy, Boolean(key)), policy: disclosure(policy) },
      system: describe(this.config.policy, Boolean(this.config.apiKey)),
      own: {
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
    if (!key && source === "own") throw missingKey();
    if (!key) throw new DomainError("ai_not_configured", "系統 AI 尚未設定，仍可使用手動功能。", 503);
    return { source, policy, provider: new StructuredAiProvider({
      provider: policy.provider, policy, model: policy.model,
      transport: this.transport(policy.provider, key, source === "own"),
      totalBudgetMs: this.config.totalBudgetMs, maxOutputTokens: this.config.maxOutputTokens,
      logger: event => console.info("futuremint_ai_provider", event),
    }) };
  }

  async select(userId: string, body: unknown) {
    const selection = sourceSchema.parse(body);
    return this.settings(await this.snapshot(userId, state => {
      if (selection.source === "system") { state.selected = null; return; }
      this.requireAccess(state, selection.provider);
      if (!state.keys.has(selection.provider)) throw missingKey();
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
