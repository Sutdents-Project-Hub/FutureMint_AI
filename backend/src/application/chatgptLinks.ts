import { z } from "zod";
import { ChatGptClient, digest, randomCode, type ChatTokens } from "../adapters/chatgptClient";
import type { AiState, Credential, LinkAttempt } from "../adapters/aiCredentialStore";
import type { EligibilityStore } from "../adapters/eligibilityStore";
import type { AiTransport } from "../adapters/structuredAiProvider";
import type { AiConfig } from "../config/aiConfig";
import { chatUnavailable, connectExpired, connectFailed, invalidOutput, ownNotAllowed, reconnect, unreachable } from "../contracts/aiErrors";
import { DomainError } from "../contracts/errors";
import { servicePolicyVersion, type EligibilityRecord } from "../contracts/servicePolicy";
import { seal, unseal } from "./aiCredentials";

export function restriction(record: EligibilityRecord | null, config: AiConfig) {
  if (!record || record.policyVersion !== servicePolicyVersion) return "declaration-required";
  if (record.ageBand !== "18-plus" || record.guardianStatus !== "not-required") return "age-restricted";
  if (!config.encryptionKey) return "not-configured";
  return null;
}

type Grant = { model: string; tokens: ChatTokens };
type Session = ChatTokens & { linkId: string };
const callbackSchema = z.object({
  state: z.string().regex(/^[\w-]{43}$/), code: z.string().min(1).max(4096).optional(),
  error: z.string().optional(), client_id: z.string().optional(),
});
export const reconnectMarker = JSON.stringify({ needsReconnect: true });

export class ChatGptLinks {
  private readonly client?: ChatGptClient;
  constructor(private readonly config: AiConfig, private readonly store: EligibilityStore,
    private readonly now: () => number, fetch: typeof globalThis.fetch) {
    if (config.chatgpt) this.client = new ChatGptClient(config.chatgpt, fetch, now);
  }

  private enabled() {
    if (!this.client) throw chatUnavailable();
    return this.client;
  }
  private iso(afterMs = 0) { return new Date(this.now() + afterMs).toISOString(); }
  private encrypted(id: string, data: object) {
    return seal(this.config.encryptionKey!, id, "chatgpt-attempt", JSON.stringify(data));
  }
  private pending(id: string, row?: LinkAttempt): Grant | undefined {
    if (row?.phase !== "complete") return;
    const value = unseal(this.config, id, { ...row, provider: "chatgpt-attempt" })?.value;
    if (value) return JSON.parse(value);
  }
  private session(id: string, state: AiState): Session | undefined {
    const row = state.credentials.get("chatgpt");
    const value = row && unseal(this.config, id, row)?.value;
    if (value && value !== reconnectMarker) return JSON.parse(value);
  }
  private credential(id: string, model: string, session: Session | null, connectedAt: string): Credential {
    const value = session ? JSON.stringify(session) : reconnectMarker;
    return { provider: "chatgpt", model, verifiedAt: connectedAt, updatedAt: this.iso(),
      ...seal(this.config.encryptionKey!, id, "chatgpt", value) };
  }

  async authorize(id: string, bearer: string, body: unknown) {
    const client = this.enabled();
    z.strictObject({}).parse(body);
    const state = randomCode(), nonce = randomCode(), verifier = randomCode();
    const expiresAt = this.iso(600000);
    const previous = await this.store.withUserTransaction(id, async tx => {
      if (restriction(await tx.get(id), this.config)) throw ownNotAllowed();
      const old = this.pending(id, await tx.aiCredentials.attempt(id));
      await tx.aiCredentials.setAttempt(id, { phase: "authorize", lookupHash: digest(state), sessionHash: digest(bearer),
        expiresAt, ...this.encrypted(id, { nonce, verifier }) });
      return old;
    });
    if (previous) await client.revoke(previous.tokens.refresh);
    return { authorizationUrl: client.authorize(state, nonce, verifier), returnUrl: client.config.returnUrl, expiresAt };
  }

