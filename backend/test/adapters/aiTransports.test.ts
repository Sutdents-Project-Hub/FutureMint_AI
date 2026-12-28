import { describe, expect, it, vi } from "vitest";
import { createTransport } from "../../src/adapters/aiTransports";
import { StructuredAiProvider } from "../../src/adapters/structuredAiProvider";
import { providers, providerIds, type ProviderId } from "../../src/config/providerPolicies";

const key = "synthetic-key-transport-only";
const input = { text: "早餐 50", locale: "zh-TW" as const, referenceTime: "2026-12-28T08:00:00+08:00" };
const hosts = { openai: "api.openai.com", anthropic: "api.anthropic.com", gemini: "generativelanguage.googleapis.com", xai: "api.grok.com" };
const json = (body: object, status = 200) => new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });

function response(id: ProviderId, state: "success" | "refusal" | "truncated" | "invalid") {
  const text = JSON.stringify({ drafts: [] });
  const refused = state === "refusal";
  if (id === "anthropic") return json({
    stop_reason: refused ? "refusal" : state === "success" ? "end_turn" : state === "invalid" ? "schema_enforcement_failed" : "max_tokens",
    content: [{ type: "thinking", thinking: "hidden" }, { type: "text", text }],
  });
  if (id === "gemini") return json({
    status: state === "truncated" ? "incomplete" : "completed",
    steps: [{ type: "thought" }, { type: "model_output", content: [{ type: refused ? "refusal" : "text", text }] }],
  });
  return json({ status: state === "truncated" ? "incomplete" : "completed", output: [
    { type: "message", content: [{ type: refused ? "refusal" : "output_text", text }] },
  ] });
}

