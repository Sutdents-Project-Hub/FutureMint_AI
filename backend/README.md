# FutureMint Fastify API

Fastify 5 與 TypeScript 7 後端，提供帳號、預算、教育教材、確定性財務計算、證交所行情，以及 PostgreSQL 與記憶體儲存。正式設定只允許 PostgreSQL。API 可在沒有外部 AI 金鑰的情況下啟動。

## Runtime

- Node.js 26.x。開發環境 `.nvmrc`、CI 與 Docker 映像使用 26.15.1。映像固定 bookworm-slim digest，執行層以 UID 1000 啟動且移除 npm 與其私有相依套件。
- PostgreSQL 17 透過 `pg` 連線。版本化 SQL 位於 `migrations/`。
- `StructuredAiProvider` 對四家服務共用提示詞、範圍檢查、重試、總時限及 Zod 驗證。教育功能只接受題材 ID，正文由受控繁中教材提供。預設總時限 12 秒，每次最多 8 秒，含修復及限流重試共最多兩次。
- 解析、產生微課、學習計畫與教練先確認資格及目前來源的 `third-party-ai-v3-<fingerprint>` 同意。舊版本要重新同意。變更來源、供應商、模型或公開條款會使既有同意失效，換金鑰不改指紋。
- API base path 是 `/api`，預設監聽 `0.0.0.0:3000`。
- 全域限制每個來源每分鐘 120 requests；register／login 每分鐘 10 requests；會呼叫 AI 的 parse、lesson generate、learning plan 與 coach routes 每分鐘 20 requests。PostgreSQL runtime 的限制器使用資料庫原子計數，跨 API instances 共用；demo memory runtime 僅在該程序內共用。

## 本機執行

不需資料庫或 AI key 的模式：

```bash
npm ci
AI_PROVIDER=demo \
DATA_PROVIDER=memory \
ALLOWED_ORIGINS=http://localhost:4173 \
npm run dev
```

PostgreSQL 模式：

```bash
cp .env.example .env
# 僅在本機、已忽略的 .env 填入 DATABASE_URL 與需要的 AI 設定
npm run migrate
npm run dev
```

健康檢查：

```bash
curl http://localhost:3000/api/health
```

`/api/health` 在 PostgreSQL 無法連線時回 `503`；不會為健康檢查呼叫外部 AI。版本取自 package.json，不回傳模型、金鑰、連線字串或依賴錯誤。

## 環境變數

| 變數 | 用途 |
|---|---|
| `NODE_ENV` | `development`、`test` 或 `production`；production 只接受 `openai` 配合 `postgres` |
| `HOST` | 預設 `0.0.0.0` |
| `PORT` | 預設 `3000` |
| `AI_PROVIDER` | 預設 `openai`，非正式環境可明確指定 `demo`。舊值 `liangjie` 啟動失敗 |
| `DATA_PROVIDER` | 必填：`memory` 或 `postgres` |
| `DATABASE_URL` | PostgreSQL connection URL；`postgres` 模式必填 |
| `DATABASE_SSL`、`DATABASE_SSL_CA` | 啟用 TLS 時必須通過憑證驗證，可指定 PEM 根憑證。請移除 URL 內 SSL 參數，避免覆寫驗證設定 |
| `DATABASE_POOL_MAX` | 每個 API 程序連線池上限，預設 10，範圍 1–100 |
| `OPENAI_MODEL`、`OPENAI_API_KEY` | 預設 `gpt-6-luna`。未設金鑰會在啟動記一次警告，系統 AI 回 `503 ai_not_configured`，手動功能可用 |
| `AI_CREDENTIAL_ENCRYPTION_KEY` | Base64 編碼的 32 個隨機位元組，僅限 runtime secret。缺少時停用個人金鑰，格式無效時拒絕啟動 |
| `AI_CREDENTIAL_ENCRYPTION_KEY_PREVIOUS` | 選填，格式同上，輪替期間只用於解密 |
| `AI_BYOK_PROVIDERS` | 未設時為 `openai,anthropic,xai`。`gemini` 需明確加入。空字串或 `none` 全關 |
| `AI_BYOK_DAILY_USER_LIMIT` | 預設每人每個台北日 200 次。系統 AI 預設每人 30、全域 300 次，兩類共用最多 5 次並行限制 |
| `CLIENT_IP_HEADER`、`TRUSTED_PROXY_CIDRS` | 兩者互斥。預設不信任用戶傳入的代理標頭。設定方式見下方 |
| `PUBLIC_BASE_URL`、`RAILWAY_PUBLIC_DOMAIN` | 優先使用明確指定的 HTTPS origin，未填時可從 Railway 提供的裸網域推導 |
| `ALLOWED_ORIGINS` | 允許的完整 Web origins，以逗號分隔；未填時使用 PUBLIC_BASE_URL；production 只接受不帶 path／尾端 `/` 的 HTTPS origin，不接受萬用 `*` |
| `ALLOW_DEMO_SEED` | 只有受控合成資料 seed 時短暫設為 `true` |