  async callback(query: unknown) {
    const client = this.enabled();
    const redirect = (error: "failed" | "cancelled" | "not_eligible") => client.config.returnUrl + "?error=" + error;
    const parsed = callbackSchema.safeParse(query);
    if (!parsed.success) return redirect("failed");
    const { state, code, error, client_id } = parsed.data;
    const hash = digest(state);
    let grant: Grant | undefined;
    try {
      const id = await this.store.aiCredentials.findOwner(hash);
      if (!id) return redirect("failed");
      // Commit consumption before contacting OpenAI. A newer attempt or disconnect supersedes this marker.
      const challenge = await this.store.withUserTransaction(id, async tx => {
        const row = await tx.aiCredentials.attempt(id);
        if (row?.phase !== "authorize" || row.lookupHash !== hash) return;
        await tx.aiCredentials.setAttempt(id);
        if (row.expiresAt <= this.iso() || restriction(await tx.get(id), this.config) ||
          (client_id !== undefined && client_id !== client.config.clientId)) return;
        if (error === "subscription_sharing_user_not_eligible") return "not_eligible" as const;
        if (error !== undefined || !code) return error === "access_denied" ? "cancelled" as const : undefined;
        const sealed = unseal(this.config, id, { ...row, provider: "chatgpt-attempt" });
        if (!sealed) return;
        await tx.aiCredentials.setAttempt(id, { ...row, phase: "exchange", ...this.encrypted(id, {}) });
        return JSON.parse(sealed.value) as { nonce: string; verifier: string };
      });
      if (typeof challenge === "string") return redirect(challenge);
      if (!challenge || !code) return redirect("failed");
      grant = await client.exchange(code, challenge.verifier, challenge.nonce);
      const oneTime = randomCode();
      await this.store.withUserTransaction(id, async tx => {
        const marker = await tx.aiCredentials.attempt(id);
        if (marker?.phase !== "exchange" || marker.lookupHash !== hash || marker.expiresAt <= this.iso() ||
          restriction(await tx.get(id), this.config)) throw connectExpired();
        await tx.aiCredentials.setAttempt(id, { ...marker, phase: "complete", lookupHash: digest(oneTime),
          expiresAt: this.iso(300000), ...this.encrypted(id, grant!) });
      });
      return client.config.returnUrl + "?code=" + oneTime;
    } catch (failure) {
      if (grant) await client.revoke(grant.tokens.refresh);
      return redirect(failure instanceof DomainError && failure.code === "ai_chatgpt_not_eligible" ? "not_eligible" : "failed");
    }
  }

  async complete(id: string, bearer: string, body: unknown) {
    const client = this.enabled();
    const input = z.strictObject({ code: z.string().min(1).max(256) }).safeParse(body);
    if (!input.success) throw connectFailed();
    const result = await this.store.withUserTransaction(id, async tx => {
      const record = await tx.get(id);
      const restricted = restriction(record, this.config);
      const row = await tx.aiCredentials.attempt(id);
      if (row?.phase !== "complete" || row.lookupHash !== digest(input.data.code) || row.sessionHash !== digest(bearer)) {
        throw restricted ? ownNotAllowed() : connectExpired();
      }
      const grant = this.pending(id, row);
      await tx.aiCredentials.setAttempt(id);
      if (!record || restricted || !grant || row.expiresAt <= this.iso()) {
        return { failure: restricted ? ownNotAllowed() : connectExpired(), revoke: grant?.tokens.refresh };
      }
      const before = await tx.aiCredentials.read(id);
      const old = this.session(id, before);
      const next = this.credential(id, grant.model, { ...grant.tokens, linkId: randomCode() }, this.iso());
      await tx.aiCredentials.save(id, before, { selected: "chatgpt", credentials: new Map(before.credentials).set("chatgpt", next) });
      // Reconnecting the same model can still select a different OpenAI account.
      await tx.save({ ...record, aiConsentRevision: null });
      return { revoke: old?.refresh !== grant.tokens.refresh ? old?.refresh : undefined };
    });
    await client.revoke(result.revoke);
    if (result.failure) throw result.failure;
  }

