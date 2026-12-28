# FutureMint AI Backend

Fastify API。負責帳號、記帳、訂閱、家庭摘要、學習計畫、AI 呼叫與公開隱私頁。App 與 Web 只經由這支 API 存取資料與 AI，不持有資料庫連線字串，也不內建或保存 AI 金鑰。

技術：Node.js 26 LTS（`.nvmrc` 為 26.15.1）、TypeScript 7、Fastify 5、PostgreSQL（正式環境 18，本機與 CI 17）、Zod、Vitest。套件管理用 npm。

整體設計見 [架構](../docs/architecture.md)；資料表見 [資料與保存](../docs/data-and-storage.md)；安全規則見 [安全與隱私](../docs/security-and-privacy.md)；供應商見 [外部整合](../docs/integrations.md)；環境變數與部署見 [部署](../docs/deployment.md)。

## 本機執行

```bash
cd backend
nvm use          # 或安裝 Node.js 26.15.x
npm ci
test -e .env || cp .env.example .env   # 不覆蓋既有設定
```

`.env` 已被 Git 忽略，只放本機值。

### 記憶體模式

不需要資料庫，重啟後資料消失，適合快速開發與測試。`AI_PROVIDER=demo` 使用確定性的內建回答，不連外。

```bash
DATA_PROVIDER=memory AI_PROVIDER=demo npm run dev
```

### PostgreSQL 模式

```bash
# 在 .env 設定 DATA_PROVIDER=postgres 與 DATABASE_URL
npm run migrate
npm run dev
```

`npm run migrate` 直接對 `DATABASE_URL` 執行，不看 `DATA_PROVIDER`，也不做正式環境的設定檢查，執行前先確認網址指向本機資料庫。

`npm run dev` 不會自動套用 migration，有新的 migration 時先執行 `npm run migrate`；Docker 映像才會在啟動時自動套用。本機三容器整合驗證可用根目錄 `compose.yaml`，只供本機，不是正式入口。

啟動後確認：

```bash
curl http://localhost:3000/api/health
```

`NODE_ENV=production` 要求 `AI_PROVIDER=openai`、`DATA_PROVIDER=postgres`，並需完整的營運者與隱私設定；缺少時啟動失敗並列出變數名稱。

## 目錄

| 路徑 | 內容 |
|---|---|
| `src/main.ts` | 啟動、優雅關閉與背景維護 |
| `src/http/` | 路由、認證、限流、公開頁（`server.ts`、`authentication.ts`、`sharedRateLimit.ts`、`publicPages.ts`） |
| `src/application/` | 用例與連接埠（`futureMintService.ts`、`aiSettings.ts`、`aiRequestGate.ts`、`aiCredentials.ts`） |
| `src/domain/` | 預算、訂閱、冪等鍵、FutureSeed、投資練習等純邏輯 |
| `src/adapters/` | PostgreSQL 與記憶體儲存、AI 供應商與傳輸、證交所行情、教育目錄 |
| `src/auth/` | 密碼、工作階段、驗證信與重設信 |
| `src/config/` | 環境變數解析與公開說明（`providerPolicies.ts`、`publicConfig.ts`） |
| `src/contracts/` | Zod schema、資料型別、錯誤碼、服務政策 |
| `migrations/` | 編號 SQL，001 至 014 |
| `scripts/` | migrate、preflight、種子、擷取評估、還原對帳 |
| `public/` | 公開頁用的 App 圖示 |
| `test/` | `adapters`、`application`、`auth`、`config`、`domain`、`http` 與 `fixtures` |
| `reports/` | 30 筆合成輸入的擷取評估結果 |

## npm 指令

| 指令 | 用途 |
|---|---|
| `npm run dev` | 以 `tsx watch` 執行，改檔重啟 |
| `npm run build` | 清除 `dist/`、編譯並複製 `public/` |
| `npm start` | 執行 `dist/src/main.js` |
| `npm run typecheck` | 型別檢查，不輸出 |
| `npm test` | Vitest 單次執行 |
| `npm run test:watch` | Vitest 監看 |
| `npm run migrate` | 建置後套用 migration |
| `npm run preflight` | 建置後只檢查設定，不啟動服務 |
| `npm run seed:postgres-demo` | 寫入合成種子，需 `ALLOW_DEMO_SEED=true`，只限本機與測試 |
| `npm run evaluate:captures` | 以 30 筆合成輸入評估自然語言解析 |
| `npm run audit:production` | 檢查正式相依套件的 high 以上弱點 |
| `npm run watch`、`npm run clean` | 持續編譯、清除 `dist/` |

