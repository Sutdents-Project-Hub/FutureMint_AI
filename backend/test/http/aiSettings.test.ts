import { randomBytes, randomUUID } from "node:crypto";
import type { FastifyInstance } from "fastify";
import { afterEach, describe, expect, it, vi } from "vitest";
import { servicePolicyVersion } from "../../src/contracts/servicePolicy";
import { createRuntime } from "../../src/http/runtime";
import { buildServer } from "../../src/http/server";

const key = "synthetic-credential-1234";
const nextKey = "synthetic-second-5678";
const model = "gpt-6-luna";
const source = { source: "own", provider: "openai" };
const path = "/api/ai/credentials/openai";
const endpoints = [
  ["GET", "/api/ai/settings"], ["PUT", "/api/ai/settings/source"], ["PUT", path],
  ["POST", path + "/test"], ["DELETE", path],
] as const;
const consent = "/api/privacy/ai-consent";
const coach = "/api/coach/chat";
const question = { topic: "general", question: "如何記帳？" };
const password = "synthetic-password-1234";
const apps: FastifyInstance[] = [];
afterEach(async () => {
  await Promise.all(apps.splice(0).map(app => app.close()));
  vi.unstubAllEnvs(); vi.unstubAllGlobals(); vi.restoreAllMocks();
});

async function fixture(env: Record<string, string> = {}) {
  for (const [name, value] of Object.entries({ DATA_PROVIDER: "memory", AI_PROVIDER: "openai",
    AI_CREDENTIAL_ENCRYPTION_KEY: randomBytes(32).toString("base64"), OPENAI_API_KEY: "synthetic-system-only",
    AI_BYOK_PROVIDERS: "openai,anthropic,gemini,xai", ...env })) vi.stubEnv(name, value);
  const fetch = vi.fn(async (url: string, _init: RequestInit) => Response.json(
    String(url).endsWith("/responses")
      ? { status: "completed", output: [{ type: "message", content: [{ type: "output_text", text: '{"topic":"risk"}' }] }] }
      : { id: model },
  ));
  vi.stubGlobal("fetch", fetch);
  const logs: string[] = [];
  vi.spyOn(console, "info").mockImplementation((...args) => { logs.push(JSON.stringify(args)); });
  vi.spyOn(console, "warn").mockImplementation((...args) => { logs.push(JSON.stringify(args)); });
  const runtime = createRuntime();
  const app = await buildServer({ runtime, logger: true, logStream: { write: line => { logs.push(line); } } });
  apps.push(app);
  async function register(ageBand = "18-plus") {
    const response = await app.inject({ method: "POST", url: "/api/auth/register", payload: {
      email: randomUUID() + "@example.com", password,
      ...(ageBand ? { ageDeclaration: { ageBand, policyVersion: servicePolicyVersion, accepted: true } } : {}),
    } });
    expect(response.statusCode).toBe(201);
    const { token, account } = response.json().data;
    const call = async (method: "GET" | "POST" | "PUT" | "DELETE" | "PATCH", url: string, payload?: object) => {
      const result = await app.inject({ method, url, headers: { authorization: "Bearer " + token }, payload });
      expect(result.body).not.toContain(key);
      expect(result.body).not.toContain(nextKey);
      return { status: result.statusCode, ...result.json() };
    };
    return { call, token, id: account.id };
  }
  return { runtime, register, fetch, app, logs };
}

