import { describe, expect, it } from "vitest";
import { ConfigurationError, summarizeStartupError, validateStartupConfig } from "../../src/config/startupConfig";
// Pure validation fixture: synthetic credentials and a non-resolving SMTP host.
// Never connect this fixture to a real mail service.
const valid = (): NodeJS.ProcessEnv => ({ NODE_ENV: "production", AI_PROVIDER: "openai", DATA_PROVIDER: "postgres",
  DATABASE_URL: "postgresql://test:synthetic@127.0.0.1/futuremint_test", DATABASE_SSL: "false", OPENAI_MODEL: "gpt-6-luna", OPENAI_API_KEY: "synthetic-key",
  OPENAI_DATA_RECIPIENTS: "OpenAI,已確認上游", OPENAI_DATA_TERMS_DISCLOSURE: "合成測試條款", OPENAI_DATA_TERMS_REVIEWED: "true",
  PUBLIC_BASE_URL: "https://fcloud.org", SERVICE_OPERATOR: "Synthetic Test", SUPPORT_EMAIL: "support@fcloud.org", PRIVACY_POLICY_VERSION: "test-v1",
  DATA_REGION: "合成測試地區", BACKUP_RETENTION_DAYS: "30", MINIMUM_AGE: "15", MINOR_CONSENT_DISCLOSURE: "合成監護人條款",
  AI_DATA_TERMS_DISCLOSURE: "合成 AI 條款", PRIVACY_POLICY_REVIEWED: "true", ALLOWED_ORIGINS: "https://fcloud.org", MAIL_PROVIDER: "smtp",
  SMTP_HOST: "smtp.example.invalid", SMTP_PORT: "465", SMTP_USER: "synthetic", SMTP_PASSWORD: "synthetic", SMTP_FROM: "support@fcloud.org" });
describe("pure startup preflight", () => {
  it("validates demo without allocating network resources", () => expect(() => validateStartupConfig({ AI_PROVIDER: "demo", DATA_PROVIDER: "memory" })).not.toThrow());
  it("validates complete production declarations", () => expect(() => validateStartupConfig(valid())).not.toThrow());
  it("requires Taiwan age 15 and no demo production bypass", () => {
    for (const changes of [{ MINIMUM_AGE: "13" }, { AI_PROVIDER: "demo" }, { DATA_PROVIDER: "memory" }]) expect(() => validateStartupConfig({ ...valid(), ...changes })).toThrow(ConfigurationError);
    expect(() => validateStartupConfig({ ...valid(), MAIL_PROVIDER: "disabled", BACKUP_RETENTION_DAYS: "0" })).not.toThrow();
  });
  it("aggregates missing names and never logs values", () => {
    try { validateStartupConfig({ NODE_ENV: "production", AI_PROVIDER: "openai", DATA_PROVIDER: "postgres", DATABASE_URL: "secret-sentinel" }); throw new Error("expected rejection"); }
    catch (error) {
      expect(error).toBeInstanceOf(ConfigurationError);
      const summary = summarizeStartupError(error); const names = (error as ConfigurationError).issues.map((issue) => issue.name);
      expect(names).toEqual(expect.arrayContaining(["SUPPORT_EMAIL", "SERVICE_OPERATOR", "DATABASE_URL", "PUBLIC_BASE_URL"]));
      expect(JSON.stringify(summary)).not.toContain("secret-sentinel");
      expect(summary).toMatchObject({ phase: "configuration", errorType: "ConfigurationError" });
    }
  });
  it("only logs type and phase for unexpected SDK/DB errors", () => expect(JSON.stringify(summarizeStartupError(new Error("secret-value")))).not.toContain("secret-value"));
});

describe("AI gift and ChatGPT preflight", () => {
  const client = { DATA_PROVIDER: "memory", CHATGPT_OAUTH_CLIENT_ID: "oaiapp_synthetic" };
  const ios = { ...client, APP_LINK_APPLE_APP_IDS: "123456789A.org.synthetic.app", PUBLIC_BASE_URL: "https://fcloud.org",
    AI_CREDENTIAL_ENCRYPTION_KEY: Buffer.alloc(32, 1).toString("base64") };
  const invalid = (env: Record<string, string>, name: string) =>
    expect(() => validateStartupConfig(env)).toThrow(expect.objectContaining({
      issues: expect.arrayContaining([expect.objectContaining({ name })]),
    }));
  it("accepts both gift bounds, rejects malformed settings and names missing dependencies", () => {
    for (const days of ["0", "3650"]) validateStartupConfig({ ...ios, AI_GIFT_DAYS: days });
    for (const days of ["-1","3651","1.2","1e2","true"]) invalid({ ...ios, AI_GIFT_DAYS: days }, "AI_GIFT_DAYS");
    for (const name of ["AI_CREDENTIAL_ENCRYPTION_KEY","PUBLIC_BASE_URL","APP_LINK_APPLE_APP_IDS",
      "APP_LINK_ANDROID_PACKAGE","APP_LINK_ANDROID_CERT_SHA256"]) invalid(client, name);
    for (const id of ["dynamic_agent_client","unrelated-cli-id","oaiapp_!"]) invalid({ ...ios, CHATGPT_OAUTH_CLIENT_ID: id }, "CHATGPT_OAUTH_CLIENT_ID");
    for (const name of ["APP_LINK_APPLE_APP_IDS","APP_LINK_ANDROID_PACKAGE","APP_LINK_ANDROID_CERT_SHA256"]) invalid({ ...ios, [name]: "bad!" }, name);
    invalid({ ...ios, APP_LINK_ANDROID_PACKAGE: "org.synthetic.app" }, "APP_LINK_ANDROID_CERT_SHA256");
    validateStartupConfig({ ...ios, APP_LINK_APPLE_APP_IDS: "", APP_LINK_ANDROID_PACKAGE: "org.synthetic.app",
      APP_LINK_ANDROID_CERT_SHA256: Array(32).fill("BC").join(":") });
  });
});