還原後的刪除對帳是獨立工具，不在 npm scripts。用法見 [部署](../docs/deployment.md)。

## HTTP 介面

路徑都在 `/api` 之下，除非另有標示。回應成功時為 `{ "requestId", "data" }`；`/api/health` 例外，欄位直接放在最外層。未標示「公開」的路由需要 `Authorization: Bearer <工作階段 token>`。

建立與修改資料的路由在正式環境還要求帳號已具備服務資格（年齡聲明與必要的監護人聲明）；刪除事件、停止追蹤訂閱、停用邀請碼與離開家庭不需要。標示「使用 AI」的四條路由另要求有效的 AI 同意，離線 `demo` 除外。啟用 SMTP 時，未驗證 Email 的帳號只能使用帳號、資格與匯出相關的少數路由。細節見 [安全與隱私](../docs/security-and-privacy.md)。

### 狀態與政策

| 方法 | 路徑 | 說明 |
|---|---|---|
| GET | `/api/health` | 公開。200 回 `status`、`version`、`mode`、`aiProvider`、`dataProvider`；資料庫不通回 503 `service_not_ready` |
| GET | `/api/service-policy` | 公開。年齡、政策版本、AI 供應商說明、註冊與郵件狀態 |
| GET | `/api/education/catalog` | 公開。受控的教育內容目錄 |

### 帳號

| 方法 | 路徑 | 說明 |
|---|---|---|
| POST | `/api/auth/register` | 公開。註冊，201 |
| POST | `/api/auth/login` | 公開。登入 |
| GET | `/api/auth/me` | 目前帳號 |
| POST | `/api/auth/logout` | 登出 |
| DELETE | `/api/auth/account` | 刪除帳號與全部資料 |
| POST | `/api/auth/email-verification/request` | 寄出驗證信，需 SMTP |
| POST | `/api/auth/email-verification/confirm` | 公開。以信件 token 確認 |
| POST | `/api/auth/password-reset/request` | 公開。寄出重設信，需 SMTP |
| POST | `/api/auth/password-reset/confirm` | 公開。以信件 token 設定新密碼 |

### 隱私與資格

| 方法 | 路徑 | 說明 |
|---|---|---|
| GET | `/api/privacy/eligibility` | 服務資格狀態 |
| PUT | `/api/privacy/age-declaration` | 年齡聲明 |
| POST | `/api/privacy/guardian-consent/in-app` | App 內監護人聲明 |
| POST | `/api/privacy/guardian-consent/request` | 舊式 Email 流程：寄出確認信，需 SMTP |
| POST | `/api/privacy/guardian-consent/confirm`、`/withdraw` | 公開。舊式流程，以信件 token 確認或撤回 |
| POST | `/api/privacy/guardian-consent/withdrawal-request` | 公開。舊式流程：寄出撤回信，需 SMTP |
| DELETE | `/api/privacy/guardian-consent` | 撤回監護人聲明 |
| GET、PUT | `/api/privacy/ai-consent` | 讀取與設定目前 AI 來源的同意 |
| GET | `/api/privacy/export` | 匯出自己的資料 |

### AI 設定

| 方法 | 路徑 | 說明 |
|---|---|---|
| GET | `/api/ai/settings` | 目前來源、可用供應商、限制原因 |
| PUT | `/api/ai/settings/source` | 切換系統、自備金鑰或已連結的 ChatGPT 方案 |
| PUT、DELETE | `/api/ai/credentials/:provider` | 儲存或移除自備金鑰 |
| POST | `/api/ai/credentials/:provider/test` | 驗證已儲存的金鑰 |
| POST | `/api/ai/chatgpt/authorize` | 傳入 `{}`，取得 `authorizationUrl`、`returnUrl`、`expiresAt` |
| POST | `/api/ai/chatgpt/complete` | 同一工作階段傳入 `{ "code": "…" }`，完成連結、選用 ChatGPT 並回傳設定 |
| DELETE | `/api/ai/chatgpt` | 取消待完成的連結並移除已存憑證，回傳設定。若正在使用則回到系統來源 |

