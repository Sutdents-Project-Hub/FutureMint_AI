import Anthropic from "@anthropic-ai/sdk";
import OpenAI from "openai";
import { z } from "zod";
import { openAiBaseUrl } from "../config/aiConfig";
import { providers, type ProviderId } from "../config/providerPolicies";
import { invalidKey, invalidModel, invalidOutput, quotaError, scopeError, unreachable } from "../contracts/aiErrors";
import { DomainError } from "../contracts/errors";
import type { AiTransport, StructuredRequest } from "./structuredAiProvider";

type Fetch = typeof globalThis.fetch;
const system = ({ messages }: StructuredRequest) => messages.filter(m => m.role === "system").map(m => m.content).join("\n");
const input = ({ messages }: StructuredRequest) => messages.find(m => m.role === "user")!.content;

function responses(provider: "openai" | "xai", apiKey: string, fetch: Fetch): AiTransport {
  const client = new OpenAI({
    apiKey, baseURL: provider === "openai" ? openAiBaseUrl : "https://api.grok.com/v1",
    project: null, organization: null, maxRetries: 0, logLevel: "off", fetch,
  });
  return {
    async verify(model, signal) { await client.models.retrieve(model, { signal }); },
    async generate(request, { signal }) {
      const response = await client.responses.create({
        model: request.model, instructions: system(request), input: input(request), store: false,
        ...(provider === "openai" ? { reasoning: { effort: "low" as const } } : {}),
        max_output_tokens: request.maxOutputTokens,
        text: { format: { type: "json_schema", name: request.schemaName, strict: true, schema: request.schema } },
      }, { signal });
      const parts = response.output?.flatMap(block => block.type === "message" ? block.content : []) ?? [];
      if (parts.some(p => p.type === "refusal") || response.incomplete_details?.reason === "content_filter") throw scopeError();
      if (response.status !== "completed") throw invalidOutput();
      return { text: parts.map(p => p.type === "output_text" ? p.text : "").join(""), usage: { ...response.usage } };
    },
  };
}

function claude(apiKey: string, fetch: Fetch): AiTransport {
  const client = new Anthropic({ apiKey, baseURL: "https://api.anthropic.com", maxRetries: 0, logLevel: "off", fetch });
  return {
    async verify(model, signal) { await client.models.retrieve(model, {}, { signal }); },
    async generate(request, { signal }) {
      const response = await client.messages.create({
        model: request.model, max_tokens: Math.max(4096, request.maxOutputTokens),
        system: system(request), messages: [{ role: "user", content: input(request) }],
        output_config: { effort: "low", format: { type: "json_schema", schema: request.schema } },
      }, { signal });
      if (response.stop_reason === "refusal") throw scopeError();
      if (response.stop_reason !== "end_turn") throw invalidOutput();
      return { text: response.content.map(p => p.type === "text" ? p.text : "").join(""), usage: { ...response.usage } };
    },
  };
}

const interaction = z.object({
  status: z.string(),
  steps: z.array(z.object({
    type: z.string(), finish_reason: z.string().nullish(),
    content: z.array(z.object({ type: z.string(), text: z.string().optional() })).optional(),
  })).optional(),
});
function gemini(apiKey: string, fetch: Fetch): AiTransport {
  // Only two HTTP operations. Pin the Interactions revision and disable persistence explicitly.
  async function send(path: string, signal: AbortSignal, body?: object) {
    const response = await fetch("https://generativelanguage.googleapis.com/v1beta/" + path, {
      method: body ? "POST" : "GET", signal,
      headers: { "x-goog-api-key": apiKey, ...(body ? { "Content-Type": "application/json", "Api-Revision": "2026-05-20" } : {}) },
      body: body ? JSON.stringify(body) : undefined,
    });
    const result = await response.json().catch(() => null);
    if (!response.ok) throw { status: response.status, headers: response.headers, error: result?.error };
    return result;
  }
  return {
    async verify(model, signal) {
      const result = await send("models/" + encodeURIComponent(model), signal);
      if (!result?.name) throw unreachable();
    },
    async generate(request, { signal }) {
      const result = interaction.safeParse(await send("interactions", signal, {
        model: request.model, input: input(request), system_instruction: system(request), store: false,
        generation_config: { thinking_level: "low", max_output_tokens: request.maxOutputTokens },
        response_format: { type: "text", mime_type: "application/json", schema: request.schema },
      }));
      if (!result.success) throw invalidOutput();
      const { status, steps } = result.data;
      const output = steps?.findLast(step => step.type === "model_output");
      if (["blocked", "refused"].includes(status) || steps?.some(step => step.type === "refusal") ||
        /safety|block|refus|prohibited/i.test(output?.finish_reason ?? "") ||
        output?.content?.some(p => p.type === "refusal")) throw scopeError();
      if (status !== "completed" || !output || /max_tokens|length/i.test(output.finish_reason ?? "")) throw invalidOutput();
      return { text: output.content?.map(p => p.type === "text" ? p.text : "").join("") ?? "" };
    },
  };
}

function translate(error: unknown, verifying: boolean, own: boolean): never {
  if (error instanceof DomainError) throw error;
  type Detail = { code?: string; type?: string; status?: string; message?: string };
  const { status, error: envelope } = (error ?? {}) as { status?: number; error?: string | Detail & { error?: Detail } };
  // xAI returns {"code":"…","error":"message"}, so the envelope can be the message itself.
  const body: Detail | undefined = typeof envelope === "string" ? { message: envelope } : envelope?.error ?? envelope;
  if (own) {
    if (status === 402 || /insufficient_quota|resource_exhausted|credit balance|billing_hard_limit|quota exceeded|insufficient credits|any credits/i.test(
      [body?.code, body?.type, body?.status, body?.message].join(" "))) throw quotaError();
    if (status === 401 || status === 403 || (status === 400 && /api key/i.test(body?.message ?? ""))) throw invalidKey();
    if (status === 404 || (status === 400 && (verifying || /model/i.test(body?.message ?? "")))) throw invalidModel();
    if (verifying || !status || status >= 500) throw unreachable();
  }
  // The engine handles transient throttling and SDK timeouts, without logging response bodies.
  throw error;
}

export function createTransport(provider: ProviderId, apiKey: string, own: boolean, fetch: Fetch = globalThis.fetch): AiTransport {
  const fixedFetch: Fetch = (url, init) => fetch(url, { ...init, redirect: "error" });
  const client = provider === "anthropic" ? claude(apiKey, fixedFetch)
    : provider === "gemini" ? gemini(apiKey, fixedFetch) : responses(provider, apiKey, fixedFetch);
  const checkModel = (model: string) => {
    if (!providers[provider].models.some(m => m.id === model)) throw invalidModel();
  };
  return {
    async verify(model, signal) {
      checkModel(model);
      try { await client.verify(model, signal); }
      catch (error) { translate(error, true, own); }
    },
    async generate(request, options) {
      checkModel(request.model);
      try {
        const result = await client.generate(request, options);
        if (result.text.includes(apiKey)) throw invalidOutput();
        return result;
      }
      catch (error) { translate(error, false, own); }
    },
  };
}
