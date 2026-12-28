import { createHash, randomUUID } from "node:crypto";
import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it, vi } from "vitest";
import type { EligibilityStore } from "../../src/adapters/eligibilityStore";
import { AiSettings } from "../../src/application/aiSettings";
import type { AiConfig } from "../../src/config/aiConfig";
import { servicePolicyVersion } from "../../src/contracts/servicePolicy";
import { createRuntime } from "../../src/http/runtime";
import { buildServer } from "../../src/http/server";
import { FakePlan, clientId, formUrl, issuer, origin, planEnv, question, resource, scope, sse } from "../fixtures/chatgpt";

const apps: FastifyInstance[] = [];
const path = "/api/ai/chatgpt";
const settings = "/api/ai/settings";
const callback = "/oauth/chatgpt/callback";
const consent = "/api/privacy/ai-consent";
const password = "synthetic-password-2026";
const secret = "synthetic-secret";
const selection = { source: "own", provider: "chatgpt" };
afterEach(async () => {
  await Promise.all(apps.splice(0).map(app => app.close()));
  vi.unstubAllEnvs(); vi.unstubAllGlobals(); vi.restoreAllMocks();
});

async function fixture(env: Record<string,string> = {}, ageBand: "18-plus" | "15-17" = "18-plus") {
  const plan = new FakePlan();
  for (const [name, value] of Object.entries({ ...planEnv, ...env })) vi.stubEnv(name, value);
  vi.stubGlobal("fetch", plan.fetch);
  const runtime = createRuntime(plan.now);
  const logs: string[] = [];
  vi.spyOn(console, "info").mockImplementation((...args) => { logs.push(JSON.stringify(args)); });
  const app = await buildServer({ runtime, logger: true, logStream: { write: line => { logs.push(line); } } });
  apps.push(app);
  const register = () => runtime.authService.register({ email: randomUUID() + "@example.com", password,
    ageDeclaration: { ageBand, accepted: true, policyVersion: servicePolicyVersion } });
  const { account, token } = await register();
  const call = async (method: "GET" | "POST" | "PUT" | "DELETE", url: string, payload?: object, session = token) => {
    const res = await app.inject({ method, url, headers: { authorization: "Bearer " + session }, payload });
    expect(res.body).not.toMatch(/private-access-|private-refresh-|new-access-|new-refresh-|synthetic-secret|synthetic-identity|eyJhbGci/);
    return { status: res.statusCode, ...res.json() };
  };
  const start = async () => {
    const result = await call("POST", path + "/authorize", {});
    expect(result.status).toBe(200);
    expect(result.data).toEqual({ authorizationUrl: expect.any(String), expiresAt: new Date(plan.time + 600000).toISOString(),
      returnUrl: origin + "/app/chatgpt" });
    const url = new URL(result.data.authorizationUrl);
    expect(url.origin + url.pathname).toBe(issuer + "/api/accounts/authorize");
    const params = url.searchParams;
    plan.nonce = params.get("nonce")!;
    return params;
  };
  const back = async (params: URLSearchParams, extra = "code=private-upstream-code") => {
    const result = await app.inject({ url: callback + "?state=" + params.get("state") + "&" + extra });
    expect(result.statusCode).toBe(302);
    expect(result.headers).toMatchObject({ "cache-control": "no-store", "referrer-policy": "no-referrer" });
    expect(JSON.stringify([result.body, result.headers])).not.toMatch(/private-|sensitive-detail|eyJhbGci/);
    const url = new URL(result.headers.location!);
    expect(url.origin + url.pathname).toBe(origin + "/app/chatgpt");
    return Object.fromEntries(url.searchParams);
  };
  const complete = (code: string, session = token) => call("POST", path + "/complete", { code }, session);
  const grant = async () => {
    const current = await call("GET", settings);
    expect((await call("PUT", consent, { granted: true, policyVersion: current.data.active.policy.policyVersion })).data.granted).toBe(true);
  };
  const link = async () => {
    const result = await complete((await back(await start())).code);
    expect(result.status).toBe(200);
    await grant();
  };
  const coach = () => call("POST", "/api/coach/chat", question);
  const internals = runtime.aiSettings as unknown as { config: AiConfig; store: EligibilityStore };
  return { plan, runtime, app, token, logs, account, register, start, back, complete, call, grant, link, coach, internals };
}

