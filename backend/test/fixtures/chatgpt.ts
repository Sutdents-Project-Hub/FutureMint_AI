import { generateKeyPairSync, randomBytes } from "node:crypto";
import { SignJWT } from "jose";
import { vi } from "vitest";

const pair = generateKeyPairSync("rsa", { modulusLength: 2048 });
const wrong = generateKeyPairSync("rsa", { modulusLength: 2048 });
export const origin = "https://synthetic.up.railway.app";
export const clientId = "oaiapp_synthetic";
export const planEnv = {
  DATA_PROVIDER: "memory", AI_PROVIDER: "openai", PUBLIC_BASE_URL: origin,
  OPENAI_API_KEY: "synthetic-system-key", AI_CREDENTIAL_ENCRYPTION_KEY: randomBytes(32).toString("base64"),
  CHATGPT_OAUTH_CLIENT_ID: clientId, APP_LINK_APPLE_APP_IDS: "123456789A.org.synthetic.app",
  PRIVACY_POLICY_REVIEWED: "true", SUPPORT_EMAIL: "test@fcloud.org", SERVICE_OPERATOR: "Synthetic", DATA_REGION: "Synthetic",
};
export const scope = "openid offline_access resource.invoke chatgpt.tokens.use.direct";
export const issuer = "https://auth.openai.com";
export const resource = "https://api.openai.com/v1";
export const formUrl = issuer + "/api/accounts/oauth/";
export const sse = (...events: object[]) => new Response(events.map(event => "data: " + JSON.stringify(event) + "\r\n\r\n").join(""));
export const delta = (delta: string) => ({ type: "response.output_text.delta", delta });
export const completed = { type: "response.completed", response: { usage: { total_tokens: 5 } } };
export const question = { topic: "general", question: "如何記帳？" } as const;

export class FakePlan {
  time = Date.now();
  now = () => this.time;
  nonce = "";
  subject = "synthetic-identity";
  issuer = issuer;
  audience = clientId;
  signatureValid = true;
  scope = scope;
  lifetime = 3600;
  jwtLifetime = 600;
  models = [{ slug: "gpt-6.2-sol", visibility: "list" }, { slug: "gpt-6-luna", visibility: "hidden" },
    { slug: "gpt-6.1-terra", visibility: "list" }];
  exchanges = 0;
  refreshes: string[] = [];
  revoked: string[] = [];
  revokeFails = false;
  refreshFailure?: () => Response;
  reply = () => sse(delta('{"topic":"risk"}'), completed);
  fetch = vi.fn(async (url: string, init: RequestInit) => {
    const form = new URLSearchParams(init.body as string);
    if (url === formUrl + "token") {
      if (form.get("grant_type") === "refresh_token") {
        this.refreshes.push(form.get("refresh_token")!);
        if (this.refreshFailure) return this.refreshFailure();
        return Response.json({ access_token: "new-access-" + this.refreshes.length, refresh_token: "new-refresh-" + this.refreshes.length,
          expires_in: 3600, token_type: "Bearer", scope: this.scope });
      }
      this.exchanges++;
      const jwt = await new SignJWT({ nonce: this.nonce }).setProtectedHeader({ alg: "RS256", kid: "fake" })
        .setSubject(this.subject).setAudience(this.audience).setIssuer(this.issuer)
        .setIssuedAt(Math.floor(this.time / 1000)).setExpirationTime(Math.floor(this.time / 1000) + this.jwtLifetime)
        .sign(this.signatureValid ? pair.privateKey : wrong.privateKey);
      return Response.json({ id_token: jwt, scope: this.scope, expires_in: this.lifetime,
        access_token: "private-access-" + this.exchanges, refresh_token: "private-refresh-" + this.exchanges, token_type: "Bearer" });
    }
    if (url === formUrl + "revoke") {
      this.revoked.push(form.get("token")!);
      if (this.revokeFails) throw new Error("offline");
      return new Response(null);
    }
    if (url === issuer + "/.well-known/jwks.json") {
      return Response.json({ keys: [{ ...pair.publicKey.export({ format: "jwk" }), kid: "fake", alg: "RS256" }] });
    }
    if (url === resource + "/models") return Response.json({ models: this.models });
    if (url === resource + "/responses") return this.reply();
    throw new Error("Unexpected URL");
  });
}
