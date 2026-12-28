import { describe, expect, it } from "vitest";
import { ChatGptClient } from "../../src/adapters/chatgptClient";
import { parseAiConfig } from "../../src/config/aiConfig";
import { completed, delta, planEnv, sse } from "../fixtures/chatgpt";

const config = parseAiConfig(planEnv).chatgpt!;
const request = { model: "gpt-6-luna", schemaName: "test", messages: [], maxOutputTokens: 123, schema: {} };
const run = (response: Response) => new ChatGptClient(config, async () => response, Date.now)
  .generate(request, AbortSignal.timeout(1000), "synthetic-token");

describe("bounded ChatGPT response events", () => {
  it("reassembles arbitrarily split UTF-8, ignores comments and requires completion", async () => {
    const data = ": comment\r\n\r\nevent: response.output_text.delta\r\n" + await sse(delta("測試"), delta("€"), completed).text();
    const stream = new ReadableStream({ start(controller) {
      for (const byte of Buffer.from(data)) controller.enqueue(Uint8Array.of(byte));
      controller.close();
    } });
    expect(await run(new Response(stream))).toMatchObject({ text: "測試€", usage: { total_tokens: 5 } });
    await expect(run(sse(delta('{"topic":"risk"}')))).rejects.toMatchObject({ code: "ai_provider_unreachable" });
    await expect(run(new Response("data: [DONE]\n\n"))).rejects.toMatchObject({ code: "ai_provider_unreachable" });
  });
  it("distinguishes incomplete output, refusals and terminal failures", async () => {
    await expect(run(sse({ type: "response.incomplete" }))).rejects.toMatchObject({ code: "ai_invalid_output" });
    await expect(run(sse({ type: "response.incomplete", response: { incomplete_details: { reason: "content_filter" } } })))
      .rejects.toMatchObject({ code: "ai_scope_rejected" });
    await expect(run(sse({ type: "error", status: 401, detail: "bad" }))).rejects.toMatchObject({ code: "ai_chatgpt_reconnect" });
    await expect(run(sse({ type: "response.failed", response: { error: { code: "internal" } } }, completed)))
      .rejects.toMatchObject({ code: "ai_provider_unreachable" });
  });
  it("counts UTF-8 bytes across deltas and cancels immediately when the limit is exceeded", async () => {
    const full = "x".repeat(16384);
    expect((await run(sse(delta(full), completed))).text).toHaveLength(16384);
    let cancelled = false;
    const body = await sse(delta(full.slice(2)), delta("字")).text();
    const stream = new ReadableStream({
      start(controller) { controller.enqueue(Buffer.from(body)); },
      cancel() { cancelled = true; },
    });
    await expect(run(new Response(stream))).rejects.toMatchObject({ code: "ai_invalid_output", retryable: false });
    expect(cancelled).toBe(true);
  });
});