describe("ChatGPT through the website backend", () => {
  it("binds both single-use steps to the initiating session and protects tokens, logs, consent and exports", async () => {
    const { plan, account, token, runtime, logs, start, back, complete, call, register, grant, coach } =
      await fixture({ CHATGPT_OAUTH_CLIENT_SECRET: secret });
    await grant();
    const params = await start();
    expect(Object.fromEntries(params)).toEqual({
      client_id: clientId, response_type: "code", scope, redirect_uri: origin + callback, resource,
      state: expect.any(String), nonce: expect.any(String), code_challenge: expect.any(String), code_challenge_method: "S256",
    });
    const { code } = await back(params);
    expect(code).toMatch(/^[\w-]{43}$/);
    expect(await back(params)).toEqual({ error: "failed" });
    expect(plan.exchanges).toBe(1);
    expect((await call("GET", settings)).data.source).toBe("system");
    expect((await call("GET", consent)).data.granted).toBe(true);
    const other = await register();
    const anotherSession = await runtime.authService.login({ email: account.email, password });
    for (const session of [other.token, anotherSession.token]) {
      for (const value of [code, "x".repeat(43)]) expect(await complete(value, session)).toMatchObject({ status: 409, code: "ai_chatgpt_connect_expired" });
    }
    const linked = await complete(code);
    expect(linked.data).toMatchObject({ source: "own", active: { available: true, provider: "chatgpt",
      providerName: "ChatGPT", model: "gpt-6.1-terra", unavailableReason: null },
      own: { chatgpt: { enabled: true, connected: true, needsReconnect: false, modelName: "GPT-6.1 Terra",
        connectedAt: new Date(plan.time).toISOString(), policy: { dataRecipients: ["OpenAI"], reviewed: true } } } });
    expect(linked.data.own.providers).toHaveLength(4);
    expect((await call("GET", settings)).data).toEqual(linked.data);
    expect(await complete(code)).toMatchObject({ status: 409, code: "ai_chatgpt_connect_expired" });
    expect(await coach()).toMatchObject({ status: 403, code: "ai_consent_required" });
    await grant();
    expect((await coach()).data).toMatchObject({ source: "openai-ai", provider: "chatgpt" });
    await call("GET", "/api/privacy/export");
    const [exchange, , models, response] = plan.fetch.mock.calls;
    expect(exchange[0]).toBe(formUrl + "token");
    expect(new Headers(exchange[1].headers).get("authorization")).toBe("Basic " + Buffer.from(clientId + ":" + secret).toString("base64"));
    const body = new URLSearchParams(exchange[1].body as string);
    expect(body.has("client_secret")).toBe(false);
    expect(body.get("redirect_uri")).toBe(origin + callback);
    expect(createHash("sha256").update(body.get("code_verifier")!).digest("base64url")).toBe(params.get("code_challenge"));
    for (const [, init] of [models, response]) expect(new Headers(init.headers).get("authorization")).toBe("Bearer private-access-1");
    expect(JSON.parse(response[1].body as string)).toEqual({ store: false, stream: true, model: "gpt-6.1-terra",
      instructions: expect.any(String), input: [{ role: "user", content: expect.any(String) }],
      text: { format: { type: "json_schema", strict: true, name: expect.any(String), schema: expect.any(Object) } } });
    await call("PUT", settings + "/source", { source: "system" });
    expect((await call("PUT", settings + "/source", selection)).data.active.provider).toBe("chatgpt");
    await grant();
    const reconnected = await complete((await back(await start())).code);
    expect(reconnected.data.active.policy.policyVersion).not.toBe(linked.data.active.policy.policyVersion);
    expect((await call("GET", consent)).data.granted).toBe(false);
    expect(await call("PUT", consent, { granted: true, policyVersion: linked.data.active.policy.policyVersion }))
      .toMatchObject({ status: 409, code: "ai_policy_changed" });
    expect(plan.revoked).toEqual(["private-refresh-1"]);
    plan.revokeFails = true;
    expect((await call("DELETE", path)).data).toMatchObject({ source: "system", own: { chatgpt: { connected: false } } });
    expect(plan.revoked.at(-1)).toBe("private-refresh-2");
    for (const [, init] of plan.fetch.mock.calls) expect(init).toMatchObject({ redirect: "error", signal: expect.any(AbortSignal) });
    for (const value of [secret, token, params.get("state")!, params.get("nonce")!, code, "private-", "eyJhbGci"]) expect(logs.join("")).not.toContain(value);
  });

  it.each(["nonce","audience","issuer","signature","expiration","scope","invoke","models"])("rejects invalid %s and revokes uncommitted credentials", async field => {
    const { start, back, plan, call } = await fixture();
    const params = await start();
    if (field === "nonce") plan.nonce = "bad";
    if (field === "audience") plan.audience = "bad";
    if (field === "issuer") plan.issuer = "bad";
    if (field === "signature") plan.signatureValid = false;
    if (field === "expiration") plan.jwtLifetime = -1;
    if (field === "scope") plan.scope = "resource.invoke";
    if (field === "invoke") plan.scope = "chatgpt.tokens.use.direct";
    if (field === "models") plan.models = [];
    expect(await back(params)).toEqual({ error: ["scope","invoke","models"].includes(field) ? "not_eligible" : "failed" });
    expect(plan.revoked).toEqual(["private-refresh-1"]);
    expect((await call("GET", settings)).data.own.chatgpt.connected).toBe(false);
  });

  it("supersedes stale attempts, consumes cancellation and enforces both expiry boundaries", async () => {
    const { plan, start, back, complete, runtime, logs } = await fixture();
    const stale = await start(), fresh = await start();
    for (const key of ["nonce","state","code_challenge"]) expect(stale.get(key)).not.toBe(fresh.get(key));
    expect(await back(stale)).toEqual({ error: "failed" });
    expect(await back(fresh, "error=access_denied&error_description=sensitive-detail")).toEqual({ error: "cancelled" });
    expect(await back(fresh)).toEqual({ error: "failed" });
    const expired = await start();
    plan.time += 600000;
    expect(await back(expired)).toEqual({ error: "failed" });
    expect(plan.exchanges).toBe(0);
    const { code } = await back(await start());
    plan.time += 300000;
    expect(await complete(code)).toMatchObject({ status: 409, code: "ai_chatgpt_connect_expired" });
    await back(await start());
    plan.time += 300000;
    await runtime.maintenance!();
    expect(plan.revoked).toEqual(["private-refresh-1","private-refresh-2"]);
    expect(logs.join("")).not.toContain("sensitive-detail");
  });

  it("revokes a late successful exchange when the owner disconnects before it returns", async () => {
    const { plan, start, back, call } = await fixture();
    const entered = Promise.withResolvers<void>(), resume = Promise.withResolvers<void>();
    const original = plan.fetch.getMockImplementation()!;
    plan.fetch.mockImplementation(async (url, init) => {
      if (url === resource + "/models") { entered.resolve(); await resume.promise; }
      return original(url, init);
    });
    const pending = back(await start());
    await entered.promise;
    const disconnected = await call("DELETE", path);
    resume.resolve();
    expect(disconnected.status).toBe(200);
    expect(await pending).toEqual({ error: "failed" });
    expect(plan.revoked).toEqual(["private-refresh-1"]);
    expect((await call("GET", settings)).data.own.chatgpt.connected).toBe(false);
  });

  it("rejects malformed completion and maps an explicit grant refusal without echoing provider text", async () => {
    const { plan, start, back, call } = await fixture();
    expect(await call("POST", path + "/complete", {})).toMatchObject({ status: 422, code: "ai_chatgpt_connect_failed" });
    const params = await start();
    expect(await back(params, "error=subscription_sharing_user_not_eligible&error_description=sensitive-detail"))
      .toEqual({ error: "not_eligible" });
    expect(await back(params)).toEqual({ error: "failed" });
    expect(await back(await start(), "code=private-upstream-code&client_id=oaiapp_other")).toEqual({ error: "failed" });
    expect(plan.fetch).not.toHaveBeenCalled();
  });

  it("protects private endpoints, blocks minors and rate-limits callbacks", async () => {
    const { app, plan, call } = await fixture({}, "15-17");
    for (const [method, url] of [["POST", path + "/authorize"],["POST", path + "/complete"],["DELETE", path]] as const) {
      expect((await app.inject({ method, url })).statusCode).toBe(401);
    }
    for (const result of [await call("POST", path + "/authorize", {}), await call("POST", path + "/complete", { code: "unknown" }),
      await call("PUT", settings + "/source", selection)]) expect(result).toMatchObject({ status: 403, code: "ai_own_key_not_allowed" });
    for (let i = 0; i < 10; i++) expect((await app.inject({ url: callback })).statusCode).toBe(302);
    expect((await app.inject({ url: callback })).statusCode).toBe(429);
    expect(plan.fetch).not.toHaveBeenCalled();
  });

  it("checks the password before revocation and erases the account despite remote failure", async () => {
    const { plan, link, call } = await fixture();
    await link();
    plan.revokeFails = true;
    expect((await call("DELETE", "/api/auth/account", { password: "bad-password-2026" })).status).toBe(401);
    expect(plan.revoked).toEqual([]);
    expect((await call("DELETE", "/api/auth/account", { password })).status).toBe(200);
    expect(plan.revoked).toEqual(["private-refresh-1"]);
    expect((await call("GET", settings)).status).toBe(401);
  });

  it("serves verified HTTPS associations and a script-free fallback without echoing any query data", async () => {
    const fingerprint = Array(32).fill("BC").join(":");
    const { app, logs } = await fixture({ APP_LINK_ANDROID_PACKAGE: "org.synthetic.app", APP_LINK_ANDROID_CERT_SHA256: fingerprint });
    const apple = await app.inject({ url: "/.well-known/apple-app-site-association" });
    const android = await app.inject({ url: "/.well-known/assetlinks.json" });
    for (const response of [apple,android]) {
      expect(response.statusCode).toBe(200);
      expect(response.headers["content-type"]).toContain("application/json");
      expect(response.headers.location).toBeUndefined();
    }
    expect(apple.json()).toEqual({ applinks: { details: [{ appIDs: [planEnv.APP_LINK_APPLE_APP_IDS],
      components: [{ "/": "/app/chatgpt" }] }] }, webcredentials: { apps: [planEnv.APP_LINK_APPLE_APP_IDS] } });
    expect(android.json()[0].target).toMatchObject({ package_name: "org.synthetic.app", sha256_cert_fingerprints: [fingerprint] });
    const page = await app.inject({ url: "/app/chatgpt?code=sensitive-code&error=sensitive-error" });
    expect(page.headers).toMatchObject({ "cache-control": "no-store", "referrer-policy": "no-referrer" });
    expect(page.body).toContain("請回到 FutureMint AI 重新連結");
    expect(page.body).toContain("Return to FutureMint AI");
    expect(page.body + logs.join("")).not.toMatch(/sensitive-|<script/);
    for (const url of ["/privacy","/support"]) {
      expect((await app.inject({ url })).body).toMatch(/30 天.*加密保存存取憑證.*ChatGPT/);
      expect((await app.inject({ url: url + "?lang=en" })).body).toMatch(/30 days.*encrypted access credentials.*ChatGPT/);
    }
    expect((await app.inject({ url: "/privacy" })).body).toContain("ChatGPT 連結（選用）");
    expect((await app.inject({ url: "/privacy?lang=en" })).body).toContain("ChatGPT connection (optional)");
  });

  it.each([
    ["subscription_sharing_usage_limit_exceeded",429,"ai_chatgpt_limit"],
    ["subscription_sharing_user_not_eligible",403,"ai_chatgpt_not_eligible"],
    ["subscription_sharing_invalid_user",409,"ai_chatgpt_reconnect"],
    ["subscription_sharing_unsupported_capability",503,"ai_chatgpt_unavailable"],
    ["unavailable",503,"ai_provider_unreachable"],
  ] as const)("maps %s before and after opening the stream", async (code, status, expected) => {
    const { plan, link, coach, call } = await fixture();
    await link();
    const error = { code, message: "private-access-1" };
    plan.reply = () => Response.json({ detail: error }, { status: code === "unavailable" ? 503 : 400 });
    const count = plan.fetch.mock.calls.length;
    const retryable = expected === "ai_provider_unreachable";
    expect(await coach()).toMatchObject({ status, code: expected, retryable });
    expect(plan.fetch.mock.calls).toHaveLength(count + 1);
    if (status === 409) await link();
    plan.reply = () => sse({ type: "response.failed", response: { error } });
    expect(await coach()).toMatchObject({ status, code: expected, retryable });
    expect((await call("GET", settings)).data.active).toMatchObject({
      provider: "chatgpt", available: status !== 409, unavailableReason: status === 409 ? "reconnect" : null });
  });

  it("accepts no stale 401 credentials and never falls back to the system key", async () => {
    const { plan, link, coach, call } = await fixture();
    await link();
    plan.reply = () => Response.json({ detail: "rejected" }, { status: 401 });
    expect(await coach()).toMatchObject({ status: 409, code: "ai_chatgpt_reconnect" });
    const count = plan.fetch.mock.calls.length;
    expect(await coach()).toMatchObject({ status: 409, code: "ai_chatgpt_reconnect" });
    expect(plan.fetch.mock.calls).toHaveLength(count);
    expect((await call("GET", settings)).data).toMatchObject({ source: "own", own: { chatgpt: { needsReconnect: true } } });
  });

  it.each(["invalid_grant", "invalid_refresh_token", "token_expired", "refresh_token_expired",
    "refresh_token_invalidated", "refresh_token_reused"])("clears invalid refresh tokens on %s", async error => {
    const { plan, call, link, coach } = await fixture();
    plan.lifetime = 299;
    await link();
    plan.refreshFailure = () => Response.json({ error }, { status: 400 });
    expect(await coach()).toMatchObject({ status: 409, code: "ai_chatgpt_reconnect" });
    expect((await call("GET", settings)).data).toMatchObject({ source: "own",
      active: { provider: "chatgpt", available: false, unavailableReason: "reconnect" },
      own: { chatgpt: { connected: false, needsReconnect: true } } });
    await call("DELETE", path);
    expect(plan.revoked).toEqual([]);
  });

  it("preserves refresh credentials across temporary failures and updates only below five minutes", async () => {
    const { plan, link, coach } = await fixture();
    plan.lifetime = 300;
    await link();
    expect((await coach()).status).toBe(200);
    expect(plan.refreshes).toEqual([]);
    plan.time++;
    plan.refreshFailure = () => Response.json({ detail: "overloaded" }, { status: 503 });
    expect(await coach()).toMatchObject({ status: 503, code: "ai_provider_unreachable", retryable: true });
    plan.refreshFailure = () => { throw new Error("offline"); };
    expect(await coach()).toMatchObject({ status: 503, code: "ai_provider_unreachable", retryable: true });
    for (const body of [{ error: "invalid_client" }, {}]) {
      plan.refreshFailure = () => Response.json(body, { status: 401 });
      expect(await coach()).toMatchObject({ status: 503, code: "ai_chatgpt_unavailable", retryable: false });
    }
    plan.refreshFailure = undefined;
    expect((await coach()).status).toBe(200);
    expect(plan.refreshes).toEqual(Array(5).fill("private-refresh-1"));
  });

  it("hides the connection of a restricted account and restores it after a new declaration", async () => {
    const { link, call, coach, account, internals: { store } } = await fixture();
    await link();
    const declare = (policyVersion: string) => store.withUserTransaction(account.id, async tx => {
      await tx.save({ ...(await tx.get(account.id))!, policyVersion });
    });
    await declare("outdated");
    expect((await call("GET", settings)).data).toMatchObject({ source: "own", active: { available: false, unavailableReason: "not-configured" },
      own: { allowed: false, reason: "declaration-required", chatgpt: { connected: false, needsReconnect: false } } });
    expect((await coach()).status).toBe(403);
    await declare(servicePolicyVersion);
    expect((await call("GET", settings)).data.own.chatgpt).toMatchObject({ connected: true, needsReconnect: false });
  });

  it("still removes stored credentials after the feature is turned off", async () => {
    const { plan, link, account, internals: { config, store } } = await fixture();
    await link();
    const off = new AiSettings({ ...config, chatgpt: undefined }, store, undefined, plan.now);
    expect(await off.get(account.id)).toMatchObject({ source: "own", active: { available: false }, own: { chatgpt: { enabled: false } } });
    await off.chatgpt.disconnect(account.id);
    expect((await store.aiCredentials.read(account.id))).toMatchObject({ selected: null, credentials: new Map() });
    expect(await off.get(account.id)).toMatchObject({ source: "system", own: { chatgpt: { connected: false, needsReconnect: false } } });
    expect(plan.revoked).toEqual([]);
  });

  it("keeps disabled endpoints and disclosures closed", async () => {
    const { app, call } = await fixture({ CHATGPT_OAUTH_CLIENT_ID: "", APP_LINK_APPLE_APP_IDS: "", AI_GIFT_DAYS: "0" });
    for (const url of ["/.well-known/apple-app-site-association","/.well-known/assetlinks.json","/app/chatgpt"]) {
      expect((await app.inject({ url })).statusCode).toBe(404);
    }
    for (const url of ["/privacy","/support"]) expect((await app.inject({ url })).body).not.toMatch(/ChatGPT|免費 AI 體驗/);
    for (const result of [await call("POST", path + "/authorize", {}), await call("GET", callback),
      await call("POST", path + "/complete", { code: "unknown" }),
      await call("PUT", settings + "/source", selection)]) expect(result).toMatchObject({ status: 503, code: "ai_chatgpt_unavailable" });
    expect((await call("GET", settings)).data).toMatchObject({ gift: null, own: { chatgpt: { enabled: false, connected: false } } });
  });
});

