# 系統架構

## 目前架構

正式環境只需要 API 與 PostgreSQL 兩個服務。新環境選定 Railway（尚未部署），舊版仍在 Coolify 執行；Flutter Web 只供選用測試。App 與 API 分開發布，資料庫只在平台私有網路內。

`app/` 與 `backend/` 分別是 Flutter 與 Fastify 的固定 component root；manifest 直接位於 component 根目錄。`design/` 保存設計資產但不是 executable component。此架構不增加 project-name、framework-name 或其他分類包層。

```mermaid
flowchart LR
    U["Flutter Web／Android／iOS"] -->|"HTTPS JSON + Bearer token"| A["Fastify API :3000"]
    A --> D["Application + deterministic domain"]
    D --> Q["AI 引擎：共用驗證 + 各家連線"]
    D --> T["TWSE market adapter"]
    D --> M["PostgreSQL repository"]
    Q -->|"系統預設"| L["OpenAI API"]
    Q -->|"成年使用者自備金鑰"| B["OpenAI／Claude／Gemini／Grok"]
    T -->|"official daily snapshot HTTPS"| X["openapi.twse.com.tw"]
    M -->|"private DATABASE_URL"| P["PostgreSQL 17"]
    U -->|"未登入訪客"| G["Client memory repository"]
```

### 部署單位

| 單位 | 責任 | 網路 |
|---|---|---|
| Flutter Web Application（選用測試） | 編譯 release bundle，Nginx 提供 SPA 與 deep-link fallback | 公開 HTTPS |
| Fastify API Application | Authentication、契約驗證、AI 協調、確定性計算、資料 ownership | 公開 HTTPS；可連 private database |
| PostgreSQL 17 Database | Accounts、sessions、AI consents、加密的自備金鑰、profiles、events、lessons、migration history | 不公開；只允許平台私有網路 |

AI 供應商是 API 呼叫的外部服務，不是部署單位。前端只知道 API 網址。

## Component boundaries

### Flutter Client

- `lib/core/`：models、API client、session 與 repository 介面。
- `lib/features/`：Authentication、Home、Capture、Records Analysis、Notifications、Subscriptions、Learning、FutureSeed、Settings Support。
- `lib/design/`：Design System tokens 與 components。
- 瀏覽器 bundle 只含 API URL、公開政策／支援網址及營運者等非秘密 build 設定，不含 AI／database secret。
- 登入模式呼叫 API；訪客模式只用當次記憶體，沒有背景同步或偽造 API 成功。

### 原生本機提醒

Flutter 透過 `futuremint/subscription-reminders` 呼叫 iOS UserNotifications 與 Android NotificationManager／AlarmManager；`bind` 立即失效舊帳號與未完成的權限回覆，其他操作等待綁定清理。`status` 只讀權限，`openSettings` 使用系統 App／通知設定入口；回到前景可離線更新權限並用已載入的訂閱重排。Android receivers 不對外開放，開機／套件更新恢復使用本機 owner、綁定 token 與 id／時間檢查，舊帳號通知不得送達或導頁。Android 使用非精準排程，不要求 exact-alarm 或電池豁免；無 APNs／FCM 或新遠端服務。

### Fastify API

- `contracts/`：Zod input／output schema、錯誤與資料模型。
- `auth/`：email/password prototype、session 發行／驗證／撤銷、AI 同意與帳號刪除。
- `application/`：use cases 與 repository/provider ports。
- `domain/`：預算、訂閱、六個月收支分析、提醒、FutureSeed 三情境，以及虛擬持倉／配置／事件牌組的確定性計算。
- `adapters/`：共用 AI 引擎與四家連線、加密金鑰儲存、TWSE 每日成交資料、deterministic demo、PostgreSQL、in-memory。
- `http/`：routes、CORS、rate limit、安全 headers、錯誤 envelope。
- `migrations/`：版本化 PostgreSQL schema。

`AI_PROVIDER` 預設 `openai`，`demo` 只供本機；`DATA_PROVIDER=memory|postgres` 明確設定。正式環境使用 OpenAI 配合 PostgreSQL。缺少資料庫連線或公開營運資料時停止啟動；缺少 `OPENAI_API_KEY` 時照常啟動，只停用系統 AI。設定先檢查，再 migration、建立服務與監聽。

