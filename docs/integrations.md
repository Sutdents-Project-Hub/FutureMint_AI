# 外部整合

API 呼叫的外部服務有三類：AI 供應商、證交所行情、郵件服務。部署平台與 GitHub 另見 [部署說明](deployment.md)。

## 整合狀態

| 整合 | 已實作 | 已驗證 | 尚未驗證 |
|---|---|---|---|
| OpenAI（系統預設） | Responses API、結構化輸出、`store:false`、逾時、429 與拒答處理 | 真實金鑰（2026-12-28，本機的正式映像）：記帳整理、學習計畫、教練、三種模型，以及自備金鑰的驗證、切換與移除；正式環境以合成帳號走過相同功能。結果見[測試指南](testing.md) | 長期費用、額度與回答品質 |
| Claude、Gemini、Grok（自備金鑰） | 各家連線、金鑰與模型驗證、加密保存、來源切換、重新同意 | 假連線與 PostgreSQL 測試；無效的假金鑰被 Claude 與 Grok 官方端點拒絕（Gemini 維持關閉，未連線） | Claude、Gemini、Grok 的真實金鑰、模型權限與回答品質 |
| ChatGPT 方案（OpenAI 登入） | 授權、代碼交換、token 加密與更新、串流推論、中斷連結 | 假的 OpenAI 服務與 PostgreSQL 測試 | 真實登入。要等 OpenAI 核發 client ID，目前關閉 |
| 證交所 OpenAPI | 每日成交資料、schema 驗證、快取、降級快照 | 假連線的單元測試；本機的正式映像與正式環境都取得真實行情（2026-12-28） | 上游欄位長期穩定性 |
| SMTP | TLS 寄信、驗證與重設信、錯誤過濾 | mock 測試 | 實際寄達、SPF／DKIM／DMARC、費用 |
| PostgreSQL | 全部資料存取、migration、冪等與帳號鎖 | 本機 PostgreSQL 17 與 18 整合測試，CI 使用 17；Railway 私有連線、migration 與重新部署後的資料保存 | 還原、正式容量 |

App 的換方案試算只用使用者自己輸入的價格，不接外部報價。`POST /api/subscriptions/compare` 只為舊版 App 保留，使用 `demoCatalog.ts` 的合成目錄。

## AI 供應商

### 可選模型

模型清單與資料說明以 `backend/src/config/providerPolicies.ts` 為準，每家的說明都附查證日期與官方網址。

| 供應商 | 用途 | 預設推薦 | 其他可選 |
|---|---|---|---|
| OpenAI | 系統預設、自備金鑰 | `gpt-6-luna` | `gpt-6.1-terra`、`gpt-6.2-sol` |
| Anthropic（Claude） | 自備金鑰 | `claude-haiku-5-5` | `claude-sonnet-5-6`、`claude-opus-5-6` |
| Google（Gemini） | 自備金鑰，預設不啟用 | `gemini-3.5-flash-lite` | `gemini-3.8-flash` |
| xAI（Grok） | 自備金鑰 | `grok-4.7` | `grok-4.3` |

選 `gpt-6-luna` 作系統預設，是因為本服務只做短文整理與教材選題，不需要長推理，而它支援結構化輸出，回覆快、費用低。不在清單內的模型一律拒絕。系統 AI 的 `OPENAI_BASE_URL` 只接受官方網址。

### 共用規則

- 主機固定在程式內，不接受自訂網址，不跟隨轉址：`api.openai.com`、`api.anthropic.com`、`generativelanguage.googleapis.com`、`api.grok.com`。
- 連線方式：OpenAI 與 Grok 用 Responses API 並明確 `store:false`；Claude 用 Messages 結構化輸出；Gemini 用 Interactions API（固定 revision `2026-05-20`、`store:false`）。
- 四家共用提示詞、範圍規則與輸出 schema。送出前把 schema 轉成各家共通的子集，回來後再用 Zod 完整驗證。
- 一次操作共用一個總時限（預設 12 秒），每次呼叫最多 8 秒，含格式修復與 429 重試最多兩次呼叫。
- 教育功能只選教材編號，正文來自受控教材。金額與日期由程式算。
- 記帳整理要求模型以新臺幣「元」填寫金額。金額剛好是原文數字的 100 倍時視為換算錯誤，重試一次，仍錯就請使用者改用手動輸入。
- 模型只給日期或漏掉時區時，以臺灣時間補齊。分帳只向模型要人數，每人金額由程式算。
- 即將扣款的訂閱會產生草稿，日期填預定扣款日，並提醒記下後會算進那個月的支出。
- 失敗時不換供應商，也不改用系統金鑰。
- 不記錄提示詞、原文、金鑰或供應商回應。

