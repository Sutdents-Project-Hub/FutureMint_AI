import { FakePlan, planEnv, question, resource } from "../fixtures/chatgpt";
import { randomBytes, randomUUID } from "node:crypto";
import { mkdtemp, copyFile, readdir, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import { Pool } from "pg";
import { afterAll, beforeAll, describe, expect, it, vi } from "vitest";
import { runMigrations } from "../../scripts/migrate";
import { PostgresEligibilityStore } from "../../src/adapters/eligibilityStore";
import { PostgresRepository } from "../../src/adapters/postgresRepository";
import { AiSettings } from "../../src/application/aiSettings";
import { AiRequestGate } from "../../src/application/aiRequestGate";
import { AuthService } from "../../src/auth/authService";
import { parseAiConfig } from "../../src/config/aiConfig";
import { servicePolicyVersion } from "../../src/contracts/servicePolicy";

const connectionString = process.env.FUTUREMINT_TEST_DATABASE_URL;
if (connectionString) {
  const url = new URL(connectionString);
  if (!["postgres:", "postgresql:"].includes(url.protocol) || !["127.0.0.1", "localhost", "[::1]"].includes(url.hostname)
      || url.pathname !== "/futuremint_test" || url.search) throw new Error("Requires isolated localhost futuremint_test database");
}
const schema = "byok_" + randomUUID().replaceAll("-", "");
let admin: Pool, pool: Pool, other: Pool;
const first = randomBytes(32).toString("base64");
const second = randomBytes(32).toString("base64");
const key = "synthetic-only-ABCD";
const choice = { source: "own", provider: "openai" };
const payload = { apiKey: key, model: "gpt-6-luna" };
const password = "synthetic-only-2026";
function service(db: Pool, current = first, previous?: string, verify = async () => {}, offered?: string) {
  const store = new PostgresEligibilityStore(db);
  const config = parseAiConfig({ AI_CREDENTIAL_ENCRYPTION_KEY: current, AI_CREDENTIAL_ENCRYPTION_KEY_PREVIOUS: previous,
    AI_BYOK_PROVIDERS: offered });
  const settings = new AiSettings(config, store, () => ({ verify, generate: vi.fn() }));
  const auth = new AuthService(new PostgresRepository(db), undefined, { eligibilityStore: store, resolveAiPolicy: id => settings.policy(id) });
  return { settings, auth };
}
async function register(db: Pool) {
  return (await service(db).auth.register({ email: randomUUID() + "@example.com", password,
    ageDeclaration: { ageBand: "18-plus", accepted: true, policyVersion: servicePolicyVersion } })).account.id;
}

describe.skipIf(!connectionString)("PostgreSQL BYOK and migrations 013–014", () => {
  beforeAll(async () => {
    admin = new Pool({ connectionString });
    await admin.query(`CREATE SCHEMA ${schema}`);
    const options = { connectionString, options: "-c search_path=" + schema, connectionTimeoutMillis: 1000 };
    pool = new Pool(options);
    other = new Pool({ ...options, max: 1 });
    const dir = await mkdtemp(path.join(tmpdir(), "fm-byok-"));
    try {
      for (const file of await readdir("migrations")) {
        if (/^0(0[1-9]|1[0-2])_.*\.sql$/.test(file)) await copyFile(path.join("migrations", file), path.join(dir, file));
      }
      expect(await runMigrations(pool, dir)).toHaveLength(12);
    } finally { await rm(dir, { recursive: true }); }
    await pool.query(`INSERT INTO accounts (id,user_id,email,password_hash,password_salt,password_algorithm)
      VALUES ('legacy','legacy','synthetic@example.com','hash','salt','scrypt-v1')`);
    await pool.query(`INSERT INTO money_events (id,user_id,type,amount_minor,currency,category,occurred_at,idempotency_key,source)
      VALUES ('old','legacy','expense',1,'TWD','food',now(),'legacy-id','liangjie-ai')`);
    await pool.query(`INSERT INTO lessons (id,user_id,title,concept,example,question,options,action,disclaimer,source_event_ids,source,created_at)
      VALUES ('old','legacy','title','concept','example','question','[]','action','disclaimer','[]','liangjie-ai',now())`);
    expect(await runMigrations(pool)).toEqual(["013_user_ai_credentials.sql", "014_chatgpt.sql"]);
    expect(await runMigrations(other)).toEqual([]);
  }, 30000);
  afterAll(async () => {
    await Promise.all([pool?.end(), other?.end()]);
    if (admin) { await admin.query(`DROP SCHEMA IF EXISTS ${schema} CASCADE`); await admin.end(); }
  });

  it("serializes ChatGPT rotation across pools and rewraps without exposing tokens", async () => {
    const id = await register(pool);
    const plan = new FakePlan();
    const settingsFor = (db: Pool, current: string, previous?: string) => new AiSettings(parseAiConfig({
      ...planEnv, AI_CREDENTIAL_ENCRYPTION_KEY: current, AI_CREDENTIAL_ENCRYPTION_KEY_PREVIOUS: previous,
    }), new PostgresEligibilityStore(db), undefined, plan.now, 30, plan.fetch as typeof fetch);
    const a = settingsFor(pool, first), b = settingsFor(other, second, first);
    const bearer = randomUUID();
    const start = await a.chatgpt.authorize(id, bearer, {});
    const params = new URL(start.authorizationUrl).searchParams;
    plan.nonce = params.get("nonce")!;
    const attempt = async () => (await pool.query("SELECT * FROM chatgpt_link_attempts WHERE user_id=$1", [id])).rows[0];
    const authRow = await attempt();
    expect(authRow.lookup_hash).not.toBe(params.get("state"));
    expect(authRow.session_hash).not.toBe(bearer);
    expect(authRow.ciphertext.includes(plan.nonce)).toBe(false);
    const query = { state: params.get("state"), code: "synthetic-code" };
    const redirects = await Promise.all([a.chatgpt.callback(query), a.chatgpt.callback(query)]);
    expect(plan.exchanges).toBe(1);
    const code = new URL(redirects.find(s => s.includes("?code="))!).searchParams.get("code")!;
    expect((await attempt()).lookup_hash).not.toBe(code);
    const finished = await Promise.allSettled([a.chatgpt.complete(id, bearer, { code }), a.chatgpt.complete(id, bearer, { code })]);
    expect(finished.filter(r => r.status === "fulfilled")).toHaveLength(1);
    expect(await attempt()).toBeUndefined();
    const credential = async () => (await pool.query("SELECT * FROM user_ai_credentials WHERE user_id=$1", [id])).rows[0];
    const original = await credential();
    expect(original.provider).toBe("chatgpt");
    expect(original.ciphertext.includes("private-refresh-1")).toBe(false);
    const firstSettings = await a.get(id);
    expect(await b.get(id)).toEqual(firstSettings);
    expect((await credential()).key_version).not.toBe(original.key_version);
    const c = settingsFor(pool, second);
    const send = async (api: AiSettings) => (await api.operation(id)).provider!.coach(question);
    plan.time += 3400000;
    const results = await Promise.all([send(c), send(b)]);
    expect(results.map(result => result.source)).toEqual(["openai-ai","openai-ai"]);
    expect(plan.refreshes).toEqual(["private-refresh-1"]);
    for (const [, init] of plan.fetch.mock.calls.filter(([url]) => url === resource + "/responses")) {
      expect(new Headers(init.headers).get("authorization")).toBe("Bearer new-access-1");
    }
    plan.time += 3400000;
    await send(c);
    expect(plan.refreshes).toEqual(["private-refresh-1","new-refresh-1"]);
    expect((await c.get(id)).own.chatgpt.connectedAt).toBe(firstSettings.own.chatgpt.connectedAt);
    await b.chatgpt.disconnect(id);
    expect(plan.revoked).toEqual(["new-refresh-2"]);
    expect(await credential()).toBeUndefined();
  });

  it("recalculates gift availability from the account timestamp and exempts own keys", async () => {
    const id = await register(pool);
    const time = Date.now();
    const created = new Date(time - 30 * 86400000).toISOString();
    await pool.query("UPDATE accounts SET created_at=$1 WHERE user_id=$2", [created, id]);
    const settings = (days: string) => new AiSettings(parseAiConfig({ ...planEnv, AI_GIFT_DAYS: days }),
      new PostgresEligibilityStore(other), () => ({ verify: vi.fn(), generate: vi.fn() }), () => time);
    const ended = settings("30");
    await expect(ended.operation(id)).rejects.toMatchObject({ code: "ai_gift_ended" });
    expect((await settings("31").get(id)).gift?.active).toBe(true);
    await ended.verify(id, "openai", "save", payload);
    expect((await ended.select(id, choice)).active.available).toBe(true);
    expect((await ended.operation(id)).source).toBe("own");
  });

  it("reads both legacy sources and persists the new values", async () => {
    const repository = new PostgresRepository(pool);
    for (const source of ["liangjie-ai","anthropic-ai","gemini-ai","xai-ai"]) {
      expect((await repository.listMoneyEvents("legacy"))[0].source).toBe(source);
      expect((await repository.getLatestLesson("legacy"))?.source).toBe(source);
      const next = ({ "liangjie-ai":"anthropic-ai", "anthropic-ai":"gemini-ai", "gemini-ai":"xai-ai" } as Record<string,string>)[source];
      if (next) {
        await pool.query("UPDATE money_events SET source=$1 WHERE id='old'", [next]);
        await pool.query("UPDATE lessons SET source=$1 WHERE id='old'", [next]);
      }
    }
  });
  it("supports registration and credential checks in a single-connection pool", async () => {
    const id = await register(other);
    await service(other).settings.verify(id, "openai", "save", payload);
  });
  it("encrypts with random IVs, rewraps on read, rejects swapped ciphertext and cascades account deletion", async () => {
    const id = await register(pool);
    const { settings, auth } = service(pool);
    const row = async () => (await pool.query("SELECT * FROM user_ai_credentials WHERE user_id=$1", [id])).rows[0];
    await settings.verify(id, "openai", "save", payload);
    const saved = await row();
    expect(saved.ciphertext.includes(Buffer.from(key))).toBe(false);
    expect(saved.iv.length).toBe(12);
    await settings.verify(id, "openai", "save", payload);
    expect((await row()).iv.equals(saved.iv)).toBe(false);
    const chosen = await settings.select(id, choice);
    const rotated = service(other, second, first);
    expect(await rotated.settings.get(id)).toEqual(chosen);
    expect((await row()).key_version).not.toBe(saved.key_version);
    expect(await service(pool, second).settings.get(id)).toEqual(chosen);
    await expect(settings.operation(id)).rejects.toMatchObject({ code: "ai_key_missing" });
    const otherId = await register(pool);
    await rotated.settings.verify(otherId, "openai", "save", payload);
    await pool.query(`UPDATE user_ai_credentials SET (iv,auth_tag,ciphertext) =
      (SELECT iv,auth_tag,ciphertext FROM user_ai_credentials WHERE user_id=$1) WHERE user_id=$2`, [otherId,id]);
    await expect(rotated.settings.operation(id)).rejects.toMatchObject({ code: "ai_key_missing" });
    // An unreadable key stays selected but unavailable, matching what operation() does.
    const unreadable = await rotated.settings.get(id);
    expect(unreadable.own.providers[0].credential).toBeNull();
    expect(unreadable).toMatchObject({ source: "own", active: { source: "own", provider: "openai", available: false } });
    expect((await rotated.settings.select(id, { source: "system" })).source).toBe("system");
    await auth.deleteAccount(id, { password });
    expect(await row()).toBeUndefined();
    expect((await pool.query("SELECT * FROM user_ai_preferences WHERE user_id=$1", [id])).rowCount).toBe(0);
  });
  it("never resurrects a credential during concurrent verify, delete or source selection", async () => {
    const id = await register(pool);
    const { settings } = service(pool);
    await settings.verify(id, "openai", "save", payload);
    const entered = Promise.withResolvers<void>(), release = Promise.withResolvers<void>();
    const blocked = service(other, first, undefined, async () => { entered.resolve(); await release.promise; });
    const pending = blocked.settings.verify(id, "openai", "save", { model: "gpt-6.1-terra" });
    await entered.promise;
    await settings.remove(id, "openai");
    release.resolve();
    await expect(pending).rejects.toMatchObject({ code: "ai_key_missing" });
    await settings.verify(id, "openai", "save", payload);
    const results = await Promise.allSettled([settings.select(id, choice), service(other).settings.remove(id, "openai")]);
    expect(results[1].status).toBe("fulfilled");
    const result = await settings.get(id);
    expect(result.source).toBe("system");
    expect(result.own.providers[0].credential).toBeNull();
  });
  it("checks eligibility again when verifying and executing", async () => {
    const id = await register(pool);
    const { settings } = service(pool);
    await settings.verify(id, "openai", "save", payload);
    await settings.select(id, choice);
    const revoke = async () => { await pool.query("UPDATE service_eligibilities SET policy_version='expired' WHERE user_id=$1", [id]); };
    const delayed = service(other, first, undefined, revoke);
    await expect(delayed.settings.verify(id, "openai", "test")).rejects.toMatchObject({ code: "ai_own_key_not_allowed" });
    const restricted = await settings.get(id);
    expect(restricted).toMatchObject({ source: "system", own: { allowed: false, reason: "declaration-required" } });
    await expect(settings.operation(id)).rejects.toMatchObject({ code: "ai_not_configured" });
    // The key stays hidden but visible as stored, and its owner can still delete it.
    expect(restricted.own.providers[0]).toMatchObject({ stored: true, credential: null });
    const removed = await settings.remove(id, "openai");
    expect(removed.own.providers[0]).toMatchObject({ stored: false, credential: null });
    await expect(settings.remove(id, "openai")).rejects.toMatchObject({ code: "ai_key_missing" });
  });
  it("keeps consent when only a key that is no longer in use is deleted", async () => {
    const id = await register(pool);
    const consent = () => pool.query("UPDATE service_eligibilities SET ai_consent_revision=revision WHERE user_id=$1", [id]);
    const revision = async () => (await pool.query(
      "SELECT ai_consent_revision FROM service_eligibilities WHERE user_id=$1", [id])).rows[0].ai_consent_revision;
    const { settings } = service(pool);
    await settings.verify(id, "openai", "save", payload);
    await settings.select(id, choice);
    // The operator stops offering OpenAI keys: the account is back on the system default.
    const reduced = service(pool, first, undefined, undefined, "xai").settings;
    expect((await reduced.get(id)).source).toBe("system");
    await consent();
    expect((await reduced.remove(id, "openai")).source).toBe("system");
    expect(await revision()).not.toBeNull();
    // Deleting the key that is in use still ends the consent given for it.
    await settings.verify(id, "openai", "save", payload);
    await settings.select(id, choice);
    await consent();
    await settings.remove(id, "openai");
    expect(await revision()).toBeNull();
  });
  it("shares concurrency but keeps personal-key usage outside the global budget", async () => {
    const id = await register(pool);
    const limits = { dailyUser: 1, dailyByok: 1, dailyGlobal: 1, concurrency: 1, leaseMs: 10000 };
    const a = new AiRequestGate(limits, pool), b = new AiRequestGate(limits, other);
    const release = await a.acquire(id, true);
    await expect(b.acquire(id)).rejects.toMatchObject({ code: "ai_busy" });
    await release();
    await (await b.acquire(id))();
    await expect(b.acquire(id, true)).rejects.toMatchObject({ code: "ai_daily_limit_reached" });
    expect((await pool.query("SELECT request_count FROM ai_usage_daily WHERE subject='global'")).rows[0].request_count).toBe(1);
  });
});