`GET /api/ai/settings` 的 `gift` 包含 `active`、`endsAt`、`days` 與 `dailyLimit`。無期限或 demo 時為 `null`。`active.unavailableReason` 為 `null`、`gift-ended`、`reconnect` 或 `not-configured`。`own.providers` 仍只列出四家 API 金鑰供應商。`own.chatgpt` 另列 `enabled`、`connected`、`needsReconnect`、`model`、`modelName`、`connectedAt` 與 `policy`。

要切回已連結的方案，傳入 `{ "source": "own", "provider": "chatgpt" }`。成功連結或重新連結後，必須依新版本重新同意 AI 資料處理。ChatGPT 產生的記帳與教材來源沿用 `openai-ai`。

### 個人與家庭

| 方法 | 路徑 | 說明 |
|---|---|---|
| GET、PUT | `/api/profile` | 個人設定 |
| GET | `/api/family` | 家庭狀態與摘要 |
| POST | `/api/family/invite`、`/invite/rotate` | 建立、更換邀請碼（`invite` 為 201） |
| DELETE | `/api/family/invite` | 撤銷邀請碼 |
| POST | `/api/family/join`、`/leave` | 加入、離開 |

### 記帳與分析

| 方法 | 路徑 | 說明 |
|---|---|---|
| POST | `/api/captures/parse` | 自然語言解析為草稿，使用 AI |
| GET | `/api/money-events` | 帶 `limit` 或 `cursor` 時回 `items` 與 `nextCursor`（預設 50、最多 100 筆）；都不帶時回陣列，最多 100 筆，下一頁在 `x-next-cursor` 標頭 |
| POST | `/api/money-events` | 新增（201，本文帶 `idempotencyKey`） |
| PUT、DELETE | `/api/money-events/:eventId` | 修改、刪除 |
| GET | `/api/dashboard`、`/api/insights` | 預算摘要與回饋 |
| GET、POST | `/api/subscriptions` | 列表、新增（201） |
| PUT、DELETE | `/api/subscriptions/:subscriptionId` | 修改、停止追蹤（保留付款紀錄） |
| POST | `/api/subscriptions/compare` | 舊版 App 的方案比較，使用合成目錄 |

### 學習與預覽

| 方法 | 路徑 | 說明 |
|---|---|---|
| POST | `/api/lessons/generate` | 產生微課程，使用 AI |
| GET | `/api/lessons/current` | 目前課程 |
| PATCH | `/api/lessons/:lessonId` | 更新進度 |
| GET | `/api/learning-plan` | 學習計畫，使用 AI |
| POST | `/api/future-seed/preview`、`/simulate` | 確定性的儲蓄與複利預覽 |
| POST | `/api/coach/chat` | 金錢決策教練，使用 AI |

### 投資練習

| 方法 | 路徑 | 說明 |
|---|---|---|
| GET | `/api/market/quotes` | 公開。證交所行情與降級快照 |
| GET | `/api/investment-lab` | 練習帳戶 |
| POST | `/api/investment-lab/orders` | 虛擬下單，201 |
| POST | `/api/investment-lab/dice` | 隨機情境 |

### 公開頁（不在 `/api` 之下）

| 路徑 | 說明 |
|---|---|
| `/oauth/chatgpt/callback` | OpenAI 授權導回。302 至同一公開網址的 `/app/chatgpt`，僅附一次性 `code` 或 `error=cancelled\|failed\|not_eligible` |
| `/app/chatgpt` | App 沒有接到連結時的中英文提示頁。功能關閉時回 404 |
| `/.well-known/apple-app-site-association`、`/.well-known/assetlinks.json` | iOS 與 Android 網站關聯。未設定的平台回 404 |
| `/privacy`、`/support` | 隱私與支援頁。政策尚未確認時回 503 |
| `/account/verify`、`/account/reset-password` | 信件連結頁 |
| `/account/guardian-consent`、`/account/guardian-withdraw` | 舊式監護人信件連結頁 |
| `/public.css`、`/account-actions.js`、`/app-icon.png` | 公開頁資源 |

## 回應與錯誤

錯誤格式：

```json
{ "code": "validation_error", "message": "…", "retryable": false, "requestId": "…", "fieldErrors": {} }
```

