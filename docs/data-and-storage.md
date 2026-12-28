# 資料與儲存

## 資料所在位置

| 位置 | 內容 | 壽命 |
|---|---|---|
| PostgreSQL | 帳號、工作階段、財務紀錄、同意與資格、加密的自備金鑰、限流與額度計數、刪除 journal | 見「保存期限與刪除」 |
| API 記憶體 | 證交所行情快取（15 分鐘）；`DATA_PROVIDER=memory` 時的全部資料（只限非正式環境） | 程序結束即消失 |
| App 與 Web 本機 | 登入 token、待確認操作、提醒設定、主題偏好 | 見「裝置上保存的資料」 |
| 訪客模式 | 財務資料只在 App 記憶體 | 關閉 App、重新載入網頁或離開訪客模式即清除 |
| AI 供應商 | 單次請求的內容 | 依各家政策，見 [外部整合](integrations.md) |

自然語言原文只存在於單次解析請求，不寫入資料庫、事件或日誌。Client 不直接連資料庫。API 從 Bearer token 推出 `user_id`，個人資料的查詢都以它篩選。存取他人的事件、訂閱或課程回「查無」，不透露資料是否存在；家庭成員之間只共用[安全與隱私](security-and-privacy.md)列出的欄位。

## 資料表

共 21 張，依 migration 順序。欄位細節以 `backend/migrations/` 為準。

| 資料表 | 內容 | 重要約束 |
|---|---|---|
| `accounts` | Email、scrypt 雜湊與 salt、個人資料是否完成、Email 驗證時間 | `email`、`user_id` 唯一 |
| `sessions` | token 的 SHA-256、建立、到期、撤銷時間 | token 雜湊唯一；隨帳號刪除 |
| `profiles` | 月與週預算、目標、語氣、角色（`child` 或 `parent`） | 每帳號一筆；預算與目標金額須為正，已存金額可為 0；角色與家庭成員角色以 trigger 保持一致 |
| `money_events` | 收入、支出、訂閱付款、分帳、需要或想要判斷、來源、`subscription_id`、內容指紋 | `(user_id, idempotency_key)` 唯一；`spending_intent` 限三個列舉值，收入不得帶此欄位由 API 檢查；`source` 限 `manual`、各家 AI、`deterministic-demo` 與歷史值 `liangjie-ai` |
| `lessons` | 微課內容、選項、完成狀態、來源、`metadata` | `source` 同上 |
| `virtual_investment_accounts` | 起始虛擬現金 | 每帳號一筆 |
| `virtual_investment_orders` | 標的、方向、數量、成交價、行情日期與來源、冪等鍵、`execution_sequence` | `(user_id, idempotency_key)` 與 `(user_id, execution_sequence)` 唯一 |
| `family_groups` | 建立者、邀請碼雜湊、到期時間、是否有效 | 有效邀請碼雜湊唯一 |
| `family_members` | 家庭與帳號關聯、角色快照、加入時間 | 一個帳號只能在一個家庭 |
| `ai_consents` | 目前同意狀態、政策版本、授權與撤回時間 | 每帳號一筆，不是事件帳本 |
| `rate_limit_counters` | 限流計數，鍵為雜湊 | 到期後清除 |
| `account_action_tokens` | Email 驗證與密碼重設的 token 雜湊與用途 | 每帳號每用途一筆 |
| `subscriptions` | 名稱、金額、月或年週期、錨定日、原扣款日與月、啟用狀態、冪等鍵、內容指紋 | `(user_id, idempotency_key)` 唯一 |
| `service_eligibilities` | 年齡區間、政策版本、監護人狀態與方式、舊 Email 流程的監護人信箱、版本號 `revision`、AI 同意綁定的版本 | 每帳號一筆；成年與監護人狀態需相符 |
| `guardian_action_tokens` | 舊 Email 流程的 token 雜湊、監護人信箱、用途、到期、版本；寄出的信含申請者的帳號 Email | 每帳號每用途一筆 |
| `ai_usage_daily` | 每日 AI 次數，以台北日期與雜湊後的使用者為鍵；個人列另存帳號編號以便連帶刪除，全站列沒有帳號 | 鍵 `(usage_day, subject)` |
| `ai_operation_leases` | 進行中 AI 操作的並行租約與到期時間 | 到期自動回收 |
| `deleted_account_journal` | 帳號 ID 的 SHA-256 與刪除時間 | 沒有帳號外鍵 |
| `user_ai_credentials` | 每帳號每供應商一份加密憑證：模型、金鑰版本、IV、密文、驗證標籤、驗證與更新時間。ChatGPT 存 access 與 refresh token，不存 Email 或姓名 | 主鍵 `(user_id, provider)` |
| `user_ai_preferences` | 使用中的自備供應商；沒有列代表使用系統預設 | 外鍵指向已存在的金鑰 |
| `chatgpt_link_attempts` | 進行中的 ChatGPT 連結：階段、`state` 或一次性代碼的雜湊、工作階段雜湊、到期時間與加密的驗證資料 | 每帳號一筆 |
| `schema_migrations` | 已套用的 migration 檔名、checksum、時間 | 由 migration 程式建立 |

