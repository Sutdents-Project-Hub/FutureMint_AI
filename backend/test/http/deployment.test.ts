import { randomUUID } from "node:crypto";
import { rootCertificates } from "node:tls";
import { afterEach, describe, it, expect, vi } from "vitest";
import type { FastifyInstance } from "fastify";
import { createRuntime } from "../../src/http/runtime";
import { buildServer } from "../../src/http/server";
import { validateStartupConfig } from "../../src/config/startupConfig";
import { databaseOptions } from "../../src/config/databaseConfig";
import { parseAiConfig } from "../../src/config/aiConfig";
import { readPublicConfig } from "../../src/config/publicConfig";
import { readAllowedOrigins } from "../../src/config/httpConfig";
import { readAiLimits, AiRequestGate } from "../../src/application/aiRequestGate";

const servers: FastifyInstance[] = [];
const demo = { AI_PROVIDER: "demo", DATA_PROVIDER: "memory" };
async function fixture(useRealIp: boolean, env: Record<string, string> = {}) {
  for (const [key,value] of Object.entries({ ...demo, AI_CREDENTIAL_ENCRYPTION_KEY: "", AI_BYOK_PROVIDERS: "none", TRUSTED_PROXY_CIDRS: "", CLIENT_IP_HEADER: useRealIp ? "x-real-ip" : "",
    SERVICE_OPERATOR: "Synthetic", SUPPORT_EMAIL: "test@fcloud.org", DATA_REGION: "synthetic", PRIVACY_POLICY_REVIEWED: "true",
    RAILWAY_PUBLIC_DOMAIN: "synthetic.up.railway.app", PUBLIC_BASE_URL: "", ...env })) vi.stubEnv(key,value);
  const runtime = createRuntime();
  const app = await buildServer({ runtime, logger: false });
  servers.push(app);
  let sequence = 0;
  const login = async (ip?: string) => (await app.inject({ method: "POST", url: "/api/auth/login",
    headers: { ...(ip ? { "x-real-ip": ip } : {}), "x-forwarded-for": "198.51.100." + (++sequence) },
    payload: { email: randomUUID() + "@example.com", password: "synthetic-only-2026" } })).statusCode;
  return { runtime, app, login };
}
afterEach(async () => {
  await Promise.all(servers.splice(0).map(s => s.close()));
  vi.unstubAllEnvs();
});