### 使用中的 AI

1. 每次 AI 請求都依帳號重新決定供應商：預設為系統 OpenAI；使用者選擇自備金鑰時，才解密該家金鑰並建立連線。
2. 自備金鑰限已聲明 18 歲以上且符合資格的帳號。資格改變、金鑰刪除或供應商停用後回到系統預設。
3. 同意版本依供應商、模型、資料說明與隱私版本計算。實際使用中的 AI 改變時，舊同意失效；刪除未使用的金鑰不影響同意。
4. 供應商主機固定寫在程式，不接受使用者自訂網址。
5. App 透過 `/api/ai/settings` 與 `/api/ai/credentials/:provider` 管理設定；金鑰只送出一次，回應只含末四碼。`own.providers[].stored` 表示該家是否存有金鑰；帳號不符自備資格時 `credential` 為 `null`，但 `stored` 仍為真，本人可用 DELETE 移除。
6. 變更設定或啟用 AI 後結果不明（逾時、斷線、回應無法解析）時，Client 重讀伺服器狀態，讀不到就關閉 AI。撤回同意後結果不明或被拒時，這台裝置立即停用 AI，並在背景重送撤回；意圖保存在裝置，重開 App 或重新登入後仍會重送。只有明確回覆 `granted: false` 的撤回請求才算完成，單純讀取狀態不算；429 或供應商暫時無法連線不會關閉 AI。
7. 回到前景時若只是暫時讀不到，保留已確認的同意與草稿；登入時讀不到則先關閉 AI。伺服器回覆需要同意時立即關閉，較早送出的查詢不能再打開。API 每次 AI 請求仍會自行檢查同意。

## 主要資料流程

### Register／login

1. Client 以 email/password 註冊，再送出 `ageDeclaration`（`ageBand`、當前政策版本、`accepted:true`）；production 未滿 15 歲拒正式註冊。臺灣 15–17 歲依 `tw-service-age-15-in-app-v2` 要家長或法定代理人於登入中的孩子帳號 App 內勾選聲明並確認，18 歲以上自行聲明。
2. API 以 Zod 驗證，password 用 scrypt 與隨機 salt hash。
3. PostgreSQL 保存 account；session 只保存 token hash，明文 token 只回傳一次給 Client。
4. 後續 API 從 Bearer session 推導 account，不接受前端指定 user ID。
5. Logout 將 session 設為 revoked；session 七天到期。
6. 刪除帳號時需再輸入目前密碼；成功後由 account FK cascade 刪除相關主資料與 session，Client 同時清除本機 token。

### Quick Capture

1. Client 送出原始文字、locale 與 reference time。
2. API 驗證 session、長度、格式與 allowed fields；所有外部 AI runtime 還必須先確認服務資格與當前供應商 policy version 已明確授權，再取得共享每日額度及 concurrency lease。
3. Provider 最多回傳五筆草稿與可修改的需要／想要建議：各家回覆都用結構化輸出，再經相同的 Zod 與語意規則驗證；Demo provider 使用可重現規則。
4. 回覆來源標示 `openai-ai`、`anthropic-ai`、`gemini-ai`、`xai-ai` 或 `deterministic-demo`；歷史資料的 `liangjie-ai` 仍可讀取，顯示為「AI 整理」。
5. 解析不寫資料庫；使用者修正並確認後才 POST MoneyEvent。已保存紀錄可由該帳號以 `PUT` 完整修改或以 `DELETE` 刪除，Client 隨後重載摘要。
6. PostgreSQL 以 `(user_id, idempotency_key)` unique constraint 避免重複寫入。

### Dashboard／Insights／Lessons／FutureSeed

- Dashboard、收支分析、通知與訂閱試算只使用登入帳號自己的資料。`POST /api/subscriptions/compare` 只為舊版 App 保留，新版 Client 不再呼叫。
- 微課與學習規劃可由 provider 產生，但 options、modules、來源與限制仍需 schema／語意檢查。
- 學習頁與 FutureSeed 會將自由提問、主題與回答方式（brief／example／steps）送到同一個受限 coach contract；使用者可見 AI 文字必須通過繁體中文／常見簡體字驗證。
- 三條 FutureSeed 曲線使用版本化合成年度報酬序列；金額、日期、預算、分帳、訂閱差額、複利與最大回落都由 TypeScript deterministic domain 計算，不信任模型算術。
- AI 陪讀員只解釋曲線現象，不選標的、不下單，也不改寫試算數值。