  /** Also available while the feature is off, so stored credentials can always be removed. */
  async disconnect(id: string) {
    const client = this.client;
    await this.store.withUserTransaction(id, async tx => {
      const before = await tx.aiCredentials.read(id);
      const pending = this.pending(id, await tx.aiCredentials.attempt(id));
      await Promise.all([client?.revoke(this.session(id, before)?.refresh), client?.revoke(pending?.tokens.refresh)]);
      await tx.aiCredentials.setAttempt(id);
      const credentials = new Map(before.credentials);
      credentials.delete("chatgpt");
      const active = before.selected === "chatgpt";
      await tx.aiCredentials.save(id, before, { selected: active ? null : before.selected, credentials });
      const record = await tx.get(id);
      if (active && record) await tx.save({ ...record, aiConsentRevision: null });
    });
  }

  async cleanup() {
    const owners = await this.store.aiCredentials.expiredOwners(this.iso());
    const removeExpired = async (id: string) => {
      const expired = await this.store.withUserTransaction(id, async tx => {
        const row = await tx.aiCredentials.attempt(id);
        if (!row || row.expiresAt > this.iso()) return;
        await tx.aiCredentials.setAttempt(id);
        return this.pending(id, row);
      });
      if (expired) await this.client?.revoke(expired.tokens.refresh);
    };
    // Bound the number of simultaneous revocations and release DB locks before waiting on the network.
    for (let i = 0; i < owners.length; i += 5) await Promise.all(owners.slice(i, i + 5).map(removeExpired));
  }

  private async update(id: string, before: AiState, tx: EligibilityStore, session: Session | null) {
    const row = before.credentials.get("chatgpt")!;
    const next = this.credential(id, row.model, session, row.verifiedAt);
    await tx.aiCredentials.save(id, before, { selected: before.selected, credentials: new Map(before.credentials).set("chatgpt", next) });
  }

  private async access(id: string, linkId: string, signal: AbortSignal) {
    const client = this.enabled();
    // SELECT ... FOR UPDATE spans only the bounded refresh, never Responses streaming.
    // Return an invalidation result so COMMIT happens before throwing reconnect.
    const session = await this.store.withUserTransaction(id, async tx => {
      signal.throwIfAborted();
      const record = await tx.get(id);
      if (restriction(record, this.config)) throw ownNotAllowed();
      const before = await tx.aiCredentials.read(id);
      const current = this.session(id, before);
      if (before.selected !== "chatgpt" || !current || current.linkId !== linkId) throw reconnect();
      if (current.expiresAt - this.now() >= 300000) return current;
      try {
        const next = { ...await client.refresh(current.refresh, signal), linkId };
        await this.update(id, before, tx, next);
        return next;
      } catch (failure) {
        if (!(failure instanceof DomainError) || failure.code !== "ai_chatgpt_reconnect") throw failure;
        await this.update(id, before, tx, null);
      }
    });
    if (!session) throw reconnect();
    return session;
  }

  transport(id: string, linkId: string): Pick<AiTransport, "generate"> {
    const client = this.enabled();
    return { generate: async (request, { signal }) => {
      let session: Session | undefined;
      try {
        session = await this.access(id, linkId, signal);
        const result = await client.generate(request, signal, session.access);
        if (result.text.includes(session.access) || result.text.includes(session.refresh)) throw invalidOutput();
        return result;
      } catch (error) {
        if (session && error instanceof DomainError && error.code === "ai_chatgpt_reconnect") {
          await this.store.withUserTransaction(id, async tx => {
            const before = await tx.aiCredentials.read(id);
            const current = this.session(id, before);
            if (current?.linkId === linkId && current.access === session!.access) await this.update(id, before, tx, null);
          });
        }
        throw error instanceof DomainError ? error : unreachable();
      }
    } };
  }
}