`fieldErrors` 只在欄位驗證失敗時出現。JSON 回應都帶 `requestId`，日誌與回報以它對照；公開頁與 CORS 預檢沒有。

| 狀態 | `code` |
|---|---|
| 400 | `invalid_json` |
| 403 | `cors_origin_denied` |
| 404 | `route_not_found` |
| 413 | `request_too_large`（請求本文上限 32 KiB） |
| 415 | `unsupported_media_type` |
| 422 | `validation_error` |
| 429 | `rate_limited` |
| 500 | `internal_error` |

業務錯誤（認證、資格、AI 等）使用各自的 `code`，AI 供應商相關的定義在 `src/contracts/aiErrors.ts`。新增記帳、訂閱與虛擬下單的請求本文帶 `idempotencyKey`（8–120 字元）；相同鍵與不同內容回 409 `idempotency_conflict`。

## 設定

設定來自環境變數，`.env.example` 是常用變數的範本。預設、範圍、必填與機密分類見 [部署](../docs/deployment.md)。`.env.railway.example` 與 `.env.coolify.example` 是兩個平台的範本。設定在啟動時一次驗證，錯誤時只列變數名稱。

### 系統 AI 體驗

`AI_GIFT_DAYS` 預設 30，接受 0–3650 的整數，0 表示不限期。期限按帳號建立時間加上指定天數計算，每天 24 小時。調整後重新啟動，既有帳號一起適用。每日次數由 `AI_DAILY_USER_LIMIT` 控制。從到期時刻起，四條使用系統 AI 的路由回 403 `ai_gift_ended`，不扣每日次數、不呼叫供應商、不切換來源，也不改動 AI 同意紀錄。仍可手動記帳及閱讀教材。此限制也適用於 15–17 歲帳號，demo、自備金鑰與 ChatGPT 不受影響。

### 連結 ChatGPT 方案

只開放給完成現行服務聲明的成年人。需要 OpenAI 核准託管服務使用 ChatGPT 方案的權限。沒有核准時保持關閉。設定範本見 [.env.example](.env.example) 和 [.env.railway.example](.env.railway.example)。

