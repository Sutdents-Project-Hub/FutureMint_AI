import { publicOrigin, validatedHttpsUrl } from "./publicConfig";

export interface ChatGptConfig {
  clientId: string;
  clientSecret?: string;
  callbackUrl: string;
  returnUrl: string;
}
export interface AppLinks {
  appleIds: string[];
  androidPackage: string;
  fingerprints: string[];
}

export function readChatGptConfig(env: NodeJS.ProcessEnv, missing: string[], invalid: string[]) {
  const value = (name: string) => env[name]?.trim() || "";
  function list(name: string, format: RegExp) {
    if (!value(name)) return [];
    const items = value(name).split(",").map(item => item.trim());
    if (!items.every(item => format.test(item))) invalid.push(name);
    return [...new Set(items)];
  }
  const appleIds = list("APP_LINK_APPLE_APP_IDS", /^[A-Z0-9]{10}\.[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+$/);
  const androidPackage = value("APP_LINK_ANDROID_PACKAGE");
  const fingerprints = list("APP_LINK_ANDROID_CERT_SHA256", /^(?:[\da-f]{2}:){31}[\da-f]{2}$/i).map(s => s.toUpperCase());
  if (androidPackage && !/^[a-zA-Z]\w*(?:\.[a-zA-Z]\w*)+$/.test(androidPackage)) invalid.push("APP_LINK_ANDROID_PACKAGE");
  if (androidPackage && !fingerprints.length) missing.push("APP_LINK_ANDROID_CERT_SHA256");
  if (!androidPackage && fingerprints.length) missing.push("APP_LINK_ANDROID_PACKAGE");
  const appLinks: AppLinks = { appleIds, androidPackage, fingerprints };

  const clientId = value("CHATGPT_OAUTH_CLIENT_ID");
  if (!clientId) return { appLinks };
  // Only registered website clients. Never use dynamic registration or a CLI client.
  if (!/^oaiapp_[A-Za-z0-9_-]{4,200}$/.test(clientId)) invalid.push("CHATGPT_OAUTH_CLIENT_ID");
  if (!value("AI_CREDENTIAL_ENCRYPTION_KEY")) missing.push("AI_CREDENTIAL_ENCRYPTION_KEY");
  if (!appleIds.length && !androidPackage && !fingerprints.length) {
    missing.push("APP_LINK_APPLE_APP_IDS", "APP_LINK_ANDROID_PACKAGE", "APP_LINK_ANDROID_CERT_SHA256");
  }
  let base = "";
  try {
    const origin = publicOrigin(env);
    if (origin) base = validatedHttpsUrl(origin, "PUBLIC_BASE_URL", { requiredPath: "" }).origin;
    else missing.push("PUBLIC_BASE_URL");
  } catch { invalid.push(value("PUBLIC_BASE_URL") ? "PUBLIC_BASE_URL" : "RAILWAY_PUBLIC_DOMAIN"); }
  const chatgpt: ChatGptConfig = { clientId, clientSecret: value("CHATGPT_OAUTH_CLIENT_SECRET") || undefined,
    callbackUrl: base + "/oauth/chatgpt/callback", returnUrl: base + "/app/chatgpt" };
  return { appLinks, chatgpt };
}
