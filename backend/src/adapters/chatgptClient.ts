import { createHash, randomBytes } from "node:crypto";
import { z } from "zod";
import { openAiBaseUrl } from "../config/aiConfig";
import type { ChatGptConfig } from "../config/chatgptConfig";
import { providers } from "../config/providerPolicies";
import { chatLimit, chatUnavailable, connectFailed, notEligible, reconnect, unreachable } from "../contracts/aiErrors";
import { DomainError } from "../contracts/errors";
import { readChatGptStream } from "./chatgptStream";
import type { StructuredRequest } from "./structuredAiProvider";

const issuer = "https://auth.openai.com";
const accounts = issuer + "/api/accounts";
const scope = "openid offline_access resource.invoke chatgpt.tokens.use.direct";
const invalidRefresh = new Set(["invalid_grant", "invalid_refresh_token", "token_expired",
  "refresh_token_expired", "refresh_token_invalidated", "refresh_token_reused"]);
export const digest = (value: string) => createHash("sha256").update(value).digest("base64url");
export const randomCode = () => randomBytes(32).toString("base64url");

const token = z.string().min(1).max(24576).regex(/^[!-~]+$/);
const tokens = z.object({
  access_token: token, refresh_token: token, expires_in: z.number().int().positive().max(31536000),
  token_type: z.string().regex(/^bearer$/i).optional(), scope: z.string().optional(),
});
export interface ChatTokens { access: string; refresh: string; expiresAt: number; }
const hasPermission = (value: string | undefined) => {
  const granted = new Set(value?.split(/\s+/));
  return granted.has("resource.invoke") && granted.has("chatgpt.tokens.use.direct");
};

export class ChatGptClient {
  constructor(readonly config: ChatGptConfig, private readonly fetch: typeof globalThis.fetch,
    private readonly now: () => number) {}

  authorize(state: string, nonce: string, verifier: string) {
    const query = new URLSearchParams({
      response_type: "code", client_id: this.config.clientId, redirect_uri: this.config.callbackUrl,
      scope, resource: openAiBaseUrl, state, nonce, code_challenge: digest(verifier), code_challenge_method: "S256",
    });
    return accounts + "/authorize?" + query;
  }

  private form(path: "token" | "revoke", fields: Record<string, string>, signal: AbortSignal) {
    const { clientId, clientSecret } = this.config;
    const headers = new Headers({ "content-type": "application/x-www-form-urlencoded" });
    const encode = (value: string) => new URLSearchParams({ v: value }).toString().slice(2);
    if (clientSecret) headers.set("authorization", "Basic " +
      Buffer.from(encode(clientId) + ":" + encode(clientSecret)).toString("base64"));
    return this.fetch(accounts + "/oauth/" + path, {
      method: "POST", signal, redirect: "error", headers,
      body: new URLSearchParams({ ...fields, client_id: clientId }),
    });
  }

  async revoke(refresh?: string) {
    if (!refresh) return;
    try {
      const signal = AbortSignal.timeout(1500);
      const response = await this.form("revoke", { token: refresh, token_type_hint: "refresh_token" }, signal);
      void response.body?.cancel().catch(() => undefined);
    } catch { /* Local removal must succeed even if the provider is offline. */ }
  }

  private parseTokens(raw: unknown, initial: boolean): ChatTokens {
    const result = tokens.safeParse(raw);
    if (!result.success) throw initial ? connectFailed() : unreachable();
    const data = result.data;
    if ((initial || data.scope !== undefined) && !hasPermission(data.scope)) throw initial ? notEligible() : reconnect();
    return { access: data.access_token, refresh: data.refresh_token, expiresAt: this.now() + data.expires_in * 1000 };
  }