帳號刪除時，與帳號關聯的列都直接或間接以外鍵一併刪除。例外是 `deleted_account_journal`、`schema_migrations`、沒有帳號外鍵的 `rate_limit_counters`（到期清除），以及 `ai_usage_daily` 的全站合計列（約 7 天清除）。

## 金額與日期

- 金額是新臺幣整數，欄位名稱以 `_minor` 結尾，單位是 1 元，不使用浮點數。單筆上限 100,000,000。
- 虛擬成交單價是 `numeric(14,2)`，總額由 API 以單價乘數量四捨五入。
- 時間戳用 `timestamptz`，API 以含時區的 ISO 8601 傳遞。目標日期與訂閱錨定日是 `date`，只代表日曆日，不做時區轉換。
- 每日 AI 額度與訂閱提醒以 Asia/Taipei 計算。
- 週期、分帳與課程選項存成 JSONB。內容在 API 寫入前經 Zod 驗證，讀取時直接轉換，不再驗證，因此不要略過 API 直接改資料表。不保存 AI 推論，也沒有市場行情歷史表。

## Migration

規則：

- 檔名 `NNN_說明.sql`，依檔名順序執行，每個檔案在一個交易內，成功後寫入 `schema_migrations` 的檔名與 SHA-256。
- 已套用的檔案被改動時，程式拒絕啟動並指出檔名。要改結構就新增下一號，不改舊檔。
- 執行時先取得 advisory lock，多個實例同時啟動不會互撞。
- 只前進，沒有 down script。退回舊版程式不會退回資料表。
- Docker 映像在 `DATA_PROVIDER=postgres` 時，先做設定檢查，再執行 migration，最後才開始監聽。失敗時容器結束。
- 手動執行：`npm run migrate`（見 [後端說明](../backend/README.md)）。

| 編號 | 作用 |
|---|---|
| 001 | 帳號、工作階段、個人資料、收支事件、微課 |
| 002 | 個人資料角色；事件的需要、想要與理由 |
| 003 | 虛擬投資帳戶與訂單 |
| 004 | 家庭群組與成員 |
| 005 | 第三方 AI 同意 |
| 006 | 邀請碼改存雜湊並設到期（舊短碼停用）、修正歷史角色、角色一致性 trigger、限流計數 |
| 007 | Email 驗證時間、驗證與重設 token、工作階段撤銷索引 |
| 008 | 訂閱合約、事件的訂閱關聯與內容指紋與來源、事件分頁索引、虛擬訂單 `execution_sequence`（回填舊資料）、微課 `metadata` |
| 009 | 年齡與監護人資格、監護人 token |
| 010 | 每日 AI 額度與並行租約 |
| 011 | 最小刪除 journal |
| 012 | 監護人同意方式欄位（`email` 或 `in-app`），既有已核准且有 Email 的紀錄回填為 `email` |
| 013 | 放寬事件與微課的 `source` 以容納四家供應商；新增自備金鑰與偏好表 |
| 014 | 自備憑證與偏好可用 `chatgpt`；新增 ChatGPT 連結嘗試表 |

## 連線與連線池

- `DATABASE_URL` 必須是 `postgres://` 或 `postgresql://`，含主機與資料庫名；網址參數不得帶 SSL、host、service 等會覆寫設定的選項。
- `DATABASE_SSL=true` 時強制驗證憑證，可用 `DATABASE_SSL_CA` 指定 PEM 根憑證。沒有關閉驗證的選項。同一私有網路內的連線依平台說明使用 `false`，見 [部署說明](deployment.md)。
- 連線池預設 10 條（`DATABASE_POOL_MAX`，1–100），閒置 30 秒釋放，連線逾時 5 秒。
- 限流、AI 額度與帳號鎖都使用同一個資料庫。增加 API 實例前，先確認 實例數 × 連線池上限 不超過資料庫連線上限。

## 裝置上保存的資料

