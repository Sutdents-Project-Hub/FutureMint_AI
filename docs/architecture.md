# 系統架構

FutureMint AI 由三個執行單位組成：手機 App、Fastify API、PostgreSQL。API 是唯一能碰資料庫、AI 供應商與外部資料的元件。App 與測試用 Web 只與 API 溝通；正式環境一律使用 HTTPS，本機開發可用 HTTP。

```mermaid
flowchart LR
    App["iPhone／Android App<br/>Flutter"] -->|"HTTPS JSON + Bearer"| API["Fastify API<br/>Node.js 26"]
    Web["測試用 Web<br/>Flutter Web + Nginx"] -->|"HTTPS JSON + Bearer"| API
    API --> DB[("PostgreSQL<br/>私有網路")]
    API -->|"HTTPS"| AI["AI 供應商<br/>OpenAI／Anthropic／Google／xAI"]
    API -->|"HTTPS"| TWSE["證交所 OpenAPI"]
    API -.->|"SMTP，可選"| Mail["郵件服務"]
    App -.->|"本機排程"| OS["系統通知"]
```

## 元件責任

| 元件 | 路徑 | 責任 |
|---|---|---|
| App | `app/` | Flutter 3.47 客戶端。正式平台是 iPhone 與 Android 手機，只支援直式，[裝置範圍](deployment.md#裝置範圍)見部署指南。介面、本機提醒、待確認操作的本機保存 |
| API | `backend/` | Fastify 5、TypeScript 7、Node.js 26。驗證、授權、契約檢查、AI 協調、確定性計算、資料存取、公開政策頁 |
| PostgreSQL | 由平台提供 | 17 版。帳號、工作階段、財務資料、同意紀錄、限流與額度計數、migration 紀錄 |
| 測試用 Web | `app/Dockerfile` | 同一份 Flutter 程式編成 Web，以 Nginx 在 port 3000 提供，`try_files` 回退到 `index.html`。只含公開設定，不是正式入口 |

`design/` 放設計資產，`docs/` 放文件，兩者沒有 runtime。根目錄 `compose.yaml` 只供本機三容器整合驗證。

### API 分層

| 目錄 | 內容 |
|---|---|
| `src/contracts/` | Zod 輸入輸出契約、資料模型、錯誤型別、服務政策版本 |
| `src/config/` | 環境變數解析與啟動前檢查、AI 供應商清單與資料說明、公開政策預設值 |
| `src/auth/` | 註冊、登入、工作階段、年齡與監護人、AI 同意、帳號刪除、郵件 |
| `src/application/` | 用例（`FutureMintService`）、AI 來源設定、AI 額度閘門、資料存取介面 |
| `src/domain/` | 預算、訂閱排程、收支分析、FutureSeed、投資練習的純計算 |
| `src/adapters/` | PostgreSQL 與記憶體資料庫、四家 AI 連線、證交所行情、離線示範 AI、固定教材與訂閱方案目錄 |
| `src/http/` | 路由、CORS、限流、安全標頭、錯誤格式、公開頁、啟動與關閉 |

啟動順序：`validateStartupConfig` 只檢查設定、不連任何外部服務；通過後 Docker 在 `DATA_PROVIDER=postgres` 時執行 migration；最後才建立服務並開始監聽。設定錯誤時只列出變數名稱後結束。

### App 分層

`lib/app/` 路由與外殼；`lib/state/` 狀態控制（`AppController`、`SessionController`）；`lib/data/` API 與訪客資料來源；`lib/auth/` API 呼叫與工作階段保存；`lib/features/` 各功能畫面；`lib/reminders/` 本機提醒；`lib/design/` 設計 token 與元件。視覺規範見 [設計說明](../design/README.md)。

## 主要流程

### 註冊與登入

1. App 送出 Email、密碼與年齡聲明（`ageBand`、政策版本、`accepted`）。正式環境缺少聲明或選 `under-15` 會被拒絕。
2. API 以 scrypt 雜湊密碼，建立帳號與資格紀錄，回傳隨機工作階段 token。資料庫只存 token 的 SHA-256。
3. 之後每個請求由 Bearer token 推出帳號，不接受 Client 指定使用者。
4. 15–17 歲帳號在孩子登入的裝置上，由家長或法定代理人勾選聲明（`POST /api/privacy/guardian-consent/in-app`）後，才能建立或修改資料。刪除事件、停止追蹤訂閱、停用邀請碼與離開家庭不受此限。
5. 有 SMTP 時註冊後寄驗證信，未驗證帳號只能用少數端點；沒有 SMTP 時不要求驗證。規則見 [安全與隱私](security-and-privacy.md)。

### 記帳草稿到保存

1. App 送出文字，API 檢查資格與 AI 同意，通過額度閘門後呼叫供應商。解析結果最多五筆草稿，不寫入資料庫。
2. 使用者修改並確認草稿。App 以草稿編號產生冪等鍵，送出 `POST /api/money-events`，內容必須帶 `confirmed: true`。
3. 資料庫以 `(user_id, idempotency_key)` 唯一約束與內容指紋保護重試。同鍵同內容回原紀錄，同鍵不同內容回 409 `idempotency_conflict`。
4. 儲存後 App 重新載入摘要。摘要失敗時紀錄已存，App 在本機先套用並提示稍後更新。

### 訂閱與實付

訂閱合約與付款是兩種資料。合約存在 `subscriptions`，付款是 `type=subscription` 的收支事件，以 `subscriptionId` 關聯。建立合約時可同時帶首次付款（`initialPayment`）或認領舊付款（`legacyPaymentId`），兩者互斥，並與合約在同一交易保存。下次扣款日由日曆規則計算：不存在的日期（例如 31 日）取該月最後一日，下一期仍用原扣款日。停用合約不刪除歷史付款。

### AI 來源選擇與同意

1. App 讀 `GET /api/ai/settings`，取得系統預設、贈送期限、各供應商可用性與目前來源。系統 AI 的期限是帳號建立時間加 `AI_GIFT_DAYS`，每次即時計算，不另存欄位。
2. 18 歲以上且已完成現行年齡聲明的帳號，可為某供應商送出金鑰與模型。API 先向供應商驗證，再用 AES-256-GCM 加密保存，然後可選擇改用該金鑰。
3. 同意綁定「目前使用中的供應商說明」。版本字串 `third-party-ai-v3-<指紋>` 由來源、供應商、模型、隱私版本、接收者、條款與確認狀態算出。換來源、換模型或條款改變時，舊同意失效，必須重新同意；年齡或監護人資格改變時也一樣。同一供應商與模型只換金鑰不影響。使用中的金鑰被移除、ChatGPT 被中斷連結、該供應商停用或帳號不再符合資格時，來源回到系統預設，同樣要重新同意；金鑰無法解密時仍維持自備來源並回報錯誤。
4. 產生 AI 內容的四條路由（解析、微課、學習規劃、教練）依序檢查：資格、來源是否可用（贈送期限、金鑰或 ChatGPT 授權）、供應商說明已確認、同意、額度與並行上限。離線 `demo` 只檢查資格；驗證自備金鑰不需要 AI 同意，因為不附任何理財內容。任何一關失敗都不呼叫供應商，也不改用別家或系統金鑰。
5. 撤回同意時，App 先嘗試把「撤回尚未確認」存在本機，再通知 API。收到確認後清除標記；失敗或結果不明時，這台裝置先停用 AI，並在重新載入 AI 設定或重開 App 時重送，直到 API 確認。重送不是持續輪詢。本機儲存失敗時仍會送出並提示。

### 連結 ChatGPT 方案

採 OpenAI「[Redirect through your website backend](https://developers.openai.com/siwc/native-mobile.md)」的做法，token 只在 API 與 OpenAI 之間傳遞。

1. App 呼叫 `POST /api/ai/chatgpt/authorize`。API 產生 `state`、`nonce` 與 PKCE，保存 10 分鐘，回傳 OpenAI 的授權網址。
2. App 以系統瀏覽器開啟網址。使用者同意後，OpenAI 導回 `GET /oauth/chatgpt/callback`。
3. API 單次使用 `state`，換取 token，驗證 ID token 與授權範圍，並挑選方案可用的模型。token 加密後先標為待完成。
4. API 轉到 `/app/chatgpt` 並附上一次性代碼，代碼 5 分鐘有效。這個網址是 iOS 的 Universal Link 與 Android 的 App Link，由 App 接回。App 沒接到時，頁面請使用者回 App 重試。
5. App 以原帳號的登入狀態送出 `POST /api/ai/chatgpt/complete`，連結才生效。別的帳號拿到代碼也無法使用，避免有人把自己的 ChatGPT 接到他人帳號。

access token 約 1 小時到期，使用前由 API 更新。同一帳號的更新依序進行，避免輪替中的 refresh token 被重複使用。

### 家庭

家長帳號建立邀請碼，孩子帳號輸入後加入。家長只能取得孩子的彙總（預算、收支與訂閱總額、每月固定支出、可用金額、目標進度、一句分析摘要與提醒數量），不能看逐筆交易、原文、Email 或投資訂單。所有成員都能看到彼此的帳號編號、角色與標籤。查詢期間自己換了家庭會回 409 `family_changed`；已離開家庭則回空值。家長刪除帳號時，另會在鎖定後重新核對整組成員。

### 學習與 FutureSeed

學習頁的教材正文來自 `educationCatalog.ts`，AI 只選教材編號與順序。FutureSeed 三條曲線使用版本化的合成年度報酬（`education-scenarios-2026-07-v1`），金額、複利與最大回落由 TypeScript 計算。AI 同意被拒或撤回時，仍可由 `GET /api/education/catalog` 讀固定教材。

### 投資練習

API 取證交所每日成交資料（五個內建教學標的，快取 15 分鐘）。使用者送出標的、方向、數量與冪等鍵；成交價由 API 決定，不接受 Client 價格。API 在帳號鎖內檢查現金與持有量，寫入虛擬訂單，持倉與報酬每次由訂單重建。不連券商，不模擬手續費、稅、配息或公司行動。

### 本機提醒

訂閱提醒只在手機本機排程，沒有 APNs 或 FCM。App 為啟用中的訂閱算出提醒，全部合計最多 60 筆，時間是續訂日前一天台北 09:00。Dart 與原生端用 `futuremint/subscription-reminders` 通道溝通。切換帳號時先 `bind` 新帳號，舊帳號的排程與權限回覆立即失效。Android 使用非精準排程，不要求 exact alarm 或電池最佳化豁免。

## 一致性設計

- **冪等鍵：** 事件、訂閱與虛擬訂單都用 `(user_id, idempotency_key)` 唯一約束。訂單比對標的、方向與數量；事件與訂閱比對內容指紋。更新事件不改原鍵。
- **帳號鎖：** `withUsersTransaction` 對涉及的帳號依排序取 `pg_advisory_xact_lock`，再執行操作。交易內的資料庫物件不能再擴大帳號集合。年齡、AI 設定與金鑰的交易改用 `SELECT … FROM accounts … FOR UPDATE` 鎖帳號列。
- **executionSequence：** 虛擬訂單在鎖內取 `MAX(execution_sequence)+1`，唯一索引保證不重複。持倉依序號重建，不依時間戳。
- **共用計數：** 限流、每日 AI 額度與並行租約都在 PostgreSQL，跨 API 實例共用。AI 額度以台北日期計算。
- **結果不明時的重試：** 逾時、斷線、回應格式錯誤或可重試的伺服器錯誤，視為「可能已保存」。App 以原內容與原冪等鍵重送（草稿、訂閱、虛擬訂單），確認結果前不能開新的同類操作。訂閱與虛擬訂單必須先成功存進裝置才會送出；記帳草稿存檔失敗時仍會送出並提示。
- **登入與密碼版本：** 建立工作階段時會再確認密碼雜湊沒變；重設密碼在同一交易撤銷所有工作階段。

## 信任邊界

- Client 不可信：使用者、價格、角色、分享對象都由 API 依工作階段與資料庫推導。
- AI 輸出不可信：先抽出 JSON，再過 Zod、列舉與範圍檢查，說明文字由程式提供。教育類回覆只接受教材編號，正文一律來自受控教材。
- Client 不持有資料庫連線，也不內建或保存 AI 金鑰；使用者輸入的自備金鑰只在送往 API 時短暫經手。Web 與 App 建置只含公開設定：API 網址、隱私與支援網址、營運者與客服信箱。
- 資料庫只經私有網路連線，不對外開放。
- 來源 IP 只在平台設定正確時可信，見 [安全與隱私](security-and-privacy.md)。

## 失敗與降級

| 情況 | 使用者看到 | 系統行為 |
|---|---|---|
| AI 逾時、429、格式無法驗證 | 可重試的錯誤訊息 | 單次操作最多兩次嘗試；不保存、不換供應商、不改用系統金鑰 |
| 系統 AI 沒有設定金鑰 | 提示系統 AI 未設定 | 回 503 `ai_not_configured`，手動功能照常 |
| 系統 AI 贈送到期 | 免費體驗已結束，手動功能照常 | 回 403 `ai_gift_ended`，不扣次數、不呼叫供應商 |
| ChatGPT 授權失效 | 請重新連結 | 回 409 `ai_chatgpt_reconnect`，不改用系統 AI |
| ChatGPT 方案用量用完 | 提示到 ChatGPT 查看用量 | 回 429 `ai_chatgpt_limit`，不重試 |
| 供應商說明未確認 | 說明尚未完成 | 回 503 `ai_policy_unavailable`，授權與請求都擋下 |
| 自備金鑰失效或額度不足 | 明確告知金鑰問題 | 不改用系統額度 |
| 每日額度用完或太忙 | 稍後再試 | 回 429 `ai_daily_limit_reached` 或 `ai_busy` |
| PostgreSQL 無法連線 | 服務暫時無法使用 | `/api/health` 回 503 `service_not_ready` |
| 重複送出 | 看到同一筆紀錄 | 唯一約束與內容指紋 |
| 工作階段過期或撤銷 | 回到登入頁 | 回 401 |
| 證交所逾時或格式改變 | 顯示「降級資料」與日期 | 回標示 `educational-snapshot` 的版本化快照；失敗結果快取 2 分鐘 |
| 未登入或離線 | 可進訪客模式 | 訪客資料只在記憶體，不同步 |
| 寄信未啟用 | 說明寄信停用 | 驗證、重設與舊式監護人寄信回 503 `mail_disabled` |

## 元件目錄規則

- 固定四個根目錄：`app/`、`backend/`、`design/`、`docs/`。`app/` 與 `backend/` 本身就是框架根目錄，manifest 直接放在裡面，不加專案名或框架名的包層。
- 路徑與一般文件名用小寫 kebab-case。
- 不為了還沒有的需求建立根目錄或部署資源。新增可獨立部署的元件時，先寫出自己的 Dockerfile、port、健康檢查、公開路由與環境變數，再決定放哪。
- 兩個元件要共用程式碼時，先確認至少有兩個真實使用者。

## 擴充時的注意事項

- 新增會寫資料的路由：要有冪等鍵或天然冪等；用 `withUsersTransaction`；在 `server.ts` 決定是否經過 `writableUser`（資格檢查）。
- 新增 AI 功能：金額與日期由確定性程式算；輸出走既有的 schema 與範圍檢查；納入 `aiOperation`，才有同意、額度與並行保護。
- 新增 AI 供應商或模型：改 `providerPolicies.ts`（模型、資料說明、查證日期與來源），補連線與政策測試。資料說明一變，同意指紋就變，使用者要重新同意。
- 新增或移除保存欄位、AI 傳送欄位或處理者：同步更新 `src/http/public-page-content.ts` 的兩種語言，並更新 `publicConfig.ts` 的 `PRIVACY_POLICY_VERSION` 預設值。
- 改資料表：新增下一號 migration，不改已套用的檔案，見 [資料與儲存](data-and-storage.md)。
- 增加 API 實例前：重算資料庫連線數（`DATABASE_POOL_MAX` × 實例數）。
