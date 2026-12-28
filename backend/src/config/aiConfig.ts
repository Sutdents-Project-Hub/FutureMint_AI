import { createHash } from "node:crypto";
import { readChatGptConfig, type ChatGptConfig, type AppLinks } from "./chatgptConfig";
import { publicPolicyDefaults } from "./publicConfig";
import { providerDeclarations, providers, providerIds, type ProviderId } from "./providerPolicies";

export type AiProviderName = "demo" | "chatgpt" | ProviderId;
export interface AiPolicyMetadata {
  provider: AiProviderName;
  providerName: string;
  model: string;
  recipients: string[];
  dataTerms: string;
  reviewed: boolean;
  policyVersion: string;
}
export interface AiConfig {
  aiProvider: "demo" | "openai";
  model: string;
  apiKey?: string;
  totalBudgetMs: number;
  maxOutputTokens: number;
  policy: AiPolicyMetadata;
  privacyVersion: string;
  encryptionKey?: Buffer;
  previousKey?: Buffer;
  enabled: ProviderId[];
  giftDays: number;
  appLinks: AppLinks;
  chatgpt?: ChatGptConfig;
}
export const openAiBaseUrl = "https://api.openai.com/v1";
export class AiConfigurationError extends Error {
  constructor(public readonly missingNames: string[], public readonly invalidNames: string[]) {
    super(`Invalid configuration: ${[...missingNames, ...invalidNames].join(", ")}`);
    this.name = "AiConfigurationError";
  }
}

export function aiPolicy(source: "system" | "own", provider: AiProviderName, model: string,
  privacyVersion: string, declaration?: Pick<AiPolicyMetadata, "recipients" | "dataTerms" | "reviewed">,
  connectionId?: string): AiPolicyMetadata {
  const fields = declaration ?? (provider === "demo"
    ? { recipients: [], dataTerms: "資料只在本機示範處理，不傳送第三方 AI。", reviewed: true }
    : providerDeclarations[provider]);
  const providerName = provider === "demo" ? "離線展示" : provider === "chatgpt" ? "ChatGPT" : providers[provider].name;
  const fingerprint = createHash("sha256").update(JSON.stringify({
    source, provider, providerName, model, privacyVersion, ...fields, connectionId,
  })).digest("hex").slice(0, 24);
  return { provider, providerName, model, ...fields, policyVersion: `third-party-ai-v3-${fingerprint}` };
}

export const parseAiConfig = (env: NodeJS.ProcessEnv = process.env): AiConfig => {
  const invalid: string[] = [];
  const value = (name: string) => env[name]?.trim() || "";
  const number = (name: string, fallback: number, min: number, max: number) => {
    const n = Number(value(name) || fallback);
    if (!Number.isInteger(n) || n < min || n > max) invalid.push(name);
    return n;
  };
  const key = (name: string) => {
    if (!env[name]) return;
    const bytes = Buffer.from(env[name], "base64");
    if (bytes.length !== 32 || bytes.toString("base64") !== env[name]) invalid.push(name);
    return bytes;
  };
  const aiProvider = value("AI_PROVIDER") || "openai";
  if (aiProvider !== "openai" && aiProvider !== "demo") throw new AiConfigurationError([], ["AI_PROVIDER"]);
  const model = aiProvider === "demo" ? "deterministic-demo" : value("OPENAI_MODEL") || providers.openai.models[0].id;
  if (aiProvider === "openai" && !providers.openai.models.some(m => m.id === model)) invalid.push("OPENAI_MODEL");
  if (value("OPENAI_BASE_URL") && value("OPENAI_BASE_URL") !== openAiBaseUrl) invalid.push("OPENAI_BASE_URL");
  const privacyVersion = value("PRIVACY_POLICY_VERSION") || publicPolicyDefaults.PRIVACY_POLICY_VERSION;
  const totalBudgetMs = number("AI_OPERATION_TIMEOUT_MS", 12000, 1000, 15000);
  const maxOutputTokens = number("AI_MAX_OUTPUT_TOKENS", 2048, 256, 4096);
  const encryptionKey = key("AI_CREDENTIAL_ENCRYPTION_KEY");
  const previousKey = key("AI_CREDENTIAL_ENCRYPTION_KEY_PREVIOUS");
  // Gemini needs an explicit opt-in: Google restricts apps that minors are likely to use.
  const list = env.AI_BYOK_PROVIDERS?.trim() ?? "openai,anthropic,xai";
  const enabled = list && list !== "none" ? [...new Set(list.split(",").map(p => p.trim()))] : [];
  if (enabled.some(id => !providerIds.includes(id as ProviderId))) invalid.push("AI_BYOK_PROVIDERS");

  const recipientsText = value("OPENAI_DATA_RECIPIENTS");
  const recipients = [...new Set(["OpenAI", ...recipientsText.split(/[,，\n]/u).map(s => s.trim()).filter(Boolean)])].sort();
  const terms = value("OPENAI_DATA_TERMS_DISCLOSURE");
  const dataTerms = terms || providerDeclarations.openai.dataTerms;
  const flag = value("OPENAI_DATA_TERMS_REVIEWED");
  if (flag && !["true", "false"].includes(flag)) invalid.push("OPENAI_DATA_TERMS_REVIEWED");
  const reviewed = flag ? flag === "true" : !terms && !recipientsText && providerDeclarations.openai.reviewed;
  if (reviewed) {
    for (const [name, text] of Object.entries({ OPENAI_DATA_RECIPIENTS: recipientsText, OPENAI_DATA_TERMS_DISCLOSURE: dataTerms, PRIVACY_POLICY_VERSION: privacyVersion })) {
      if (/[<>]|待定|待確認|未定|未設定|未確認|placeholder/iu.test(text)) invalid.push(name);
    }
  }
  if (recipients.length > 20 || recipients.some(item => item.length > 200)) invalid.push("OPENAI_DATA_RECIPIENTS");
  if (dataTerms.length > 4000) invalid.push("OPENAI_DATA_TERMS_DISCLOSURE");
  const missing: string[] = [];
  const giftDays = number("AI_GIFT_DAYS", 30, 0, 3650);
  if (value("AI_GIFT_DAYS") && !/^\d+$/.test(value("AI_GIFT_DAYS"))) invalid.push("AI_GIFT_DAYS");
  const links = readChatGptConfig(env, missing, invalid);
  if (invalid.length || missing.length) throw new AiConfigurationError(missing, [...new Set(invalid)]);
  return { ...links, giftDays, aiProvider, model, apiKey: aiProvider === "openai" ? value("OPENAI_API_KEY") || undefined : undefined,
    totalBudgetMs, maxOutputTokens, privacyVersion, encryptionKey, previousKey, enabled: enabled as ProviderId[],
    policy: aiPolicy("system", aiProvider, model, privacyVersion, aiProvider === "demo" ? undefined : { recipients, dataTerms, reviewed }) };
};
