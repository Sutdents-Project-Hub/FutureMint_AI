import { describe, expect, it, vi } from "vitest";

import { StructuredAiProvider } from "../../src/adapters/structuredAiProvider";
import { DomainError } from "../../src/contracts/errors";

const validCapture = JSON.stringify({
  drafts: [
    {
      type: "expense",
      amountTwd: 75,
      category: "food",
      merchant: "珍奶",
      occurredAt: "2026-07-13T12:00:00+08:00",
      confidence: 0.93,
      missingFields: [],
    },
  ],
});

const completion = (content: string) => ({
  text: content,
});

describe("StructuredAiProvider", () => {
  it("validates structured capture output and marks its source", async () => {
    const create = vi.fn().mockResolvedValue(completion(validCapture));
    const provider = new StructuredAiProvider({
      transport: { generate: create },
      model: "gpt-6-luna",
    });

    const result = await provider.parseCapture({
      text: "今天買珍奶 75",
      locale: "zh-TW",
      referenceTime: "2026-07-13T12:00:00+08:00",
    });

    expect(result.drafts[0]).toMatchObject({
      type: "expense",
      amountMinor: 75,
      spendingIntent: "uncertain",
      intentReason: expect.stringContaining("自行確認"),
      source: "openai-ai",
      needsConfirmation: true,
    });
    expect(create).toHaveBeenCalledWith(
      expect.objectContaining({
        model: "gpt-6-luna",
        messages: expect.any(Array),
      }),
      expect.any(Object),
    );
    expect(create.mock.calls[0][0]).toHaveProperty("schema.additionalProperties", false);
  });

  it("accepts JSON wrapped in a markdown fence before validating it", async () => {
    const provider = new StructuredAiProvider({
      transport: { generate: vi
              .fn()
              .mockResolvedValue(completion(`\`\`\`json\n${validCapture}\n\`\`\``)) },
      model: "gpt-6-luna",
    });

    await expect(
      provider.parseCapture({
        text: "珍奶 75",
        locale: "zh-TW",
        referenceTime: "2026-07-13T12:00:00+08:00",
      }),
    ).resolves.toMatchObject({ drafts: [{ amountMinor: 75 }] });
  });

  it("normalizes nullable fields required by strict structured output", async () => {
    const create = vi.fn().mockResolvedValue(
      completion(
        JSON.stringify({
          drafts: [
            {
              type: "subscription",
              amountTwd: 75,
              category: "subscription",
              merchant: null,
              occurredAt: "2026-07-13T12:00:00+08:00",
              recurrence: { billingCycle: "monthly", nextBillingAt: null },
              splitParticipants: null,
              confidence: 0.93,
              missingFields: [],
            },
          ],
          clarificationQuestion: null,
          rejectedReason: null,
        }),
      ),
    );
    const provider = new StructuredAiProvider({
      transport: { generate: create },
      model: "gpt-6-luna",
    });

    const result = await provider.parseCapture({
      text: "訂閱 75",
      locale: "zh-TW",
      referenceTime: "2026-07-13T12:00:00+08:00",
    });

    expect(result.drafts[0]).not.toHaveProperty("merchant");
    expect(result.drafts[0].recurrence).toEqual({ billingCycle: "monthly" });
    expect(result.clarificationQuestion).toBeUndefined();
  });

  const reference = "2026-07-13T09:30:00+08:00";
  const draft = (fields: Record<string, unknown>) => completion(JSON.stringify({
    drafts: [{ type: "expense", amountTwd: 300, category: "food", merchant: null, occurredAt: reference, recurrence: null,
      splitParticipants: null, spendingIntent: "want", intentReason: null, confidence: 0.9, missingFields: [], ...fields }],
    clarificationQuestion: null, rejectedReason: null,
  }));
  const parse = (text: string, ...responses: { text: string }[]) => {
    const create = vi.fn();
    responses.forEach((response) => create.mockResolvedValueOnce(response));
    const logged: Record<string, unknown>[] = [];
    const provider = new StructuredAiProvider({ transport: { generate: create }, model: "gpt-6-luna", logger: (event) => logged.push(event) });
    return { create, logged, result: provider.parseCapture({ text, locale: "zh-TW", referenceTime: reference }) };
  };

  it("asks for whole dollars without exposing the minor-unit field name", async () => {
    const { create, result } = parse("晚餐 300", draft({}));
    expect((await result).drafts[0].amountMinor).toBe(300);
    const sent = JSON.stringify(create.mock.calls[0][0]);
    expect(sent).toContain("amountTwd");
    expect(sent).not.toMatch(/amountMinor|userShareMinor/u);
  });

  it.each([["買遊戲點數 300", 30000], ["買鞋子 1,200 元", 120000], ["午餐ＮＴ＄１２５", 12500], ["午餐 100 元", 10000],
    ["百貨公司買鞋 1,200 元", 120000], ["早餐 100，午餐 75", 7500]])(
    "retries an amount converted to cents: %s", async (text, amountTwd) => {
      const { create, result } = parse(text, draft({ amountTwd }), draft({ amountTwd: amountTwd / 100 }));
      expect((await result).drafts[0].amountMinor).toBe(amountTwd / 100);
      expect(create).toHaveBeenCalledTimes(2);
    });

  it("refuses to return an amount that stays converted to cents", async () => {
    const { logged, result } = parse("買遊戲點數 300", draft({ amountTwd: 30000 }), draft({ amountTwd: 30000 }));
    await expect(result).rejects.toMatchObject({ code: "ai_invalid_output" });
    expect(logged.filter(({ event }) => event === "openai_ai_invalid_output")).toHaveLength(2);
  });

  it.each([["加值悠遊卡5百", 500], ["100 張貼紙每張 3 元", 300], ["電影票兩張，每張 280", 560], ["冰美式 100", 100],
    ["收到5千元，早餐50元", 5000], ["薪水３萬，午餐３００元", 30000], ["六百元的鞋，搭車 6 元", 600], ["3 張票每張 200 元，搭車 6 元", 600]])(
    "keeps a correct amount: %s", async (text, amountTwd) => {
      const { create, result } = parse(text, draft({ amountTwd }));
      expect((await result).drafts[0].amountMinor).toBe(amountTwd);
      expect(create).toHaveBeenCalledTimes(1);
    });

  it.each([
    ["2026-07-13", reference],
    ["2026-07-12", "2026-07-12T12:00:00+08:00"],
    ["2026-07-12T18:05:00", "2026-07-12T18:05:00+08:00"],
    ["2026-07-12T10:05:00Z", "2026-07-12T10:05:00Z"],
    ["2026-07", reference],
    ["2026-08", "2026-08-01T12:00:00+08:00"],
  ])("completes the model date %s", async (occurredAt, expected) => {
    expect((await parse("晚餐 300", draft({ occurredAt })).result).drafts[0].occurredAt).toBe(expected);
  });

  it("asks for the date when the model only knows the month", async () => {
    const { drafts, clarificationQuestion } = await parse("Spotify 下個月要扣款", draft({ type: "subscription", category: "subscription",
      amountTwd: null, occurredAt: "2026-08", recurrence: { billingCycle: "monthly", nextBillingAt: "2026-09" }, missingFields: ["occurredAt"] })).result;
    expect(drafts[0].missingFields).toEqual(["amountMinor", "occurredAt"]);
    expect(drafts[0].recurrence?.nextBillingAt).toBe("2026-09-01T12:00:00+08:00");
    expect(clarificationQuestion).toContain("日期在未來");
  });

  it("calculates the user's share instead of trusting the model", async () => {
    expect((await parse("晚餐 390 四人分", draft({ amountTwd: 390, splitParticipants: 4 })).result).drafts[0].split)
      .toEqual({ participants: 4, userShareMinor: 98 });
  });

  it("omits a split that leaves less than one dollar each", async () => {
    expect((await parse("糖果 1 元三人分", draft({ amountTwd: 1, splitParticipants: 3 })).result).drafts[0]).not.toHaveProperty("split");
  });

  it.each([["2026-07-14", true], ["2026-08-08T09:00:00+08:00", true], ["2026-07-13T23:00:00+08:00", false], ["2026-07-13T16:30:00Z", true], ["2026-07-12", false]])(
    "warns before a payment dated %s is counted", async (occurredAt, warned) => {
      const result = await parse("Spotify 要扣 300", draft({ type: "subscription", category: "subscription", occurredAt })).result;
      expect(result.drafts).toHaveLength(1);
      expect(result.clarificationQuestion?.includes("日期在未來") ?? false).toBe(warned);
    });

  it("ignores the wording of texts the App never shows", async () => {
    for (const rejectedReason of ["", "No money event", "这不是记账"]) {
      const { create, result } = parse("哈囉", { text: JSON.stringify({ drafts: [], clarificationQuestion: "", rejectedReason }) });
      expect((await result).rejectedReason).toContain("目前無法辨識");
      expect(create).toHaveBeenCalledTimes(1);
    }
  });

  it("reports a missing amount under the App's field name", async () => {
    const [result] = (await parse("買了晚餐", draft({ amountTwd: null, splitParticipants: 2, missingFields: ["amountTwd"] })).result).drafts;
    expect(result.missingFields).toEqual(["amountMinor"]);
    expect(result).not.toHaveProperty("amountMinor");
    expect(result).not.toHaveProperty("split");
  });

  it("explains an empty result even when the model gives no reason", async () => {
    const empty = { text: JSON.stringify({ drafts: [], clarificationQuestion: "想記什麼？", rejectedReason: null }) };
    const nothing = await parse("今天天氣真好", empty).result;
    expect(nothing.rejectedReason).toBeTruthy();
    expect(nothing.clarificationQuestion).toBeUndefined();
    const mixed = JSON.parse(draft({}).text); mixed.rejectedReason = "沒有買耳機";
    expect((await parse("晚餐 300，沒有買耳機", { text: JSON.stringify(mixed) }).result).rejectedReason).toBeUndefined();
  });

  it("logs only field paths for an invalid output", async () => {
    const { logged, result } = parse("秘密商家 300", draft({ merchant: "秘密".repeat(60) }), draft({}));
    await result;
    expect(logged).toContainEqual({ event: "openai_ai_invalid_output", attempt: 1, fields: ["drafts.0.merchant"] });
    expect(JSON.stringify(logged)).not.toContain("秘密");
  });

  it("rejects malformed model output as a retryable sanitized domain error", async () => {
    const provider = new StructuredAiProvider({
      transport: { generate: vi
              .fn()
              .mockResolvedValue(completion('{"drafts":[{"amountTwd":-1}]}')) },
      model: "gpt-6-luna",
    });

    await expect(
      provider.parseCapture({
        text: "早餐 65",
        locale: "zh-TW",
        referenceTime: "2026-07-13T12:00:00+08:00",
      }),
    ).rejects.toMatchObject<Partial<DomainError>>({
      code: "ai_invalid_output",
      status: 503,
      retryable: true,
    });
  });

  it("retries one schema-invalid response with the correction contract", async () => {
    const create = vi
      .fn()
      .mockResolvedValueOnce(completion('{"drafts":[{"amountTwd":-1}]}'))
      .mockResolvedValueOnce(completion(validCapture));
    const provider = new StructuredAiProvider({
      transport: { generate: create },
      model: "gpt-6-luna",
    });

    await expect(
      provider.parseCapture({
        text: "早餐 65",
        locale: "zh-TW",
        referenceTime: "2026-07-13T12:00:00+08:00",
      }),
    ).resolves.toMatchObject({ drafts: [{ amountMinor: 75 }] });

    expect(create).toHaveBeenCalledTimes(2);
    expect(JSON.stringify(create.mock.calls[1][0])).toContain(
      "前一個輸出未通過格式或安全檢查",
    );
  });

  it("rejects a semantic type and category contradiction", async () => {
    const contradictory = JSON.stringify({
      drafts: [
        {
          type: "expense",
          amountTwd: 1500,
          category: "income",
          merchant: null,
          occurredAt: "2026-07-13T12:00:00+08:00",
          recurrence: null,
          splitParticipants: null,
          confidence: 0.9,
          missingFields: [],
        },
      ],
      clarificationQuestion: null,
      rejectedReason: null,
    });
    const provider = new StructuredAiProvider({
      transport: { generate: vi.fn().mockResolvedValue(completion(contradictory)) },
      model: "gpt-6-luna",
    });

    await expect(
      provider.parseCapture({
        text: "打工收入 1500",
        locale: "zh-TW",
        referenceTime: "2026-07-13T12:00:00+08:00",
      }),
    ).rejects.toMatchObject({ code: "ai_invalid_output", status: 503 });
  });

  it("retries one 429 without logging the original financial text", async () => {
    const rateLimit = Object.assign(new Error("rate limited"), {
      status: 429,
      headers: new Headers({ "retry-after": "0" }),
    });
    const create = vi
      .fn()
      .mockRejectedValueOnce(rateLimit)
      .mockResolvedValueOnce(completion(validCapture));
    const logged: unknown[] = [];
    const provider = new StructuredAiProvider({
      transport: { generate: create },
      model: "gpt-6-luna",
      sleep: async () => undefined,
      logger: (event) => logged.push(event),
    });

    await provider.parseCapture({
      text: "秘密商家消費 75",
      locale: "zh-TW",
      referenceTime: "2026-07-13T12:00:00+08:00",
    });

    expect(create).toHaveBeenCalledTimes(2);
    expect(JSON.stringify(logged)).not.toContain("秘密商家");
  });

  it("aborts a call that exceeds the configured per-call timeout", async () => {
    const create = vi.fn(
      (_body: unknown, options?: { signal?: AbortSignal }) =>
        new Promise((_resolve, reject) => {
          options?.signal?.addEventListener("abort", () =>
            reject(Object.assign(new Error("aborted"), { name: "AbortError" })),
          );
        }),
    );
    const provider = new StructuredAiProvider({
      transport: { generate: create },
      model: "gpt-6-luna",
      perCallTimeoutMs: 5,
      totalBudgetMs: 20,
    });

    await expect(
      provider.parseCapture({
        text: "早餐 65",
        locale: "zh-TW",
        referenceTime: "2026-07-13T12:00:00+08:00",
      }),
    ).rejects.toMatchObject({ code: "ai_timeout", status: 503 });
  });

  it("validates a bounded lesson without sending a full event ledger", async () => {
    const create = vi.fn().mockResolvedValue(
      completion(
        JSON.stringify({
          topic: "subscription",
        }),
      ),
    );
    const provider = new StructuredAiProvider({
      transport: { generate: create },
      model: "gpt-6-luna",
    });

    const lesson = await provider.generateLesson({
      userId: "demo-user",
      profile: {
        userId: "demo-user",
        monthlyBudgetMinor: 6000,
        goalName: "活動基金",
        goalTargetMinor: 12000,
        goalSavedMinor: 4200,
        goalDate: "2026-10-31",
        preferredTone: "supportive",
      },
      events: [
        {
          id: "event-1",
          userId: "demo-user",
          type: "subscription",
          amountMinor: 390,
          currency: "TWD",
          category: "subscription",
          merchant: "合成影音服務",
          occurredAt: "2026-07-01T08:00:00+08:00",
          createdAt: "2026-07-01T08:00:00+08:00",
          updatedAt: "2026-07-01T08:00:00+08:00",
        },
      ],
    });

    expect(lesson.source).toBe("openai-ai");
    expect(lesson.sourceEventIds).toEqual(["event-1"]);
    expect(JSON.stringify(create.mock.calls[0])).not.toContain("userId");
    expect(JSON.stringify(create.mock.calls[0])).not.toContain("amountMinor");
    expect(JSON.stringify(create.mock.calls[0])).toContain(
      "subscription",
    );
  });

  it("rejects lesson prose that invents numeric financial facts", async () => {
    const create = vi.fn().mockResolvedValue(
      completion(
        JSON.stringify({
          title: "固定支出",
          concept: "先檢查需求與資格。",
          example: "每月 390 元，一年就是 4680 元。",
          question: "你會先檢查什麼？",
          options: ["使用頻率", "方案資格"],
          action: "先檢查固定訂閱。",
          disclaimer: "內容僅供金融教育。",
        }),
      ),
    );
    const provider = new StructuredAiProvider({
      transport: { generate: create },
      model: "gpt-6-luna",
    });

    await expect(
      provider.generateLesson({
        userId: "demo-user",
        profile: {
          userId: "demo-user",
          monthlyBudgetMinor: 6000,
          goalName: "活動基金",
          goalTargetMinor: 12000,
          goalSavedMinor: 4200,
          goalDate: "2026-10-31",
          preferredTone: "supportive",
        },
        events: [],
      }),
    ).rejects.toMatchObject({ code: "ai_invalid_output", status: 503 });
  });

  it("renders only catalog prose from a validated topic selection", async () => {
    const create = vi.fn().mockResolvedValue(
      completion(
        JSON.stringify({
          topic: "risk",
        }),
      ),
    );
    const provider = new StructuredAiProvider({
      transport: { generate: create },
      model: "gpt-6-luna",
    });

    const reply = await provider.coach({
      topic: "risk",
      question: "什麼是分散風險？",
      scenarioId: "balanced",
    });

    expect(reply.source).toBe("openai-ai");
    expect(reply.disclaimer).toContain("不推薦");
  });

  it("rejects an English user-facing lesson instead of leaking it to the app", async () => {
    const create = vi.fn().mockResolvedValue(
      completion(
        JSON.stringify({
          title: "Money choices",
          concept: "Review your spending context before deciding.",
          example: "Write down one choice and compare its purpose.",
          question: "What would you check first?",
          options: ["Usage", "Purpose"],
          action: "Review one recent choice.",
          disclaimer: "For education only.",
        }),
      ),
    );
    const provider = new StructuredAiProvider({
      transport: { generate: create },
      model: "gpt-6-luna-lite",
    });

    await expect(
      provider.generateLesson({
        userId: "demo-user",
        profile: {
          userId: "demo-user",
          monthlyBudgetMinor: 6000,
          goalName: "活動基金",
          goalTargetMinor: 12000,
          goalSavedMinor: 4200,
          goalDate: "2026-10-31",
          preferredTone: "supportive",
          accountRole: "child",
        },
        events: [],
      }),
    ).rejects.toMatchObject({
      code: "ai_invalid_output",
      status: 503,
      retryable: true,
    });
  });
  it.each([
    { topic: "risk", answer: "把全部資金集中在單一股票", suggestions: ["立即買入"] },
    { topic: "buy-stock" },
    { answer: "集中持有就能賺更多", takeaway: "不要分散", suggestions: ["投入全部存款"] },
  ])("rejects arbitrary model advice even when a valid topic is included: %j", async (output) => {
    const provider = new StructuredAiProvider({ transport: { generate: vi.fn().mockResolvedValue(completion(JSON.stringify(output))) }, model: "test-model" });
    await expect(provider.coach({ topic: "risk", question: "如何看風險？" }))
      .rejects.toMatchObject({ code: "ai_invalid_output" });
  });

});