### 家庭關聯

- `family_groups` 與 `family_members` 由 API 管理；家長以邀請碼建立關聯，孩子以邀請碼加入。
- API 由 session 與 profile role 執行授權。家長只能讀取孩子的彙總摘要，不會讀取孩子的 events、原始輸入或訂單；孩子只能看到角色標籤。

### 投資練習場

1. Client 從 API 取得五個內建教學標的的 TWSE 每日成交快照；API 驗證上游 schema 並快取 15 分鐘。
2. 登入使用者送出標的、買賣方向、數量與 idempotency key。API 從 session 推導帳號，不接受前端指定 user ID 或價格。
3. Domain 依伺服器行情檢查現金／持有量，再保存虛擬訂單；持倉、平均成本、配置與報酬每次由訂單重建。
   Client 畫面金額是預估，行情快取可能在送單前更新；回應後在操作區顯示實際訂單的單價／資料日，與原行情不同時明示更新。失敗或只有既有訂單的回應不宣稱新成交。
4. 市場事件骰子由版本化牌組與帳號／日期／次數產生可重現結果，只用於學習提問。
5. 不建立券商連線，不模擬真實撮合、手續費、稅、配息或公司行動；畫面始終標示延遲與教育用途。

## HTTP 與信任邊界

- API base path：`/api`；body 上限 32 KiB。
- CORS 只允許完整origin，不允許 `*`；ALLOWED_ORIGINS未填時使用PUBLIC_BASE_URL的API自身origin。production缺少可用origin、帶path／尾端 `/` 或非HTTPS時，在listen前失敗。
- 全域 rate limit 為單 instance 每分鐘 120 requests；auth routes 每分鐘 10 requests；AI routes 每分鐘 20 requests。
- API 只信任 `TRUSTED_PROXY_CIDRS` 中實際連入的 proxy IP／CIDR（空值不信任 forwarded headers），Coolify 由設定正確的 reverse proxy 提供 client IP，VPS firewall 不得讓外部繞過；Railway 沒有公開代理網段，改用 `CLIENT_IP_HEADER=x-real-ip`，兩者只能擇一。
- 所有動態回應設 `Cache-Control: no-store`，並送出 nosniff、frame deny、referrer 與 CSP headers。
- AI output、database errors 與使用者輸入都不直接回傳 stack、SQL、prompt、key 或 SDK response。

## 失敗與降級

| 失敗 | 使用者行為 | 系統行為 |
|---|---|---|
| AI 逾時／429／格式錯誤 | 顯示可重試安全錯誤 | 不保存、不自動換供應商或改用系統金鑰、不洩漏供應商回應 |
| PostgreSQL unavailable | 顯示服務暫時無法使用 | health 回 503，不宣稱保存成功 |
| 重複 submit | 回同一事件 | PostgreSQL unique idempotency key 保護 |
| 保存紀錄後沒有回覆 | 鎖住草稿，顯示「再次確認」 | 以同一內容與同一把 key 重送 |
| 下單回覆沒有該筆訂單 | 維持待確認，可重試原訂單 | 比對 key、標的、方向與數量後才算完成 |
| 保存成功但重新整理失敗 | 紀錄先顯示新內容，並提示摘要未更新 | Client 只更新已載入的清單，不自行計算摘要 |
| Session 過期／撤銷 | 回登入頁 | API 回 401 |
| 未同意／已撤回第三方 AI | 保留非 AI 功能，可重新開啟資料說明 | Client 不發出 AI request；API 再於 provider 前回 403 |
| Web deep link refresh | 畫面正常載入 | Nginx fallback 到 `index.html` |
| 正式網路中斷 | 可明確切訪客模式 | 訪客資料只在記憶體，不同步到帳號 |
| TWSE unavailable／schema mismatch | 顯示降級資料與日期 | 回明確標示的教育快照，不冒充即時行情 |