describe("deployment controls", () => {
  it("separates rate limits by validated X-Real-IP only when enabled and never reads XFF in this mode", async () => {
    const { login } = await fixture(true);
    for (let i = 0; i < 10; i++) expect(await login("192.0.2.1")).toBe(401);
    expect(await login("192.0.2.1")).toBe(429);
    expect(await login("192.0.2.2")).toBe(401);
    expect(await login("2001:db8::1")).toBe(401);
    for (let i = 0; i < 10; i++) expect(await login(i % 2 ? "bad" : "192.0.2.1,192.0.2.2")).toBe(401);
    expect(await login()).toBe(429);
  });
  it("ignores X-Real-IP and XFF by default", async () => {
    const { login } = await fixture(false);
    for (let i = 0; i < 10; i++) expect(await login("192.0.2." + i)).toBe(401);
    expect(await login("192.0.2.11")).toBe(429);
  });
  it("does not let the connection-level aggregate collapse independent Railway users", async () => {
    const { app } = await fixture(true);
    const request = (ip: string) => app.inject({ url: "/api/service-policy", headers: { "x-real-ip": ip } });
    for (let i = 0; i < 120; i++) expect((await request("192.0.2.1")).statusCode).toBe(200);
    expect((await request("192.0.2.1")).statusCode).toBe(429);
    expect((await request("192.0.2.2")).statusCode).toBe(200);
  });
  it("rejects ambiguous trust, unknown headers, malformed keys, invalid ports and provider names", () => {
    for (const change of [{ CLIENT_IP_HEADER: "x-forwarded-for" }, { CLIENT_IP_HEADER: "x-real-ip", TRUSTED_PROXY_CIDRS: "127.0.0.1" },
      { AI_CREDENTIAL_ENCRYPTION_KEY: "invalid" }, { AI_CREDENTIAL_ENCRYPTION_KEY_PREVIOUS: "invalid" },
      { AI_BYOK_PROVIDERS: "xai,unknown" }, { PORT: "65536" }, { AI_BYOK_DAILY_USER_LIMIT: "0" }]) {
      expect(() => validateStartupConfig({ ...demo, ...change })).toThrow();
    }
    expect(parseAiConfig({}).enabled).toEqual(["openai","anthropic","xai"]);
    expect(parseAiConfig({ AI_BYOK_PROVIDERS: "openai,gemini" }).enabled).toEqual(["openai","gemini"]);
    expect(readAiLimits({}).dailyByok).toBe(200);
    expect(() => validateStartupConfig({ ...demo, AI_PROVIDER: "liangjie" })).toThrow(expect.objectContaining({
      issues: [{ name: "AI_PROVIDER", reason: "invalid" }],
    }));
  });
  it("derives the public origin from a bare platform domain with explicit settings taking precedence", () => {
    const env = { RAILWAY_PUBLIC_DOMAIN: "synthetic.up.railway.app" };
    expect(readPublicConfig(env).baseUrl).toBe("https://synthetic.up.railway.app");
    expect(readAllowedOrigins(env)).toEqual(["https://synthetic.up.railway.app"]);
    expect(readPublicConfig({ ...env, PUBLIC_BASE_URL: "https://fcloud.org" }).baseUrl).toBe("https://fcloud.org");
    expect(() => readPublicConfig({ RAILWAY_PUBLIC_DOMAIN: "evil.org/path" })).toThrow("RAILWAY_PUBLIC_DOMAIN");
  });
  it("validates PostgreSQL TLS without allowing connection string overrides", () => {
    const env = { DATABASE_URL: "postgresql://localhost/futuremint_test", DATABASE_SSL: "true" };
    expect(databaseOptions(env)).toMatchObject({ max: 10, ssl: { rejectUnauthorized: true } });
    expect(databaseOptions({ ...env, DATABASE_SSL_CA: rootCertificates[0].replaceAll("\n","\\n"), DATABASE_POOL_MAX: "1" }))
      .toMatchObject({ max: 1, ssl: { rejectUnauthorized: true, ca: rootCertificates[0].trim() } });
    for (const change of [{ DATABASE_POOL_MAX: "0" }, { DATABASE_SSL_CA: "invalid" },
      { DATABASE_URL: env.DATABASE_URL + "?sslmode=no-verify" }, { DATABASE_URL: env.DATABASE_URL + "?ssl=false" }]) {
      expect(() => databaseOptions({ ...env, ...change })).toThrow();
    }
  });
  it("discloses only the own-key providers this deployment offers", async () => {
    const key = Buffer.alloc(32, 7).toString("base64");
    for (const [env, shown, hidden] of [
      [{ AI_CREDENTIAL_ENCRYPTION_KEY: key, AI_BYOK_PROVIDERS: "openai,anthropic,gemini,xai" }, ["使用自己的 API 金鑰", "OpenAI", "Anthropic", "Google", "SpaceXSI"], []],
      [{ AI_CREDENTIAL_ENCRYPTION_KEY: key, AI_BYOK_PROVIDERS: "openai,xai" }, ["使用自己的 API 金鑰", "OpenAI", "SpaceXSI"], ["Anthropic", "Google"]],
      [{ AI_BYOK_PROVIDERS: "openai,xai" }, [], ["使用自己的 API 金鑰", "SpaceXSI"]],
    ] as [Record<string, string>, string[], string[]][]) {
      const { app } = await fixture(true, env);
      for (const url of ["/privacy?lang=zh-Hant", "/support?lang=zh-Hant"]) {
        const { body } = await app.inject({ url });
        for (const name of shown) expect(body).toContain(name);
        for (const name of hidden) expect(body).not.toContain(name);
      }
    }
  });
  it("tells people in both languages what is kept, who handles it and what they can ask for", async () => {
    const { app } = await fixture(true, { AI_CREDENTIAL_ENCRYPTION_KEY: Buffer.alloc(32, 7).toString("base64"), AI_BYOK_PROVIDERS: "openai,anthropic,gemini,xai",
      SERVICE_OPERATOR: "<b>Synthetic</b> team", DATA_REGION: "synthetic & region" });
    const page = async (url: string) => (await app.inject({ url })).body;
    const zh = await page("/privacy?lang=zh-Hant"), en = await page("/privacy?lang=en");
    for (const text of ["重點", "蒐集的資料與用途", "誰會處理資料", "保存多久", "不提供資料的影響", "你的權利",
      "查詢或請求閱覽", "請求製給複製本", "請求補充或更正", "請求停止蒐集、處理或利用", "請求刪除", "目前不建立定期備份"]) expect(zh).toContain(text);
    for (const text of ["At a glance", "Data we collect and why", "Who handles the data", "How long we keep data",
      "If you choose not to provide data", "Your rights", "no scheduled backups"]) expect(en).toContain(text);
    for (const body of [zh, en]) {
      expect(body).toContain("mailto:test@fcloud.org");
      expect(body).toContain("&lt;b&gt;Synthetic&lt;/b&gt; team");
      expect(body).toContain("synthetic &amp; region");
      expect(body).not.toMatch(/此部署|this deployment|journal|undefined|<b>Synthetic/i);
    }
    // 內建的供應商說明都有英文；除了切換語言的連結與示範模式的名稱，英文頁不留中文。
    const own = en.slice(en.indexOf("Using your own API key"), en.indexOf("Age and guardian approval"));
    expect(own).toContain("Anthropic states");
    expect(own).not.toMatch(/[一-龥]/);
    for (const lang of ["zh-Hant", "en"]) expect(await page("/support?lang=" + lang)).toContain('id="delete-account"');
  });
  it("matches the policy to the backup, email and operator settings in use", async () => {
    const plain = (await (await fixture(true)).app.inject({ url: "/privacy?lang=zh-Hant" })).body;
    expect(plain).toContain("目前 Email 只用來識別帳號");
    expect(plain).not.toContain("寄信服務");
    const body = (await (await fixture(true, { BACKUP_RETENTION_DAYS: "27", MINOR_CONSENT_DISCLOSURE: "營運者另訂的<監護人>說明",
      AI_DATA_TERMS_DISCLOSURE: "營運者另訂的 AI 說明" })).app.inject({ url: "/privacy?lang=zh-Hant" })).body;
    expect(body).toContain("最多保存 27 天");
    expect(body).not.toContain("目前不建立定期備份");
    expect(body).toContain("營運者另訂的&lt;監護人&gt;說明");
    expect(body).toContain("營運者另訂的 AI 說明");
    vi.unstubAllEnvs();
    // 自訂說明剛好是物件內建屬性的名稱時，英文頁仍須原樣顯示。
    const custom = await fixture(true, { AI_PROVIDER: "openai", OPENAI_DATA_RECIPIENTS: "OpenAI", OPENAI_DATA_TERMS_DISCLOSURE: "constructor", OPENAI_DATA_TERMS_REVIEWED: "true" });
    const english = await custom.app.inject({ url: "/privacy?lang=en" });
    expect(english.statusCode).toBe(200);
    expect(english.body).toContain('<p class="declaration">constructor</p>');
  });
  it("retains public CSP, supports Railway health and sets headers on errors and preflights", async () => {
    const { app } = await fixture(true);
    const health = await app.inject({ url: "/api/health", headers: { host: "healthcheck.railway.app" } });
    expect(health.statusCode).toBe(200);
    expect(Object.keys(health.json()).sort()).toEqual(["aiProvider","dataProvider","mode","requestId","status","version"]);
    expect(health.headers["strict-transport-security"]).toBeUndefined();
    vi.stubEnv("NODE_ENV", "production");
    const page = await app.inject({ url: "/privacy?lang=zh-Hant" });
    expect(page.headers["content-security-policy"]).toContain("default-src 'none'");
    expect(page.headers["content-security-policy"]).not.toContain("unsafe-inline");
    const preflight = await app.inject({ method: "OPTIONS", url: "/api/ai/settings", headers: { origin: "https://synthetic.up.railway.app" } });
    expect(preflight.statusCode).toBe(204);
    for (const response of [page, preflight, await app.inject({ url: "/missing" }), await app.inject({ url: "/api/ai/settings" })]) {
      expect(response.headers["strict-transport-security"]).toContain("max-age=");
      expect(response.headers["permissions-policy"]).toContain("microphone=()");
      expect(response.headers["cross-origin-opener-policy"]).toBe("same-origin");
      expect(response.headers["cross-origin-resource-policy"]).toBe("same-origin");
    }
  });
  it("bounds legacy event arrays and rejects malformed lesson IDs before persistence", async () => {
    const { runtime, app } = await fixture(false);
    const { token, account } = await runtime.authService.register({ email: "synthetic@example.com", password: "synthetic-test-2026" });
    const headers = { authorization: "Bearer " + token };
    for (let i = 0; i < 101; i++) await runtime.service.saveMoneyEvent(account.id, { type: "expense", category: "food", currency: "TWD",
      occurredAt: new Date().toISOString(), amountMinor: 50, confirmed: true, idempotencyKey: randomUUID() });
    const result = await app.inject({ url: "/api/money-events", headers });
    expect(result.json().data).toHaveLength(100);
    expect((await app.inject({ url: "/api/money-events?cursor=" + result.headers["x-next-cursor"], headers })).json().data.items).toHaveLength(1);
    expect((await app.inject({ url: "/api/lessons/not-an-id", method: "PATCH", headers, payload: { selectedOption: "A" } })).statusCode).toBe(422);
  });
  it("isolates memory BYOK counts and shares concurrency", async () => {
    const gate = new AiRequestGate({ dailyUser: 1, dailyByok: 1, dailyGlobal: 1, concurrency: 1, leaseMs: 10000 });
    const done = await gate.acquire("account");
    await expect(gate.acquire("account", true)).rejects.toMatchObject({ code: "ai_busy" });
    await done();
    await (await gate.acquire("account", true))();
    await expect(gate.acquire("account", true)).rejects.toMatchObject({ code: "ai_daily_limit_reached" });
  });
});