`.env.example` 只放安全 placeholder。真實 `.env`、API key、database URL、密碼與 token 不得提交或寫入 log。

## AI 來源與個人金鑰

已完成現行服務聲明的 `18-plus` 使用者才可新增、測試或使用個人 API 金鑰。費用由本人負擔。只有登入帳號可存取設定，伺服器重新檢查資格。先驗證模型存取權，再加密保存。儲存不自動切換來源。使用中金鑰的供應商拒絕請求時，直接回報錯誤，不會改用系統額度。刪除使用中的金鑰後回到系統設定。

- OpenAI 與 Grok 使用 Responses API，固定 `api.openai.com` 和 `api.grok.com`，明確設定 `store:false`。Claude 採 Anthropic SDK 的 Messages 結構化輸出與低推理強度，至少配置 4096 個輸出 token。
- Gemini 只需查詢模型與執行 Interactions 兩個操作，使用原生 HTTPS，固定 API revision `2026-05-20` 與 `store:false`。依 [Google 年齡條款](https://aistudio.google.com/docs/terms)，面向或可能由未滿 18 歲者使用的應用也受限制。因此預設不啟用 Gemini，營運者確認適用性後才明確加入 `AI_BYOK_PROVIDERS`。
- 供應商列表、模型與說明集中在 `src/config/providerPolicies.ts`。內建說明已設 reviewed。系統 OpenAI 的 `OPENAI_DATA_RECIPIENTS` 或 `OPENAI_DATA_TERMS_DISCLOSURE` 自訂後需另設 `OPENAI_DATA_TERMS_REVIEWED=true`，否則不開放該政策的授權與呼叫。
- Migration 013 新增 `user_ai_credentials`、`user_ai_preferences`，隨帳號連帶刪除。金鑰採 AES-256-GCM，每筆隨機 12 位元組 IV，驗證資料綁定帳號、供應商及主金鑰版本。設定只顯示末四碼，匯出不含憑證。舊的 `liangjie-ai` 交易與課程仍可讀取。
- 輪替時將原主金鑰設為 PREVIOUS 並配置新主金鑰。使用者讀取後以新金鑰重寫，確認舊版本皆轉換後再移除 PREVIOUS。過早移除將要求未完成轉換的使用者重新輸入。不要把主金鑰保存在資料庫或映像中。
- 金鑰 PUT 和測試 POST 合計每帳號每分鐘 10 次。供應商驗證僅查詢模型，無法保證生成時仍有餘額或權限。

## HTTP API

| Method | Route | Authentication |
|---|---|---|
| GET | `/api/health` | 無 |
| GET | `/api/market/quotes` | 無 |
| POST | `/api/auth/register` | 無 |
| POST | `/api/auth/login` | 無 |
| GET | `/api/auth/me` | Bearer |
| POST | `/api/auth/logout` | Bearer |
| DELETE | `/api/auth/account` | Bearer；再驗證目前密碼 |
| GET | `/api/ai/settings` | Bearer；`stored` 表示存有金鑰，資格不符時仍可 DELETE |
| PUT | `/api/ai/settings/source` | Bearer，選擇 system 或 own 與 provider |
| PUT／DELETE | `/api/ai/credentials/:provider` | Bearer，PUT 帶 model，首次另需 apiKey |
| POST | `/api/ai/credentials/:provider/test` | Bearer，重新驗證已存金鑰 |
| GET／PUT | `/api/privacy/ai-consent` | Bearer |
| GET／PUT | `/api/profile` | Bearer |
| GET | `/api/family` | Bearer |
| POST | `/api/family/invite` | Bearer；家長 |
| POST | `/api/family/join` | Bearer；孩子 |
| POST | `/api/family/leave` | Bearer |
| POST | `/api/captures/parse` | Bearer |
| GET／POST | `/api/money-events` | Bearer |
| PUT／DELETE | `/api/money-events/:eventId` | Bearer；只可操作自己的紀錄 |
| GET | `/api/dashboard` | Bearer |
| GET | `/api/insights` | Bearer |
| GET／POST | `/api/subscriptions` | Bearer；POST 需服務資格 |
| PUT／DELETE | `/api/subscriptions/:subscriptionId` | Bearer；自己的合約與服務資格 |
| GET | `/api/service-policy` | 無 |
| GET | `/api/privacy/eligibility` | Bearer |
| PUT | `/api/privacy/age-declaration` | Bearer |
| GET | `/api/privacy/export` | Bearer；僅本人 JSON |
| GET | `/api/education/catalog` | 公開受控教材，無帳戶資料／AI 呼叫／server completion |
| POST | `/api/privacy/guardian-consent/request` | Bearer；舊 Email 流程保留，受 policy／revision 限制 |
| POST | `/api/privacy/guardian-consent/in-app` | 本人 Bearer；15–17 歲當前政策；三項聲明均須為 true |
| POST | `/api/privacy/guardian-consent/confirm`、`/withdraw` | 舊 Email 流程的單次 token |
| POST | `/api/privacy/guardian-consent/withdrawal-request` | 舊 Email 流程；帳號及監護人 Email；generic accepted |
| DELETE | `/api/privacy/guardian-consent` | Bearer |
| POST | `/api/subscriptions/compare` | Bearer |
| POST | `/api/lessons/generate` | Bearer |
| GET | `/api/lessons/current` | Bearer |
| PATCH | `/api/lessons/:lessonId` | Bearer |
| GET | `/api/learning-plan` | Bearer |
| POST | `/api/future-seed/preview` | Bearer |
| POST | `/api/future-seed/simulate` | Bearer |
| GET | `/api/investment-lab` | Bearer |
| POST | `/api/investment-lab/orders` | Bearer |
| POST | `/api/investment-lab/dice` | Bearer |
| POST | `/api/coach/chat` | Bearer |

成功回應包含 `requestId` 與 `data`；錯誤回應包含安全的 `code`、`message`、`retryable` 與 `requestId`，不回傳 stack、SQL、prompt 或 provider response。`insights`、投資曲線、虛擬持倉、成本、配置與訂單限制由 deterministic domain 計算；AI 只提供分類理由、學習規劃與白話解釋。

`/api/coach/chat` 可帶 `style=brief|example|steps`，讓學習頁與 FutureSeed 自訂回答方式。`/api/privacy/ai-consent` 保存當前同意狀態與最近授權／撤回時間；目前不是 append-only 事件帳本。帳號刪除成功後，PostgreSQL FK cascade 會移除 session、profile、events、lessons、虛擬投資、AI consent 與家庭關聯；email 可再註冊。

家庭關聯使用 24 字元 base64url 邀請碼（144-bit 隨機、24 小時到期）；家長回傳的 `childSummaries` 只含預算、收支摘要、可用金額、目標進度與提醒數量，不回傳孩子的 `money_events`。

`/api/market/quotes` 使用不需金鑰的證交所 OpenAPI 每日成交資料，server 端快取 15 分鐘，且同一個 cache miss 只會共用一個上游請求。來源逾時或格式異常時會回明確標示的教育快照，不會把 fallback 冒充即時行情。投資練習場只接受內建教學標的與虛擬買賣，不連券商或交易所下單；PostgreSQL 以帳號 transaction lock 序列化下單，並在鎖內生成 `executionSequence`，跨 API replicas 依此序列重建持倉。

## PostgreSQL migrations 與種子

```bash
npm run migrate
```

Migration runner 建立 `schema_migrations`、使用 PostgreSQL advisory lock，並只執行尚未套用的 SQL。API Docker image 先做無 I/O 的 pure preflight，通過後在 `DATA_PROVIDER=postgres` 時執行 migration，再啟動服務；失敗時 container 不會假裝 ready。

可選的競賽合成種子有明確安全開關：

```bash
ALLOW_DEMO_SEED=true npm run seed:postgres-demo
```

它建立無法登入的 synthetic account、profile 與四筆固定事件，可重複執行且不建立真實使用者。未設 `ALLOW_DEMO_SEED=true` 時會在寫入前拒絕。

## Docker／Coolify

```bash
docker build -t futuremint-api .
```

Coolify Application 設定：

- Base directory：`/backend`
- Build pack：Dockerfile
- Port：`3000`
- Health check：`/api/health`
- Runtime variables：依上表設定；`DATABASE_URL` 使用 PostgreSQL Resource 的 internal URL
- 不公開 PostgreSQL port，不把秘密設成 build arguments

production 啟動會驗證 `AI_PROVIDER=openai`、`DATA_PROVIDER=postgres` 與至少一個合法 HTTPS origin（ALLOWED_ORIGINS 未填時使用 PUBLIC_BASE_URL）；任何一項不符會在 listen 前退出，不能以 health 200 掩蓋錯誤設定。Coolify 只信任 `TRUSTED_PROXY_CIDRS` 指定的 proxy IP／CIDR，VPS firewall 不得讓使用者直接繞過 proxy 連 API container。

完整部署順序與 private GitHub 自動部署見 [部署說明](../docs/deployment.md)。

### Railway

使用 [.env.railway.example](.env.railway.example) 對照 runtime 設定。平台注入 `PORT`，健康檢查走 `/api/health`，允許 `healthcheck.railway.app`。同專案同環境的 PostgreSQL 只用 `${{Postgres.DATABASE_URL}}`，確認為 `*.railway.internal` 後才可按範例使用 `DATABASE_SSL=false`。[私有網路](https://docs.railway.com/networking/private-networking) 以 WireGuard 加密。不要代入公開資料庫網址。

[公開網路規格](https://docs.railway.com/networking/public-networking/specs-and-limits) 說明 X-Real-IP，未列可信代理網段。僅在所有流量必經平台且代理覆寫標頭時設 `CLIENT_IP_HEADER=x-real-ip`。缺少、多值或無效時退回 socket 位址，完全忽略 X-Forwarded-For。部署後請用兩個已知網路分別送合成請求，比對平台 request ID、連線來源位址與代理回報的 IP，並測試自帶偽造標頭仍被覆寫。不要把金鑰、原始標頭或完整 IP 長期寫入日誌。若能繞過平台直連，先關閉此選項。

## 品質

```bash
npm test
npm run typecheck
npm run build
npm run evaluate:captures
npm audit
```

`evaluate:captures` 使用 deterministic provider 驗證 30 筆合成繁中案例；僅反映離線案例。真實模型、帳號額度與 production latency 必須在取得正式 secret 後另行驗證。

## 正式環境與帳號恢復

Production 需真實公開政策設定；最小變數見 `.env.coolify.example`，完整選項見 `.env.example`。SMTP 為部署可選項；未填／disabled 時開放註冊與登入、不要求 Email 驗證，Email 只作未驗證登入識別，不寫入 emailVerifiedAt。新的驗證／寄信重設／舊式監護人寄信回 mail_disabled；現行 15–17 歲流程由家長或法定代理人在 App 內勾選聲明並確認，不需 SMTP，也不驗證身分。未完成同意者不能寫入受限資料，可使用訪客；SMTP 重新啟用後仍需驗證信箱，密碼重設只寄給已驗證信箱。

新增 API：`POST /api/auth/email-verification/request`（Bearer）、`POST /api/auth/email-verification/confirm`（token）、`POST /api/auth/password-reset/request`（email）、`POST /api/auth/password-reset/confirm`（token/password）。註冊與重設密碼採 8–128 字元、英文字母及數字規則；Client 與重設頁面要求再次輸入並比對密碼，API 只接收單一密碼。家庭邀請可用 `POST /api/family/invite/rotate` 更新、`DELETE /api/family/invite` 停用。

公開路徑 `/privacy`、`/support`、`/account/verify`、`/account/reset-password`、`/public.css`、`/account-actions.js` 均由此 API Resource 服務。公開政策未確認時前兩頁回 503。SMTP 模式下，未驗證帳號的 `/api/auth/me`、重寄驗證、登出及刪除仍可使用；業務資料 API 回 `email_verification_required`。disabled 模式不要求信箱驗證，仍檢查年齡／監護人等獨立資格。

## 訂閱、分頁與啟動契約

POST `/api/subscriptions` 必填 `idempotencyKey`，名稱、`amountMinor`（TWD 整數）、月／年週期及 `anchorDate`；可選 `initialPayment` 或 `legacyPaymentId`，兩者互斥並與合約同交易保存。相同 key／完整 payload 回原結果，不同 payload 回 409；事件與虛擬訂單同樣保護重試。合約有 stable ID、owner、原扣款日／月、future next billing date 與 active，停止不刪實付。

GET `/api/subscriptions` 回 `items`、`monthlyCommitmentMinor`、`legacyCandidates`；付款 MoneyEvent 可帶 `subscriptionId`，月承諾成本與實付分析分開。GET `/api/money-events` 帶 limit 或 cursor 時預設 50／最多 100 筆。舊 array 格式最多 100 筆，有下一頁時以 X-Next-Cursor 標頭提供游標；dashboard／insights 不依單頁統計。

設定以 `src/config/aiConfig.ts`、`startupConfig.ts` 及 `src/http/runtime.ts` 為準，完整名稱見 `.env.example`。`npm run preflight` 驗證設定不開 socket、寄信、讀資料庫或 migration；Docker 在 migration 前執行，失敗只輸出安全變數名稱／階段，不含 values。migration 012 新增 guardian consent method 欄位；舊 migration checksum 不變。年齡、監護人／AI 政策與額度見 [安全](../docs/security-and-privacy.md)及[整合](../docs/integrations.md)。

隔離備份還原可使用 `node dist/scripts/reconcileRestoredAccounts.js export|preview|apply /protected/latest.deletion-journal.json`。刪除 journal 只保存帳號 ID 雜湊與時間；套用 011 後才開始記錄。來源與還原必須不同資料庫名稱，apply 需維運確認無流量；完整 secret／保留／切換流程見 [部署文件](../docs/deployment.md#8-隔離還原與刪除帳號對帳)。

## 簡化設定與功能狀態

公開政策版本、最低年齡15、未成年人說明、通用AI說明及備份0天有內建預設；覆寫仍會驗證。ALLOWED_ORIGINS 可省略，採 API 自身 PUBLIC_BASE_URL。真實營運者／客服／資料地區與 PRIVACY_POLICY_REVIEWED=true 仍為 production 啟動條件。

`GET /api/service-policy` 提供 mailEnabled／registrationEnabled／emailVerificationRequired 與 `guardianConsentMethod=in-app`。`POST /api/privacy/guardian-consent/in-app` 要求本人登入、現行政策版本、15–17 歲資格，且 `adult`、`legalGuardian`、`accepted` 全為 true；同一 transaction 核准資格、清除舊 token、增加 revision 並清空 `aiConsentRevision`。重複核准冪等，不會重複旋轉 revision。公開支援頁及 Flutter 依實際能力說明免寄信註冊及停止寄信；未設定 SMTP 的訪客資料不永久保存。最小刪除 journal 仍保留；備份天數不控制或自動清除 Coolify 的排程／既有副本。

公開隱私與支援頁由 API 提供 `/privacy`、`/support`，不依賴測試 Web Resource；繁中與英文可由頁面切換，或以 `?lang=zh-Hant`／`?lang=en` 指定，否則依瀏覽器語言。預設使用 App 的淺紫／靛色 tokens，另提供深色主題；公開內容尚未審核時維持 503。`/support#delete-account` 可直接連到刪除帳號說明。隱私版本預設為 `2026-12-28-byok-v3`；既有 runtime 的 `PRIVACY_POLICY_VERSION`／`MINOR_CONSENT_DISCLOSURE` 覆寫須同步；詳見部署文件。

公開頁左上角使用 `public/app-icon.png`，與 iPhone 的 `Icon-App-40x40@3x.png`（120px）完全相同。`npm run build` 同時複製 `public/` 到 `dist/public/`，Docker build stage 含此目錄；`/app-icon.png` 由 API 同源提供，CSP 僅允許同源圖片。未來更新 App icon 時同步此檔案，沒有額外環境變數。

## 親子完整流程回歸（2026-10-02）

`test/http/launchFlows.test.ts` 新增驗證信箱 → 監護人確認 → 個人設定 → 加入家庭 → 摘要權限 → 撤回／退出 → 密碼復原／帳號刪除的整合案例，以及 disabled mail 下成年可用、未成年不可繞過的案例。使用 memory repository 與 fake mailer，不代表真實 SMTP／PostgreSQL 驗收。上述 10/2 驗收當時未變更 API 路由、資料模型及 migration；10/3 的 App 內流程另新增端點與 migration 012。

Client 現在允許唯讀帳號呼叫既有的停用邀請／離開家庭 API，保持後端現行的資格與家庭所有權檢查。iPhone archive 的公開設定檢查見 [部署說明](../docs/deployment.md)；最小 API 啟動成功不代表完整 15+ 上架條件通過。