describe.each(providerIds)("%s transport with synthetic HTTP", id => {
  const model = providers[id].models[0].id;
  const instance = (fetch: typeof globalThis.fetch, perCallTimeoutMs = 8000) =>
    new StructuredAiProvider({ model, provider: id, transport: createTransport(id, key, true, fetch), perCallTimeoutMs });

  it("pins host, credentials and schema and reads only final text", async () => {
    const fetch = vi.fn(async () => response(id, "success"));
    await expect(instance(fetch).parseCapture(input)).resolves.toMatchObject({ source: id + "-ai", provider: id, drafts: [] });
    const [url, init] = fetch.mock.calls[0] as unknown as [string, RequestInit];
    expect(new URL(url).hostname).toBe(hosts[id]);
    expect(init.redirect).toBe("error");
    expect(String(url)).not.toContain(key);
    expect(init.body).not.toContain(key);
    const headers = new Headers(init.headers);
    const body = JSON.parse(String(init.body));
    expect(body.model).toBe(model);
    let schema;
    if (id === "anthropic") {
      // Anthropic SDK 1.25 sends API keys as OAuth-style Bearer headers.
      expect(headers.get("authorization")).toBe("Bearer " + key);
      expect(body).toMatchObject({ max_tokens: 4096, output_config: { effort: "low", format: { type: "json_schema" } }, messages: [{ role: "user" }] });
      for (const name of ["temperature","budget_tokens","tool_choice","thinking"]) expect(body).not.toHaveProperty(name);
      schema = body.output_config.format.schema;
    } else if (id === "gemini") {
      expect(headers.get("x-goog-api-key")).toBe(key);
      expect(headers.get("api-revision")).toBe("2026-05-20");
      expect(body).toMatchObject({ store: false, generation_config: { thinking_level: "low" }, response_format: { type: "text", mime_type: "application/json" } });
      schema = body.response_format.schema;
    } else {
      expect(headers.get("authorization")).toBe("Bearer " + key);
      expect(body).toMatchObject({ store: false, text: { format: { type: "json_schema", strict: true } } });
      schema = body.text.format.schema;
    }
    expect(JSON.stringify(schema)).not.toMatch(/minimum|maximum|maxLength|minLength|maxItems|minItems/);
    const draft = schema.properties.drafts.items;
    expect(draft.additionalProperties).toBe(false);
    expect(draft.required).toEqual(Object.keys(draft.properties));
  });

  it("checks model access without generation", async () => {
    const fetch = vi.fn(async () => json({ id: model, name: "models/" + model }));
    await createTransport(id, key, true, fetch).verify(model, new AbortController().signal);
    const [url, init] = fetch.mock.calls[0] as unknown as [string, RequestInit];
    expect(new URL(url).hostname).toBe(hosts[id]);
    expect(new URL(url).pathname).toContain("/models/" + model);
    expect(init.method?.toUpperCase()).toBe("GET");
  });

  it.each(["refusal","truncated"] as const)("handles %s even with valid JSON", async state => {
    const fetch = vi.fn(async () => response(id, state));
    await expect(instance(fetch).parseCapture(input)).rejects.toMatchObject({
      code: state === "refusal" ? "ai_scope_rejected" : "ai_invalid_output", retryable: state === "truncated",
    });
    expect(fetch).toHaveBeenCalledTimes(state === "refusal" ? 1 : 2);
  });
  it.each([[401,"ai_key_invalid"], [403,"ai_key_invalid"], [429,"ai_key_quota"], [503,"ai_provider_unreachable"]] as const)(
    "sanitizes HTTP %i", async (status, code) => {
      const fetch = vi.fn(async () => json({ error: { code: status === 429 ? "insufficient_quota" : "error", message: key } }, status));
      const err = await instance(fetch).parseCapture(input).catch(error => error);
      expect(err).toMatchObject({ code });
      expect(JSON.stringify(err)).not.toContain(key);
      expect(fetch).toHaveBeenCalledTimes(1);
    },
  );
  it("does not report throttling as an empty balance or a malformed request as a missing model", async () => {
    const reply = (status: number, message: string) => createTransport(id, key, true, async () => json({ error: { message } }, status));
    const signal = new AbortController().signal;
    await expect(reply(429, "Too many requests").verify(model, signal)).rejects.toMatchObject({ code: "ai_provider_unreachable", retryable: true });
    const generate = (message: string) => new StructuredAiProvider({ model, provider: id, transport: reply(400, message) }).parseCapture(input);
    await expect(generate("input is too long")).rejects.toMatchObject({ code: "ai_unavailable" });
    await expect(generate("model is not supported")).rejects.toMatchObject({ code: "ai_model_unavailable" });
  });
  it("retries transient throttling only once", async () => {
    const fetch = vi.fn(async () => json({ error: { message: "temporarily busy" } }, 429));
    await expect(instance(fetch).parseCapture(input)).rejects.toMatchObject({ code: "ai_rate_limited" });
    expect(fetch).toHaveBeenCalledTimes(2);
  });
  it("aborts stalled requests under the operation deadline", async () => {
    const fetch = vi.fn((_url, init) => new Promise<Response>((_, reject) => {
      init.signal.addEventListener("abort", () => reject(new DOMException("timeout", "AbortError")), { once: true });
    }));
    await expect(instance(fetch, 40).parseCapture(input)).rejects.toMatchObject({ code: "ai_timeout", retryable: true });
    expect(fetch).toHaveBeenCalledTimes(1);
  });
});
it("repairs Claude schema enforcement failures", async () => {
  const fetch = vi.fn().mockResolvedValueOnce(response("anthropic", "invalid")).mockResolvedValueOnce(response("anthropic", "success"));
  const p = new StructuredAiProvider({ model: "claude-haiku-5-5", provider: "anthropic", transport: createTransport("anthropic", key, true, fetch) });
  await expect(p.parseCapture(input)).resolves.toMatchObject({ drafts: [] });
  expect(fetch).toHaveBeenCalledTimes(2);
});
// Observed 2026-12-28 with an invalid key. xAI puts the message directly in "error".
it.each([
  ["xai", { code: "invalid-argument", error: "Incorrect API key provided. You can obtain an API key from https://console.x.ai." }, "ai_key_invalid"],
  ["xai", { code: "permission-denied", error: "Your team doesn't have any credits yet." }, "ai_key_quota"],
  ["gemini", { error: { code: 400, status: "INVALID_ARGUMENT", message: "API key not valid. Please pass a valid API key." } }, "ai_key_invalid"],
] as const)("explains %s account errors reported as HTTP 400", async (id, body, code) => {
  const transport = createTransport(id, key, true, async () => json(body, 400));
  await expect(transport.verify(providers[id].models[0].id, new AbortController().signal)).rejects.toMatchObject({ code });
});