  async exchange(code: string, verifier: string, nonce: string) {
    const signal = AbortSignal.timeout(10000);
    const response = await this.form("token", { grant_type: "authorization_code", code, code_verifier: verifier,
      redirect_uri: this.config.callbackUrl, resource: openAiBaseUrl }, signal);
    const raw = await response.json();
    if (!response.ok) {
      if (errorCode(raw) === "subscription_sharing_user_not_eligible") throw notEligible();
      throw connectFailed();
    }
    try {
      const { jwtVerify, createLocalJWKSet } = await import("jose");
      const keys = await this.fetch(issuer + "/.well-known/jwks.json", { signal, redirect: "error" });
      if (!keys.ok) throw connectFailed();
      const { payload } = await jwtVerify(raw.id_token, createLocalJWKSet(await keys.json()), {
        algorithms: ["RS256"], issuer, audience: this.config.clientId, currentDate: new Date(this.now()),
        requiredClaims: ["exp", "iat", "nonce", "sub"],
      });
      if (payload.nonce !== nonce || typeof payload.sub !== "string" || !payload.sub.trim() ||
        typeof payload.iat !== "number" || payload.iat > this.now() / 1000 + 5 ||
        ((Array.isArray(payload.aud) && payload.aud.length > 1 || payload.azp !== undefined)
          && payload.azp !== this.config.clientId)) throw connectFailed();
      const granted = this.parseTokens(raw, true);
      const catalog = await this.fetch(openAiBaseUrl + "/models", { signal, redirect: "error",
        headers: { authorization: "Bearer " + granted.access } });
      const body = await catalog.json().catch(() => null);
      if (!catalog.ok) throw providerError(body, catalog.status);
      const model = providers.openai.models.find(m => Array.isArray(body?.models) &&
        body.models.some((entry: { visibility?: string; slug?: string }) => entry?.visibility === "list" && entry.slug === m.id));
      if (!model) throw notEligible();
      return { model: model.id, tokens: granted };
    } catch (error) {
      if (typeof raw?.refresh_token === "string") await this.revoke(raw.refresh_token);
      throw error;
    }
  }

  async refresh(refresh: string, signal: AbortSignal) {
    try {
      const response = await this.form("token", { grant_type: "refresh_token", refresh_token: refresh,
        resource: openAiBaseUrl }, signal);
      const body = await response.json().catch(() => null);
      if (!response.ok) {
        if (response.status >= 500) throw unreachable();
        if (invalidRefresh.has(errorCode(body))) throw reconnect();
        // Here an unexplained 401 rejects this service, not the user's grant. Keep the credentials.
        throw providerError(body, response.status === 401 ? 400 : response.status);
      }
      try { return this.parseTokens(body, false); }
      catch (failure) {
        if (failure instanceof DomainError && failure.code === "ai_chatgpt_reconnect") await this.revoke(body?.refresh_token);
        throw failure;
      }
    } catch (error) { throw error instanceof DomainError ? error : unreachable(); }
  }

  async generate(request: StructuredRequest, signal: AbortSignal, access: string) {
    try {
      const response = await this.fetch(openAiBaseUrl + "/responses", {
        method: "POST", redirect: "error", signal,
        headers: { authorization: "Bearer " + access, "content-type": "application/json" },
        body: JSON.stringify({
          model: request.model, store: false, stream: true,
          instructions: request.messages.filter(m => m.role === "system").map(m => m.content).join("\n"),
          input: request.messages.filter(m => m.role === "user"),
          text: { format: { type: "json_schema", name: request.schemaName, strict: true, schema: request.schema } },
        }),
      });
      if (!response.ok) throw providerError(await response.json().catch(() => null), response.status);
      return await readChatGptStream(response, providerError);
    } catch (error) { throw error instanceof DomainError ? error : unreachable(); }
  }
}

function errorCode(value: unknown): string {
  if (typeof value === "string") return value;
  const body = value as { code?: string; error?: unknown; detail?: unknown } | null;
  return body?.code ?? (body?.error || body?.detail ? errorCode(body.error ?? body.detail) : "");
}
// Problems with this deployment's registration or request. The user's credentials stay valid.
const misconfigured = new Set(["invalid_client", "chatpass_v2_scope_not_authorized",
  "subscription_sharing_route_not_supported", "subscription_sharing_unsupported_capability"]);
function providerError(body: unknown, status?: number) {
  const code = errorCode(body);
  if (misconfigured.has(code)) return chatUnavailable();
  if (status === 401 || code === "subscription_sharing_invalid_user") return reconnect();
  if (code === "subscription_sharing_usage_limit_exceeded") return chatLimit();
  if (status === 403 || code === "subscription_sharing_user_not_eligible") return notEligible();
  // Repeating a rejected request cannot succeed. Only timeouts, conflicts and rate limits are temporary.
  if (status && status >= 400 && status < 500 && ![408, 409, 425, 429].includes(status)) return chatUnavailable();
  return unreachable();
}