describe("AI settings v1", () => {
  it("requires authentication on every route", async () => {
    const { app } = await fixture();
    for (const [method, url] of endpoints) {
      const response = await app.inject({ method, url });
      expect(response.statusCode).toBe(401);
      expect(response.json().code).toBe("unauthorized");
    }
  });

  it("returns only public metadata and binds consent to source and model, never to the secret", async () => {
    const { register, fetch, logs, runtime } = await fixture();
    const { call, token, id } = await register();
    const first = (await call("GET", "/api/ai/settings")).data;
    expect(first).toMatchObject({ source: "system", system: { provider: "openai", model, available: true },
      active: { source: "system", policy: { reviewed: true, dataRecipients: ["OpenAI"] } }, own: { allowed: true, reason: null } });
    expect(first.own.providers.map((p: { id: string }) => p.id)).toEqual(["openai","anthropic","gemini","xai"]);
    const system = first.active.policy.policyVersion;
    expect((await call("PUT", consent, { granted: true, policyVersion: system })).data.granted).toBe(true);
    const saved = await call("PUT", path, { apiKey: key, model });
    expect(saved).toMatchObject({ status: 200, data: { source: "system", active: first.active } });
    expect(saved.data.own.providers[0].credential).toEqual({ lastFour: "1234", model, verifiedAt: expect.any(String), updatedAt: expect.any(String) });
    const tested = await call("POST", path + "/test");
    expect(tested.data.own.providers[0].credential.verifiedAt >= saved.data.own.providers[0].credential.verifiedAt).toBe(true);
    const chosen = (await call("PUT", "/api/ai/settings/source", source)).data;
    expect(chosen).toMatchObject({ source: "own", active: { source: "own", model } });
    const own = chosen.active.policy.policyVersion;
    await call("PUT", "/api/ai/settings/source", { source: "system" });
    expect((await call("GET", consent)).data.granted).toBe(false);
    await call("PUT", "/api/ai/settings/source", source);
    expect(own).not.toBe(system);
    expect((await call("GET", "/api/service-policy")).data.ai.policyVersion).toBe(system);
    expect((await call("GET", consent)).data).toMatchObject({ granted: false, policyVersion: own });
    expect(await call("PUT", consent, { granted: true, policyVersion: system })).toMatchObject({ status: 409, code: "ai_policy_changed" });
    expect(await call("POST", coach, question)).toMatchObject({ status: 403, code: "ai_consent_required" });
    expect((await call("PUT", consent, { granted: true, policyVersion: own })).data.granted).toBe(true);
    expect((await call("POST", coach, question)).data.source).toBe("openai-ai");
    expect(new Headers(fetch.mock.calls.at(-1)![1].headers).get("authorization")).toBe("Bearer " + key);
    const replaced = await call("PUT", path, { apiKey: nextKey, model });
    expect(replaced.data.active.policy.policyVersion).toBe(own);
    expect((await call("POST", coach, question)).status).toBe(200);
    expect(new Headers(fetch.mock.calls.at(-1)![1].headers).get("authorization")).toBe("Bearer " + nextKey);
    const changed = await call("PUT", path, { model: "gpt-6.1-terra" });
    expect(changed.data.active.policy.policyVersion).not.toBe(own);
    expect((await call("GET", consent)).data.granted).toBe(false);
    expect(JSON.stringify(await call("GET", "/api/privacy/export"))).not.toMatch(/5678|ciphertext|keyVersion|authTag|credential/i);
    const other = await register();
    expect((await other.call("GET", "/api/ai/settings")).data.own.providers[0].credential).toBeNull();
    expect((await other.call("DELETE", path)).status).toBe(409);
    expect((await call("DELETE", path)).data).toMatchObject({ source: "system", active: first.active });
    expect((await call("PUT", "/api/ai/settings/source", { source: "system" })).data).toEqual(first);
    await call("PUT", path, { model, apiKey: key, [key]: "bad" });
    await call("GET", "/api/ai/settings?token=" + key);
    for (const secret of [key, nextKey, token, password, "synthetic-system-only"]) expect(logs.join("")).not.toContain(secret);
    expect(logs.join("")).toContain("incoming request");
    await call("PUT", path, { model, apiKey: key });
    expect((await call("DELETE", "/api/auth/account", { password })).status).toBe(200);
    expect((await runtime.aiSettings!.get(id)).own.providers[0].credential).toBeNull();
  });

  it.each([["15-17","age-restricted"], ["","declaration-required"]])("blocks BYOK before verification for %s", async (age, reason) => {
    const { register, fetch } = await fixture();
    const { call } = await register(age);
    expect((await call("GET", "/api/ai/settings")).data.own).toMatchObject({ allowed: false, reason });
    for (const result of [await call("PUT", path, { apiKey: key, model }), await call("POST", path + "/test"), await call("PUT", "/api/ai/settings/source", source)]) {
      expect(result).toMatchObject({ status: 403, code: "ai_own_key_not_allowed", retryable: false });
    }
    expect(fetch).not.toHaveBeenCalled();
  });

  it.each([{ AI_CREDENTIAL_ENCRYPTION_KEY: "" }, { AI_BYOK_PROVIDERS: "none" }, { AI_BYOK_PROVIDERS: "" }, { AI_BYOK_PROVIDERS: "xai" }])("respects provider disablement %j", async env => {
    const { register, fetch } = await fixture(env);
    const { call } = await register();
    const settings = (await call("GET", "/api/ai/settings")).data;
    if ("AI_CREDENTIAL_ENCRYPTION_KEY" in env) expect(settings.own.reason).toBe("not-configured");
    expect(settings.own.providers[0].enabled).toBe(false);
    expect(await call("PUT", path, { apiKey: key, model })).toMatchObject({ status: 503, code: "ai_own_key_unavailable", retryable: false });
    expect(fetch).not.toHaveBeenCalled();
  });

  it("validates keys and model choices before network I/O and refuses absent credentials", async () => {
    const { register, fetch } = await fixture();
    const { call } = await register();
    for (const result of [await call("PUT", path, { model }), await call("POST", path + "/test"),
      await call("DELETE", path), await call("PUT", "/api/ai/settings/source", source)]) {
      expect(result).toMatchObject({ status: 409, code: "ai_key_missing", retryable: false });
    }
    for (const apiKey of ["short", key + "\n", "A".repeat(513), null]) {
      expect(await call("PUT", path, { apiKey, model })).toMatchObject({ status: 422, code: "ai_key_invalid", fieldErrors: { apiKey: expect.any(String) } });
    }
    expect(await call("PUT", path, { apiKey: key, model: "gpt-4o" })).toMatchObject({ status: 422, code: "ai_model_unavailable", fieldErrors: { model: expect.any(String) } });
    expect((await call("PUT", path, { apiKey: key, model, baseUrl: "https://bad.example" })).status).toBe(422);
    expect(fetch).not.toHaveBeenCalled();
  });

  it.each([[401,422,"ai_key_invalid"], [403,422,"ai_key_invalid"], [404,422,"ai_model_unavailable"],
    [429,402,"ai_key_quota"], [500,503,"ai_provider_unreachable"]] as const)("sanitizes %i with no system fallback", async (upstream, status, code) => {
    const { register, fetch, logs } = await fixture();
    const { call } = await register();
    await call("PUT", path, { apiKey: key, model });
    const own = (await call("PUT", "/api/ai/settings/source", source)).data.active.policy;
    await call("PUT", consent, { granted: true, policyVersion: own.policyVersion });
    fetch.mockImplementation(async () => Response.json({ error: { message: key, code: upstream === 429 ? "insufficient_quota" : "error" } }, { status: upstream }));
    for (const result of [await call("PUT", path, { model, apiKey: nextKey }), await call("POST", path + "/test"), await call("POST", coach, question)]) {
      expect(result).toMatchObject({ status, code, retryable: status === 503 });
    }
    expect(fetch).toHaveBeenCalledTimes(4);
    expect((await call("GET", "/api/ai/settings")).data.own.providers[0].credential.lastFour).toBe("1234");
    expect(logs.join("")).not.toContain(key);
  });

  it("shares the verification limit by account across routes and providers", async () => {
    const { register, fetch } = await fixture();
    const { call } = await register();
    await call("PUT", path, { apiKey: key, model });
    for (let i = 0; i < 9; i++) expect((await call("POST", path + "/test")).status).toBe(200);
    expect((await call("PUT", "/api/ai/credentials/xai", { apiKey: key, model: "grok-4.7" })).status).toBe(429);
    expect(fetch).toHaveBeenCalledTimes(10);
    expect((await (await register()).call("PUT", path, { apiKey: key, model })).status).toBe(200);
  });

  it("keeps manual writes enabled with no system API key and logs only a single warning", async () => {
    const { register, logs, fetch } = await fixture({ OPENAI_API_KEY: "" });
    const { call } = await register();
    expect(await call("POST", coach, question)).toMatchObject({ status: 503, code: "ai_not_configured", retryable: false });
    expect((await call("POST", "/api/money-events", { type: "expense", amountMinor: 50, category: "food",
      occurredAt: new Date().toISOString(), confirmed: true, idempotencyKey: randomUUID(), source: "manual" })).status).toBe(201);
    expect(logs.filter(line => line.includes("OPENAI_API_KEY"))).toHaveLength(1);
    expect(fetch).not.toHaveBeenCalled();
  });
});
