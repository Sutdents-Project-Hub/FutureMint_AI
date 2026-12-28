import { invalidOutput, scopeError, unreachable } from "../contracts/aiErrors";
import { DomainError } from "../contracts/errors";

// At most the length accepted by completionJson, so an oversized reply is never retried.
const maxTextBytes = 16 * 1024;
// A complete event can include another copy of the JSON text and escaped characters.
const maxFrameBytes = 256 * 1024;
const tooLong = () => new DomainError("ai_invalid_output", "AI 回覆過長。", 503, false);

export async function readChatGptStream(response: Response, failure: (value: unknown, status?: number) => DomainError) {
  if (!response.body) throw unreachable();
  const reader = response.body.getReader();
  const decoder = new TextDecoder("utf-8", { fatal: true });
  let buffer = "", text = "", size = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) throw unreachable(); // EOF, including [DONE] alone, is never success.
      buffer += decoder.decode(value, { stream: true });
      let boundary;
      while ((boundary = /\r?\n\r?\n/.exec(buffer))) {
        const frame = buffer.slice(0, boundary.index);
        buffer = buffer.slice(boundary.index + boundary[0].length);
        if (Buffer.byteLength(frame) > maxFrameBytes) throw tooLong();
        const data = frame.split(/\r?\n/).filter(line => line.startsWith("data:"))
          .map(line => line.slice(5).trimStart()).join("\n");
        if (!data || data === "[DONE]") continue;
        const event = JSON.parse(data);
        switch (event.type) {
          case "response.output_text.delta":
            if (typeof event.delta !== "string") throw invalidOutput();
            size += Buffer.byteLength(event.delta);
            if (size > maxTextBytes) throw tooLong();
            text += event.delta;
            break;
          case "response.refusal.delta":
          case "response.refusal.done": throw scopeError();
          case "response.failed":
          case "error":
            throw failure(event.response?.error ?? event, event.status ?? event.response?.status_code ?? event.error?.status);
          case "response.incomplete":
            if (event.response?.error) throw failure(event.response.error, event.response.status_code);
            if (event.response?.incomplete_details?.reason === "content_filter") throw scopeError();
            throw new DomainError("ai_invalid_output", "AI 回覆未完成。", 503, false);
          case "response.completed":
            return { text, usage: event.response?.usage };
        }
      }
      if (Buffer.byteLength(buffer) > maxFrameBytes) throw tooLong();
    }
  } finally { await reader.cancel().catch(() => undefined); }
}