- `CHATGPT_OAUTH_CLIENT_ID` 留空即關閉。只接受 `oaiapp_` 開頭的網站 client ID，不支援開源動態註冊或其他應用程式的 client ID。機密型用戶端才設定 `CHATGPT_OAUTH_CLIENT_SECRET`，只在後端 runtime 提供，以 HTTP Basic 傳送。
- 需要 `AI_CREDENTIAL_ENCRYPTION_KEY`（32 隨機位元組的 Base64）及公開 HTTPS 網址（`PUBLIC_BASE_URL` 或 Railway 的 `RAILWAY_PUBLIC_DOMAIN`）。只向 OpenAI 登記此網址加上 `/oauth/chatgpt/callback`。App 接回的 HTTPS 連結另用 `/app/chatgpt`。反向代理與平台日誌也須排除這兩條路徑的查詢字串及轉址標頭。
- 至少設定一個平台。iOS 的 `APP_LINK_APPLE_APP_IDS` 是以逗號分隔的 `TEAMID.bundleId`，團隊代碼為 10 個大寫英數字。Android 同時設定 `APP_LINK_ANDROID_PACKAGE` 和 `APP_LINK_ANDROID_CERT_SHA256`，每個簽章指紋為 32 組以冒號分隔的十六進位位元組，多個指紋以逗號分隔。網站關聯檔依各平台設定提供。
- `PRIVACY_POLICY_VERSION` 預設為 `2026-12-28-gift-v4`，版本改變會使舊 AI 同意失效。請確認中英文隱私與支援頁內容後再開放。
- 只要求 `openid offline_access resource.invoke chatgpt.tokens.use.direct`。App 在系統瀏覽器開啟授權網址。後端以 PKCE S256 交換，透過 [jose](https://github.com/panva/jose)（MIT）驗證 ID token 後即丟棄。兩項方案權限都必須取得，並從可列出的模型中依 OpenAI 白名單順序選擇。連結不保存 ChatGPT 姓名、Email 或對話。
- Migration 014 的 `chatgpt_link_attempts` 每人只保留最新嘗試，授權 10 分鐘有效。後端只存 state、工作階段與一次性代碼的雜湊，加密保存驗證資料與待完成的憑證。App 必須在 5 分鐘內用原帳號的同一登入工作階段兌換。過期立即失效，維護工作定期清除並嘗試撤銷。
- 連結後，`user_ai_credentials` 的 `chatgpt` 列以 AES-256-GCM 加密存取憑證及到期時間，綁定帳號與供應商。輪替主金鑰時將原金鑰放在 `AI_CREDENTIAL_ENCRYPTION_KEY_PREVIOUS`，讀取時重新加密。剩餘時間不足 5 分鐘時，使用帳號列鎖依序更新並一併保存新憑證。中斷連結、重新連結或刪帳會嘗試撤銷舊憑證。遠端撤銷失敗仍可移除本機資料，使用者可在 ChatGPT 設定的登入連線中確認或中斷授權。
- 推論沿用 `AI_BYOK_DAILY_USER_LIMIT`、全站並行限制和操作逾時。Responses 請求使用 `store:false`、`stream:true` 與嚴格 JSON schema，累計文字超過 16 KiB 就停止且不重試。收到完成事件才驗證輸出，不傳 `max_output_tokens`。失敗不改用其他來源。
- 未成年或未完成聲明回 403 `ai_own_key_not_allowed`。功能關閉回 503 `ai_chatgpt_unavailable`，連結資料錯誤回 422 `ai_chatgpt_connect_failed`，一次性代碼失效或不符回 409 `ai_chatgpt_connect_expired`。方案不可用回 403 `ai_chatgpt_not_eligible`，用量達限回 429 `ai_chatgpt_limit` 且不重試。憑證失效回 409 `ai_chatgpt_reconnect` 並維持原選擇。暫時無法連線回 503 `ai_provider_unreachable`，保留憑證。OpenAI 拒絕本服務的設定或請求內容時（例如 client ID、授權範圍或不支援的功能），回 503 `ai_chatgpt_unavailable` 且不重試，同樣保留憑證。
- 功能關閉後，`DELETE /api/ai/chatgpt` 仍可移除已存的憑證，但無法向 OpenAI 撤銷。退版注意事項見[部署](../docs/deployment.md)。

#### 開通時要核對

[網站登入](https://developers.openai.com/siwc/website.md)與[行動版導回](https://developers.openai.com/siwc/native-mobile.md)說明網站用戶端。公開的[方案用量文件](https://developers.openai.com/siwc/token-sharing-open-source.md)以開源、本機服務為主。託管版本尚未實連驗收，須向 OpenAI 核對核發的 client ID 格式、用戶端認證方式、准許的 scope 與 resource、更新和撤銷端點、方案資格、模型清單與結構化串流支援，以及訓練與保存條款。另須用實際簽章及網域驗證 Universal Link 與 App Link，確認瀏覽器只把最後的連結交給 App。

## Docker

```bash
# 從專案根目錄執行
docker build -t futuremint-ai-api ./backend
```

映像以固定摘要的 `node:26.15.1-bookworm-slim` 建置，執行階段不含 npm，以非 root 的 `node` 使用者執行，並保留 `curl` 供舊環境的健康檢查使用。啟動順序：`preflight` 設定檢查，`DATA_PROVIDER=postgres` 時套用 migration，最後啟動服務。映像內的 `HEALTHCHECK` 對 `/api/health` 發請求。平台的部署設定見 [部署](../docs/deployment.md)。

## 測試

```bash
npm run typecheck
npm test
npm run build
npm run evaluate:captures
```

ChatGPT 測試使用假 fetch、自產 RSA 金鑰與合成資料，不需要真實服務或帳號。多數測試使用記憶體模式。需要真實 PostgreSQL 的整合測試放在 `test/adapters/`（`aiSettingsIntegration`、`aiRequestGateIntegration`、`restoreReconciliation`、`postgresIntegration`、`eligibilityStoreIntegration`），沒有設定 `FUTUREMINT_TEST_DATABASE_URL` 時會被略過。準備拋棄式資料庫與執行方式見 [測試](../docs/testing.md)。測試在資料庫內建立各自獨立的 schema，仍不可指向正式或共用資料庫。持續整合設定為在推送與 PR 到 `main` 時，以 PostgreSQL 17 執行以上全部指令。測試結果與已知限制也記在同一份文件。