## 部署狀態

Railway 專案已建立但尚未部署；Coolify 仍執行舊版。步驟與限制見 [部署說明](deployment.md)，實測見 [測試證據](testing-and-evidence.md)。

## 正式產品安全與帳號恢復

AuthService 管理 Email 驗證、密碼重設與監護人資格；SMTP adapter 只在 API 持有憑證。本人登入後可經 `POST /api/privacy/guardian-consent/in-app` 完成 15–17 歲的 App 內監護人聲明；公開政策回報 `guardianConsentMethod=in-app`。舊 Email token 確認路由保留並受政策版本與資格 revision 限制。Public pages 同由 API 提供 `/privacy`、`/support`、`/account/verify`、`/account/reset-password` 及自有 CSS／JS，不新增 executable component。`PUBLIC_BASE_URL` 必須指向可路由這些根路徑的 API 公開 HTTPS origin。

`withUsersTransaction` 以固定順序取得帳號鎖，並將 transaction-scoped repository 傳入 service；不得用 Pool.query 混用 transaction。家庭權限與虛擬交易依此保護跨 instance 並行操作。RateLimitStore 由相同 PostgreSQL resource 提供原子計數，沒有新增 Redis resource。

AI 的教育功能只選擇教材 ID／順序，正文由 `educationCatalog.ts` 提供；自由問題仍可作選題輸入，但不生成任意理財建議。實際資料類別及安全限制以 [安全與隱私](security-and-privacy.md) 為準。

## 訂閱、分頁與跨 instance 一致性

訂閱是獨立合約；付款仍屬 MoneyEvent，可透過 `subscriptionId` 關聯。POST 合約與可選首次付款／舊付款關聯共用交易，完整 payload fingerprint 保護重試；GET 訂閱分開回傳合約、月承諾成本與舊付款候選。紀錄使用 cursor 分頁，可帶 `type` 由伺服器篩選分類；dashboard／insights 仍以全量資料計算。

虛擬訂單以資料庫鎖內的 `executionSequence` 重建執行順序，不能使用交易開始時間判斷先後；家庭摘要在鎖定前擷取的成員集合若已變動，回 409 要求重試。日期型訂閱保留 PostgreSQL DATE 的原日曆，不經 UTC 轉換；近零報酬率複利使用穩定公式。

拒絕／撤回 AI 授權或目前唯讀時，學習頁可經 `/api/education/catalog` 讀取固定受控教材；不產生外部 AI 請求。Catalog 不含個人摘要，完成標記僅在當前 Client 記憶體，不保存於帳戶；AI 個人化選題仍需當前資格及授權。

## 簡化啟動邊界

MAIL_PROVIDER 未填／disabled 時不建立 SMTP transport，可啟動 production；AuthService 開放註冊／登入、不強制 Email 驗證，停用新的驗證／重設／舊式監護人寄信請求；現行 15–17 歲監護人聲明走 App 內端點，不依賴 SMTP。Email 仍是未驗證登入識別。年齡、監護人、AI 及資料權限仍由 API 驗證。公開頁及 Client 依 mailEnabled／registrationEnabled／emailVerificationRequired／guardianConsentMethod 顯示可用流程。寄信停用不改年齡政策，也不把既有帳號標為已驗證。

供應商說明放在 `providerPolicies.ts`，系統 OpenAI 可用 `OPENAI_DATA_*` 覆寫；reviewed=false 仍能建立服務；AuthService 在授權與 AI 呼叫前拒絕未確認政策，HTTP 層另保留檢查。配置缺失不會觸發自動 Demo／供應商切換。通用政策預設在 publicConfig.ts，公開 origin 與真實營運資料仍需填寫；備份0表示無定期備份，不更動資料庫。

公開隱私與支援頁由 API 提供 `/privacy`、`/support`，不依賴測試 Web Resource；繁中與英文可由頁面切換，或以 `?lang=zh-Hant`／`?lang=en` 指定，否則依瀏覽器語言。預設使用 App 的淺紫／靛色 tokens，另提供深色主題；公開內容尚未審核時維持 503。隱私版本預設為 `2026-12-28-byok-v3`；舊的覆寫值須同步更新，詳見部署文件。
