import { describe, expect, it } from "vitest";

import { parseRuntimeConfig } from "../../src/http/runtime";

describe("parseRuntimeConfig", () => {
  it("selects explicit demo and memory providers", () => {
    expect(
      parseRuntimeConfig({
        AI_PROVIDER: "demo",
        DATA_PROVIDER: "memory",
      }),
    ).toEqual({
      mode: "demo",
      aiProvider: "demo",
      dataProvider: "memory",
    });
  });

  it("selects hosted mode when either hosted adapter is configured", () => {
    expect(
      parseRuntimeConfig({
        AI_PROVIDER: "openai",
        DATA_PROVIDER: "postgres",
      }).mode,
    ).toBe("hosted");
  });

  it("requires the complete production provider pair", () => {
    expect(() =>
      parseRuntimeConfig({
        NODE_ENV: "production",
        AI_PROVIDER: "demo",
        DATA_PROVIDER: "postgres",
      }),
    ).toThrow("AI_PROVIDER=openai and DATA_PROVIDER=postgres");

    expect(
      parseRuntimeConfig({
        NODE_ENV: "production",
        AI_PROVIDER: "openai",
        DATA_PROVIDER: "postgres",
      }),
    ).toMatchObject({ mode: "hosted" });
  });

  it("permits official OpenAI with PostgreSQL in production", () => {
    expect(parseRuntimeConfig({ NODE_ENV: "production", AI_PROVIDER: "openai", DATA_PROVIDER: "postgres" })).toMatchObject({ mode: "hosted", aiProvider: "openai" });
  });
  it("defaults only the AI provider and still requires a data provider", () => {
    expect(() => parseRuntimeConfig({})).toThrow("DATA_PROVIDER");
    expect(parseRuntimeConfig({ DATA_PROVIDER: "memory" }).aiProvider).toBe("openai");
    expect(() => parseRuntimeConfig({ AI_PROVIDER: "liangjie", DATA_PROVIDER: "postgres" })).toThrow("AI_PROVIDER");
  });
});