| 資料 | iPhone 與 Android | Web |
|---|---|---|
| 登入 token | 系統安全儲存（iOS Keychain，裝置解鎖後可用、不隨備份轉移；Android 由安全儲存外掛管理） | 瀏覽器儲存空間 |
| 待確認的記帳草稿、訂閱、虛擬訂單、撤回 AI 同意旗標 | 系統安全儲存，鍵含帳號編號 | 瀏覽器儲存空間 |
| 主題偏好、是否看過贈送說明（依帳號） | 偏好設定 | 瀏覽器儲存空間 |
| 提醒開關 | iOS `UserDefaults`；Android 私有偏好設定 | 不支援 |
| 已排定提醒、綁定 token、是否問過通知權限 | 系統通知排程；Android 另存私有偏好設定 | 不支援 |
| 匯出檔 | iOS 暫存目錄，分享結束後刪除，App 啟動時再清一次；Android 快取目錄，超過 15 分鐘的檔案於下次啟動或下次匯出時清除 | 瀏覽器下載 |

- 待確認操作只含原請求與冪等鍵，不含 token、模型金鑰或自然語言原文。
- 送出訂閱或虛擬訂單前，必須先把待確認操作存進裝置，存不進去就不送出。記帳與撤回 AI 同意在存檔失敗時仍會送出並提示，此時重開 App 後無法自動接續。
- 登出時清除 token，保留待確認操作，讓同一帳號重新登入後能確認結果。在 App 內刪除帳號則一併清除。
- 自備金鑰輸入框在送出後立即清空，金鑰不寫入裝置。
- Android 關閉自動備份與裝置轉移，因此上述資料不會進入雲端備份。
- 通知內容不含金額或訂閱名稱。

## 保存期限與刪除

| 資料 | 期限 |
|---|---|
| 帳號、財務、學習、家庭、同意資料 | 到使用者刪除帳號為止 |
| 工作階段 | 7 天。過期或撤銷的列定期清除 |
| Email 驗證與密碼重設 token | 30 分鐘 |
| 舊式監護人 token | 30 分鐘，一次性 |
| 家庭邀請碼 | 24 小時，可更新或停用 |
| 限流計數 | 視窗為 60 秒，到期後由每小時的清理移除 |
| 每日 AI 次數 | 約 7 天 |
| ChatGPT 憑證 | 到中斷連結、授權失效或刪除帳號為止 |
| ChatGPT 連結嘗試 | 10 分鐘內有效，完成或逾期後清除 |
| AI 並行租約 | 操作結束即刪除；異常中斷時到期後清除 |
| 刪除 journal | 不自動清除 |

API 啟動時與之後每小時，各清理一輪過期資料。工作階段、驗證與重設 token、限流計數每類每輪最多 1000 列；監護人 token、AI 租約與舊額度沒有列數上限。清理失敗只記安全訊息並在下一輪重試；過期 token 即使還沒清掉也不能使用。

**刪除帳號：** App 設定內輸入目前密碼並再確認。API 在同一交易寫入 journal 並刪除帳號列，外鍵連帶刪除其餘資料。家長刪除時，其建立的家庭一併解散。同一 Email 可再註冊。

**定期備份：** 程式不建立也不刪除備份。`BACKUP_RETENTION_DAYS` 預設 `0`，只決定隱私頁顯示的備份說明，必須符合平台實際設定。目前決定不啟用平台備份，資料庫損毀時無法復原，見 [部署說明](deployment.md)。

## 刪除 journal

`deleted_account_journal` 只存帳號 ID 的 SHA-256 與刪除時間，沒有 Email、帳務或密碼。雜湊仍可與已知的帳號 ID 對應，屬假名化資料，不是匿名資料。用途是還原舊備份後，再次移除已刪除的帳號，避免復活。

- 啟用備份後要定期匯出，加密並存放在資料庫主機以外；保留到所有早於刪除時間的備份與副本都已銷毀。
- 011 之前的刪除沒有紀錄。
- 還原與對帳流程見 [部署說明](deployment.md)，這個流程尚未做過演練。

## 匯出內容

`GET /api/privacy/export` 回傳本人的 JSON：帳號基本資料（編號、Email、建立時間、是否驗證）、資格、AI 同意、個人資料、收支事件、訂閱、微課、虛擬訂單、家庭成員身分（家庭編號、角色、加入時間）。不含密碼、工作階段、token、自備金鑰、ChatGPT 憑證與其他家庭成員的資料。

## 合成種子

`ALLOW_DEMO_SEED=true npm run seed:postgres-demo` 建立一個無法登入的合成帳號、個人資料與四筆固定事件，可重複執行。沒有設定開關時，寫入前即拒絕。種子只用於本機與測試，不放進自動部署。