describe("default AI gift", () => {
  it.each(["18-plus","15-17"] as const)("blocks all four routes before admission at the exact boundary for %s", async age => {
    const { plan, account, call, coach, runtime, grant } = await fixture({ AI_DAILY_USER_LIMIT: "7" }, age);
    const end = Date.parse(account.createdAt) + 30 * 86400000;
    plan.time = end - 1;
    expect((await call("GET", settings)).data.gift).toEqual({ active: true, days: 30, endsAt: new Date(end).toISOString(), dailyLimit: 7 });
    if (age === "18-plus") await grant();
    const admission = vi.spyOn(runtime.aiGate!, "acquire");
    plan.time++;
    expect((await call("GET", settings)).data).toMatchObject({ gift: { active: false }, source: "system",
      active: { available: false, unavailableReason: "gift-ended" }, system: { available: false } });
    for (const result of [await coach(), await call("GET", "/api/learning-plan"), await call("POST", "/api/lessons/generate"),
      await call("POST", "/api/captures/parse", {})]) expect(result).toMatchObject({ status: 403, code: "ai_gift_ended", retryable: false });
    expect(admission).not.toHaveBeenCalled();
    expect(plan.fetch).not.toHaveBeenCalled();
    if (age === "18-plus") expect((await call("GET", consent)).data.granted).toBe(true);
    expect((await call("GET", "/api/education/catalog")).status).toBe(200);
  });
  it("does not affect ChatGPT or consume system quota", async () => {
    const { plan, link, coach, call, runtime } = await fixture();
    plan.time += 31 * 86400000;
    await link();
    const admission = vi.spyOn(runtime.aiGate!, "acquire");
    expect((await coach()).status).toBe(200);
    expect(admission).toHaveBeenCalledWith(expect.any(String), true);
    expect((await call("GET", settings)).data).toMatchObject({ gift: { active: false }, system: { available: false },
      active: { available: true, unavailableReason: null } });
  });
  it("does not apply to the offline provider", async () => {
    const { call } = await fixture({ AI_PROVIDER: "demo" });
    expect((await call("GET", settings)).data.gift).toBeNull();
  });
});