### 自備金鑰流程

1. 設定頁選供應商，輸入金鑰並選模型。僅限已完成現行聲明的 18 歲以上帳號。
2. API 向供應商驗證（最長 8 秒），通過後以 AES-256-GCM 加密保存。回應只顯示末四碼。
3. 使用者選擇改用該金鑰後，同意要重新確認，因為資料接收者改變。
4. 金鑰失效、額度不足或供應商無法連線時，直接告知，不改用系統金鑰。移除使用中的金鑰、供應商停用或帳號不再符合資格時，回到系統預設並重新同意。
5. 供應商可個別關閉：`AI_BYOK_PROVIDERS` 未設時為 `openai,anthropic,xai`，Gemini 要明確加入，空值或 `none` 全關。沒有 `AI_CREDENTIAL_ENCRYPTION_KEY` 時整個功能停用。

安全面的細節見 [安全與隱私](security-and-privacy.md)。

### ChatGPT 方案

使用者登入自己的 ChatGPT，AI 用量計入該方案，不用另外申請 API 金鑰。功能預設關閉。API 填入 `CHATGPT_OAUTH_CLIENT_ID`，且 App 打包時設定 `APP_LINK_HOST`，選項才會出現。

**為什麼要申請：** OpenAI 只讓開源、在使用者自己電腦上執行的工具免申請使用。FutureMint 是雲端服務，須[填表申請](https://openai.com/form/sign-in-with-chatgpt-interest/)。目前只開放給部分合作夥伴，其他申請者排候補，不保證核准。不可改用本機工具的共用 client ID。依據見 [方案使用範圍](https://developers.openai.com/siwc/token-sharing-open-source.md)與[申請 client ID](https://developers.openai.com/siwc/request-client-id.md)（2026-12-28 查證）。

**開通步驟：**

1. 由成年的家長或監護人填申請表，用途選「Sign in and ChatGPT plan use for AI requests」。Email 用之後管理 OpenAI Platform 組織的帳號。公司名稱照實寫學生專案，不虛構公司。
2. 核准後在 [OAuth apps](https://platform.openai.com/oauth-apps) 建立 App，填入隱私權與支援網址，callback 填 `<API 公開網址>/oauth/chatgpt/callback`。
3. 取得 client ID 後，在 API 填入 `CHATGPT_OAUTH_CLIENT_ID` 與 `APP_LINK_*`（有 secret 時一併），重新部署。`APP_LINK_*` 是 App 的 Apple Team ID 加 Bundle ID，以及 Android 套件名稱與簽章指紋。
4. App 打包時設定 `APP_LINK_HOST` 為 API 的網域，重新送審商店。iOS 須開啟 Associated Domains，並需 iOS 17.4 以上。
5. 用同一個 OpenAI 組織內的真實帳號走過連結、整理一筆記帳、重新開啟、中斷連結，再請 OpenAI 審查並發布。

**規則：**

- 只要求 `openid offline_access resource.invoke chatgpt.tokens.use.direct`，不讀 Email、姓名或 ChatGPT 對話。
- 推論用 Responses API 的串流模式並設 `store:false`。此路徑不支援限制輸出 token，改由 API 限制回覆長度。
- 模型從方案可用清單中，依 OpenAI 的允許清單順序選第一個。
- 用量用完、方案不適用或授權失效時直接告知，不改用系統 AI。
- 中斷連結或刪除帳號時，先請 OpenAI 撤銷授權。撤銷失敗仍會刪除本機保存的憑證，使用者也可在 ChatGPT 設定中移除。

### 各家資料處理說明

這是供應商的公開說法，不是本專案的保證。程式內的說明是依下列來源整理，營運者上線前要再讀過。

| 供應商 | 摘要 | 來源（2026-12-28 查證） |
|---|---|---|
| OpenAI | API 資料預設不用於訓練；為偵測濫用，內容可能留存最多 30 天，法律要求或防止傷害時可能更久；FutureMint 關閉回應保存 | [Your data](https://developers.openai.com/api/docs/guides/your-data) |
| ChatGPT 方案 | OpenAI 沒有說明經由其他 App 使用時的訓練與保存規則，並表示個人方案的內容可能用於訓練模型，可在資料控制設定調整 | [在其他 App 使用方案](https://help.openai.com/en/articles/20001542-using-your-chatgpt-plan-in-other-apps-and-sites)、[資料用途](https://help.openai.com/en/articles/5722486-how-your-data-is-used-to-improve-model-performance) |
| Anthropic | 商用 API 的輸入與輸出預設不用於訓練，一般 30 天內自動刪除；違反使用政策、法律要求或特定模型的安全審查可能保存更久 | [保存期限](https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data)、[訓練](https://privacy.claude.com/en/articles/7996868-is-my-data-used-for-model-training) |
| Google | 付費方案內容不用於改善 Google 產品，但為偵測違規保存一段時間；免費方案可能用於改善產品並由人工審閱；API 使用者須年滿 18 歲 | [Terms](https://aistudio.google.com/docs/terms) |
| xAI | 未經明確許可不用 API 內容訓練；請求與回覆預設保存 30 天供濫用稽核後自動刪除 | [Security FAQ](https://docs.grok.com/developers/faq/security) |

**Gemini：** Google 條款要求使用者年滿 18 歲，也限制用於以未滿 18 歲者為對象或可能由他們使用的應用。本服務開放 15 歲以上，即使只讓成年人填金鑰，仍可能不符。因此維持關閉，取得 Google 書面確認後才可加入 `AI_BYOK_PROVIDERS`。

系統 OpenAI 的接收者或條款可用 `OPENAI_DATA_RECIPIENTS`、`OPENAI_DATA_TERMS_DISCLOSURE` 覆寫。覆寫後不沿用內建的已確認狀態，須另設 `OPENAI_DATA_TERMS_REVIEWED=true`。標為已確認的內容若含 `<`、`>` 或「待定」等占位字樣，啟動失敗。

### 用量限制

| 對象 | 限制 |
|---|---|
| 系統 AI | 每人每日 30 次（`AI_DAILY_USER_LIMIT`）、全站每日 300 次（`AI_DAILY_GLOBAL_LIMIT`），同時最多 5 個（`AI_MAX_CONCURRENCY`） |
| 系統 AI 贈送期 | 註冊起 30 天（`AI_GIFT_DAYS`，`0` 為不限期） |
| 自備金鑰與 ChatGPT 方案 | 每人每日 200 次（`AI_BYOK_DAILY_USER_LIMIT`），不計入全站次數，仍受並行上限。ChatGPT 另受使用者方案的用量限制 |
| 輸出上限 | `AI_MAX_OUTPUT_TOKENS` 預設 2048（256–4096）；Claude 請求至少配 4096 |
| 逾時 | 伺服器總時限 `AI_OPERATION_TIMEOUT_MS` 預設 12000（1000–15000）；App 的 AI 請求等 20 秒，其餘 12 秒 |

次數以台北日期計算，在請求通過檢查時就扣，失敗的請求也算。這是次數限制，不是費用上限；請在 OpenAI 專案與平台另設費用上限。

## 證交所行情

- 來源：[臺灣證券交易所 OpenAPI](https://openapi.twse.com.tw/) 的 `/v1/exchangeReport/STOCK_DAY_ALL`（每日成交統計），不需金鑰。
- 只取五個內建教學標的：0050、1301、2330、2603、2886。五個都必須出現，否則視為失敗。
- 逾時 5 秒；成功結果快取 15 分鐘，同時的重複請求共用一次上游呼叫。
- 失敗時回標示 `educational-snapshot` 的版本化快照（失敗結果快取 2 分鐘），App 同時顯示來源與「降級資料」，不當成即時行情。
- 授權：政府資料開放平臺[資料集 11549](https://data.gov.tw/dataset/11549)採[政府資料開放授權條款第 1 版](https://data.gov.tw/license)，可用於產品但須標示出處。App 的「行情資料授權」畫面顯示機關、資料集、條款與非背書說明。這個授權不延伸到即時行情或其他來源。
- 虛擬訂單只寫入本系統資料庫，不送往證交所、券商或任何模擬交易帳戶。

## 郵件（SMTP）

預設關閉（`MAIL_PROVIDER` 未填或 `disabled`）。啟用時需要 `SMTP_HOST`、`SMTP_USER`、`SMTP_PASSWORD`、`SMTP_FROM` 與公開網址；port 只接受 465 或 587，強制 TLS 1.2 以上並驗證憑證，連線逾時 8 秒。寄出的信有 Email 驗證、密碼重設，以及舊式監護人確認與撤回。連結使用 URL fragment，30 分鐘到期。

設定步驟見 [部署說明](deployment.md)。實際寄達與網域驗證尚未驗證。

## 明確不整合

支付、銀行、電子發票、證券下單、Apple Pay、LINE Pay、簡訊、圖片上傳與 OCR、真實未成年人金融服務、遠端推播（APNs、FCM）。證交所 OpenAPI 只提供公開延遲行情，不建立真實證券帳戶。

若日後增加歷史 K 線或海外行情，必須由 API 端的 adapter 處理快取、授權標示、延遲提示與可重現的測試資料，不可讓 Client 持有金鑰。
