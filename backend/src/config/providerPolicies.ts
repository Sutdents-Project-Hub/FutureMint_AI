export const providerIds = ["openai", "anthropic", "gemini", "xai"] as const;
export type ProviderId = typeof providerIds[number];

export type CredentialProvider = ProviderId | "chatgpt";

const model = (id: string, name: string, description: string, recommended = false) =>
  ({ id, name, description, recommended });

export const providers = {
  openai: {
    name: "OpenAI", product: "GPT", keyUrl: "https://platform.openai.com/api-keys", keyPlaceholder: "sk-…",
    notice: "費用由你的 OpenAI 帳戶支付。",
    models: [
      model("gpt-6-luna", "GPT-6 Luna", "回覆快、費用低，適合日常記帳", true),
      model("gpt-6.1-terra", "GPT-6.1 Terra", "適合分析較長的記帳描述"),
      model("gpt-6.2-sol", "GPT-6.2 Sol", "適合需要較多推理的問題"),
    ],
  },
  anthropic: {
    name: "Anthropic", product: "Claude", keyUrl: "https://platform.claude.com/settings/keys", keyPlaceholder: "sk-ant-…",
    notice: "費用由你的 Anthropic 帳戶支付。",
    models: [
      model("claude-haiku-5-5", "Claude Haiku 5.5", "適合日常記帳與簡短問題", true),
      model("claude-sonnet-5-6", "Claude Sonnet 5.6", "適合分析多筆收支"),
      model("claude-opus-5-6", "Claude Opus 5.6", "適合較複雜的描述"),
    ],
  },
  gemini: {
    name: "Google", product: "Gemini", keyUrl: "https://aistudio.google.com/apikey", keyPlaceholder: "AIza…",
    notice: "費用由你的 Google 帳戶支付。免費方案的內容可能由人工審閱，請勿輸入敏感資料。",
    models: [
      model("gemini-3.5-flash-lite", "Gemini 3.5 Flash-Lite", "適合快速記帳", true),
      model("gemini-3.8-flash", "Gemini 3.8 Flash", "適合較長的記帳描述"),
    ],
  },
  xai: {
    name: "xAI", product: "Grok", keyUrl: "https://console.x.ai/", keyPlaceholder: "xai-…",
    notice: "費用由你的 xAI 帳戶支付。",
    models: [
      model("grok-4.7", "Grok 4.7", "適合日常記帳與金融教育問題", true),
      model("grok-4.3", "Grok 4.3", "可用於收支分類與教材選題"),
    ],
  },
};

export const providerDeclarations = {
  // 2026-12-28 https://help.openai.com/en/articles/20001542-using-your-chatgpt-plan-in-other-apps-and-sites
  // https://help.openai.com/en/articles/5722486-how-your-data-is-used-to-improve-model-performance
  chatgpt: { recipients: ["OpenAI"], reviewed: true,
    dataTerms: "使用你自己的 ChatGPT 方案處理，用量計入你的方案。OpenAI 沒有特別說明經由其他 App 使用時的訓練與保存規則，並表示個人方案（Free、Plus、Pro）的內容可能用於訓練模型；你可以在 ChatGPT 的資料控制設定查看與調整。FutureMint 已關閉回應保存功能。" },
  // 2026-12-28 https://developers.openai.com/api/docs/guides/your-data
  openai: { recipients: ["OpenAI"], reviewed: true,
    dataTerms: "FutureMint 透過 OpenAI API 處理你送出的內容。OpenAI 表示 API 資料預設不用於訓練模型；為偵測濫用，內容可能留存最多 30 天，法律要求或防止傷害時可能更久。FutureMint 已關閉回應保存功能。" },
  // 2026-12-28 https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data
  // https://privacy.claude.com/en/articles/7996868-is-my-data-used-for-model-training
  anthropic: { recipients: ["Anthropic"], reviewed: true,
    dataTerms: "使用你自己的 Claude API 帳戶處理。Anthropic 表示商用 API 的輸入與輸出預設不用於訓練模型，一般在 30 天內自動刪除；違反使用政策、法律要求或特定模型的安全審查可能保存更久。" },
  // 2026-12-28 https://aistudio.google.com/docs/terms
  gemini: { recipients: ["Google"], reviewed: true,
    dataTerms: "使用你自己的 Gemini API 帳戶處理。付費方案的內容不用於改善 Google 產品，但會為偵測違規而保存一段有限時間；免費方案的內容可能被 Google 用於改善產品，並可能由人工審閱，請勿輸入敏感資料。Google 規定 API 使用者須年滿 18 歲。" },
  // 2026-12-28 https://docs.grok.com/developers/faq/security
  xai: { recipients: ["xAI (SpaceXSI)"], reviewed: true,
    dataTerms: "使用你自己的 xAI API 帳戶處理。SpaceXSI 表示未經明確許可不會用 API 內容訓練模型，請求與回覆預設保存 30 天供濫用稽核後自動刪除。" },
};

// 公開頁英文版使用；以中文原文為鍵，營運者自訂的說明維持原文。
export const providerTermsEnglish: Record<string, string> = {
  [providerDeclarations.chatgpt.dataTerms]: "Requests use your own ChatGPT plan and count toward its limits. OpenAI does not specify training and retention rules for use through other apps. It says content from personal plans (Free, Plus and Pro) may be used to train models. You can review and change your preferences in ChatGPT’s Data Controls. FutureMint has turned off response storage.",
  [providerDeclarations.openai.dataTerms]: "FutureMint processes the content you send through the OpenAI API. OpenAI states that API data is not used for model training by default. Content may be kept for up to 30 days to detect abuse, or longer where required by law or to prevent harm. FutureMint has turned off response storage.",
  [providerDeclarations.anthropic.dataTerms]: "Processed through your own Claude API account. Anthropic states that commercial API inputs and outputs are not used for model training by default and are generally deleted within 30 days. Policy violations, legal requirements or safety reviews for certain models may require longer retention.",
  [providerDeclarations.gemini.dataTerms]: "Processed through your own Gemini API account. Content on paid plans is not used to improve Google products but is kept for a limited time to detect violations. Content on free plans may be used by Google to improve products and may be reviewed by people, so do not enter sensitive data. Google requires API users to be 18 or older.",
  [providerDeclarations.xai.dataTerms]: "Processed through your own xAI API account. SpaceXSI states that API content is not used for model training without explicit permission. Requests and responses are kept for 30 days by default for abuse auditing and then deleted automatically.",
};
