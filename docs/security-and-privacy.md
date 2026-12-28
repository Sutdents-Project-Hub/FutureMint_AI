# 安全、身份與隱私

## 2026-12-28 更新

- 執行環境改用 Node.js 26 LTS，直接依賴全部升級；實際版本與 `npm audit` 結果見[測試證據](testing-and-evidence.md)。
- 系統 AI 改為 OpenAI 官方 API；新增成年使用者自備金鑰，規則見下方「使用者自備的 AI 金鑰」。
- 補強安全標頭、日誌遮蔽、逾時與平順關閉，並為 Railway 新增明確開啟的來源 IP 設定。
- 2026-10-29 的維護紀錄保留在[測試證據](testing-and-evidence.md#2026-10-29-資安維護)與[部署說明](deployment.md#2026-10-29-資安維護)。

## 身份與授權

- Email/password registration 與 login 由 Fastify API 處理。
- 註冊與重設密碼採 8–128 個字元，需包含英文字母與數字。App 註冊與公開重設頁面要求確認密碼；兩次輸入不一致時阻止送出，確認值僅在 Client 比對、不傳送 API 或保存。登入直接驗證既有密碼，不要求再次輸入。
- Password 以 Node.js scrypt、每個帳號隨機 salt 與 timing-safe compare 驗證；資料庫不保存明文 password。
- Session token 使用 cryptographically random bytes，Client 只收到明文 token；PostgreSQL 只保存 SHA-256 token hash。
- Session 七天到期；logout 設 revoked timestamp。
- API 每次從 session 推導 account，所有 repository query 都依 account `user_id`；不接受 Client 指定 ownership。
- 已保存的 MoneyEvent 只能由擁有該 session 的帳號完整更新或刪除；更新不接受／改寫建立時的 idempotency key，查無該帳號紀錄時回相同 404。
- App 內帳號刪除需目前密碼再驗證與文字二次確認；成功後以同 transaction 保存僅含 account ID 雜湊與時間的最小刪除 journal，再刪除 live account 及 FK cascade 資料、使現有 sessions 失效並清除 Client token。

帳號流程已補上 Email ownership verification、一次性 password reset 及重設後所有 session 失效；production 可不設定 SMTP，此時開放未驗證 Email 的註冊／登入，新的寄信流程停用；帳號 Email 僅作登入識別，不能當成信箱所有權、帳號復原或監護人身分證明。仍未提供 MFA、獨立的所有裝置登出、breached-password screening 或家庭所有權轉移；這些功能不等於正式未成年人營運條件已獲確認。

### 家庭關聯與資料權限

- 家長帳號可建立 24 字元、區分大小寫的 base64url 邀請碼（144-bit 隨機）；孩子帳號輸入邀請碼後加入同一個 `family_id`。同一帳號不可加入兩個家庭。
- 家長只能取得孩子的 `childSummaries`：預算、收入／支出／訂閱彙總、可用金額、目標進度、提醒數量與教學摘要；API 不回傳孩子的交易事件、原始輸入、email 或投資訂單。
- 孩子只能看到家庭成員的角色標籤，不會取得家長的預算、流水或摘要。家長有孩子關聯時不可直接離開，避免留下無主家庭。
- 帳號加入家庭後角色會鎖定；若要從孩子改成家長或反過來，必須先解除家庭關聯，避免藉由修改 profile 繞過權限。
- 邀請碼只在建立／更新時回傳家長，資料庫只保存 SHA-256 hash；24 小時到期，可更新或停用。一般家庭查詢不回傳原碼；實際授權在 API 由 session 推導 user id 並再次檢查 account role，Client 不可自行指定被分享的 user id。

## API 邊界

- Fastify body limit 32 KiB；Zod 驗證 request。
- CORS 僅允許 `ALLOWED_ORIGINS` 完整 origins；未填時使用 PUBLIC_BASE_URL 的 API自身origin；production 只接受 HTTPS origin，帶 path／尾端 `/` 或格式錯誤即拒絕啟動。
- 全域 rate limit 120 requests／minute；auth routes 10 requests／minute；AI 產生／陪讀 routes 20 requests／minute。正式 PostgreSQL adapter 使用跨 instance 原子計數；另外限制同一 email 的帳號請求與同一 user 的 AI 請求，key 只存 hash。來源 IP 有兩種設定，只能擇一：`TRUSTED_PROXY_CIDRS` 只接受實際連入的 proxy IP／CIDR；`CLIENT_IP_HEADER=x-real-ip` 只在容器僅能經由平台代理連入時使用（Railway）。兩者都空白時不信任任何轉送標頭，也不使用 hop count。自架主機的防火牆不得公開 container port。
- Response 使用 no-store、nosniff、frame deny、referrer policy 與 restrictive CSP。
- PostgreSQL query 全部使用 parameter placeholders。
- AI 回覆視為不可信任：去 fence／抽 JSON 後再做 schema、列舉、金額、日期與範圍驗證；教育回答只接受嚴格 topic ID／不重複的順序，不接受模型提供的正文、建議或 URL；畫面內容一律從受控繁體中文教材取得。解析建議理由、澄清與拒絕文案也映射為程式提供的說明，無效結構回 `ai_invalid_output`。
- 金額、預算、訂閱、六個月收支與三條投資情境由 deterministic code 計算；AI 不產生資產數值。
- 虛擬投資價格只由後端市場 adapter 選取，Client 不可自訂成交價；後端驗證現金、持有量、教學標的與 idempotency。
- 公開市場 route 只回傳已篩選的 TWSE 日資料並有獨立 rate limit；不含使用者、帳號或投資組合資訊。

## 秘密

只放 API 的平台 runtime 環境變數：

- `DATABASE_URL`
- `OPENAI_API_KEY`
- `AI_CREDENTIAL_ENCRYPTION_KEY`、`AI_CREDENTIAL_ENCRYPTION_KEY_PREVIOUS`
- `SMTP_USER`、`SMTP_PASSWORD` 等郵件認證資料

可公開但仍需正確設定：

- Flutter build argument `API_BASE_URL`
- API `ALLOWED_ORIGINS`
- `OPENAI_MODEL`（不是機密）

本機直接啟動 API 時，秘密只放已忽略的 `backend/.env`；本機 Docker Compose 則只放已忽略的根目錄 `.env`，由 Compose 在 API runtime 注入。歷史上可能存在的 ignored `local.settings.json` 不再使用，也不得讀取、提交或複製。GitHub repository、Dockerfile、build arguments、Flutter bundle、文件、測試 fixture 與 log 都不得含真實 key、password、token、connection URL 或學生資料。

SMTP 單元測試只用明示的合成帳密及 `smtp.example.invalid` 主機；啟動設定驗證不建立 transport，寄信測試使用 mock，不連真實 SMTP。收到秘密掃描通知時先對照原始 commit／檔案與 fixture；若是真實憑證，先由供應商撤銷／輪替，再更新 runtime secrets，不能把刪檔或改 private 當成撤銷。合成 fixture 誤報的證據與線上結案狀態見 `docs/testing-and-evidence.md`。

## Log 與錯誤

- API log 只記 request ID、route outcome、provider event type 與安全的 latency／錯誤類型。
- 不記錄 Authorization header、email、password、session token、capture 原文、完整財務事件、prompt、AI response、SQL connection string 或 stack response。
- Client 只顯示可操作的安全錯誤；server error 不回 SDK／SQL／stack detail。
- 平台存取紀錄、建置紀錄與 PostgreSQL log 也需檢查 retention 與存取權限。

## 隱私與外部 AI

當前外部供應商會收到單次 capture 文字；學習規劃只送分類、月預算及目標是否存在等最小摘要，陪讀只送問題與主題，不送完整流水或密碼。文字／貼上是唯一入口，沒有圖片或 OCR；原文不持久化，但傳送外部仍需明確授權。

Client 顯示目前 provider、requested model、接收方與資料條款；API 的 `aiConfig.ts` 對 provider、model、base URL、recipients、terms 及 `PRIVACY_POLICY_VERSION` 產生 `third-party-ai-v3-<fingerprint>`，不包含金鑰。授權必須附該帳號目前使用中供應商的 `policyVersion`；供應商、模型或公開說明變動後舊授權失效，四個 AI 入口都在呼叫供應商前攔截。不自動切換 provider，拒絕／撤回後仍可使用手動功能及受控教材。

撤回會阻止新請求；結果不明時，App 先停用 AI 並持續重送，重開 App 後也一樣。已完成資格／授權 admission 的請求可能完成，不能承諾中途取消上游。供應商條款、保留、訓練、subprocessors、地區及刪除能力需營運查核，程式內同意不代表已法遵。TWSE request 只取公開市場資料，不送帳號、持倉或訂單。

## 部署 checklist

- Railway、Coolify 與 GitHub 帳號啟用 MFA，GitHub App 只授權單一 private repository。
- PostgreSQL 不公開 port；使用 internal URL 與唯一高強度 credentials。
- Frontend／API 強制 HTTPS；`ALLOWED_ORIGINS` 不含 `*` 或 preview wildcard。
- Secret 只設 runtime，部署或截圖前遮蔽。
- 本輪不建立定期備份；若日後啟用，排程寫入受控 storage 並實際驗收 restore，不把設定天數當成已備份證據。
- 上線前輪替任何曾貼在聊天、截圖、PDF 或 log 的測試 key。

## 帳號恢復與並行保護

驗證／重設 token 使用 256-bit 隨機值，資料庫只存 hash，30 分鐘到期且每個帳號／用途只保留最新一枚。密碼重設以交易消耗 token、更新密碼並使 sessions 失效；登入建立 session 也確認仍為同一版密碼。查無帳號與郵件失敗的重設申請均回相同 accepted，不回 token。郵件連結使用 URL fragment，GET 不消耗；頁面清除網址 fragment，按鈕 POST 才消耗 token，採 no-referrer、自有 CSP，不載入第三方資源。

原生 Client 使用 flutter_secure_storage（iOS Keychain）；從舊 SharedPreferences 遷移成功後才移除舊值。Web 仍使用瀏覽器 local storage，登出或到期會清除。Client 用 session epoch 防止舊 401／舊非同步結果清掉新登入，儲存操作依序執行。Android 關閉自動備份，避免備份加密 token 檔。

家庭角色、成員變更與讀取摘要使用固定排序的 per-user transaction locks，資料庫另有 role consistency triggers。家庭建立使用同一個 PoolClient 的 BEGIN／COMMIT／ROLLBACK；虛擬交易持有同一帳號的資料庫鎖後重算資金與持倉，支援多 API instances。

API 啟動及每小時分批清理到期／撤銷 sessions、到期 action tokens 與限流 counters（每類每輪最多 1000）。清理失敗只記安全訊息，下一輪重試；即使尚未清除，驗證仍立即拒絕過期 token。大量累積時需監控積壓與調整維運排程。

公開政策由設定產生；缺少真實營運者、客服、資料地區、API origin 或 PRIVACY_POLICY_REVIEWED=true 時 production 拒絕啟動；政策版本、備份0、最低年齡15與通用說明有內建預設。供應商說明缺少／未確認時 API 可啟動，但外部AI授權與呼叫均阻擋。此旗標代表營運者確認，程式不會自行宣稱法遵完成。

## 臺灣年齡、監護人與資料權利

首次正式註冊提交 `ageDeclaration:{ageBand,policyVersion,accepted:true}`；現行版本為 `tw-service-age-15-in-app-v2`。`under-15` 拒正式帳號、可合成訪客體驗；`15-17` 由家長或法定代理人拿著已登入孩子的裝置，勾選單一同意框並確認；`18-plus` 自行聲明。App 內送出的三個聲明欄位（年滿 18 歲、法定代理人、已閱讀並同意）必須全為 true。這是本人帳號中的聲明紀錄，沒有監護人獨立登入或身分查核，不可稱為身分驗證。家庭角色／摘要分享與第三方 AI 授權仍須分別選擇；孩子可在設定撤回監護人同意。舊政策帳號重聲明時沿用原 age band，不得改成年；更正仍需營運客服查核。

現行流程由孩子本人登入後呼叫 `POST /api/privacy/guardian-consent/in-app`，body 帶當前 policy version 與三個全為 true 的聲明；API 只接受 15–17 歲且年齡政策相符的帳號。transaction 內核准、將 email 清空、method 設為 `in-app`、revision 加一、清除舊 guardian tokens 並重設 `aiConsentRevision`。重複核准冪等，不會重複增加 revision；新增監護人核准不會復活先前的 AI 同意。孩子可以在設定撤回。此設計沒有家長個別登入或外部身分驗證，畫面與政策須清楚表達為聲明。舊 Email API 保留供相容，token 仍受政策版本、revision、到期及一次性限制；Email 控制權與聲明均不證明合法監護人身分。家庭角色、摘要分享與 AI 授權彼此獨立。

待聲明／監護人未核准／撤回後，阻止新的正式寫入與外部 AI；本人仍可登入、讀取／匯出、求助、重試與刪除。匯出只含自己 JSON，不含密碼、session/token、秘密或其他家庭成員明細。所有 onboarding 狀態保留登出、刪除及 help/retry 入口。

iPhone／Android 提醒只在本機排程、不使用 APNs／FCM；通知正文不包含金額、訂閱名稱或帳務，路由 metadata 僅有帳號／本機綁定識別。登出／刪除／帳號切換清除 pending／delivered reminders，立即取消未完成權限結果，舊回覆不能重新開啟舊帳號；Android 非公開 receiver 另核對綁定 token。只在使用者啟用時要求通知權限，不要求 exact-alarm 或電池豁免。別台變動只能在同步後重排。備份與還原的刪除不復活仍是外部驗收條件。

刪除 journal 用於防止舊備份還原後帳號復活，不含 Email、帳務、password／session。限制存取及加密異地保存，保留到所有早於刪除的備份副本銷毀；營運者確認銷毀後才可依保留政策清理。011 前的刪除不會自動補出紀錄；production 備份／隔離還原仍待驗收。

記帳、訂閱建立與虛擬訂單的待確認內容在 HTTP 前保存原請求／冪等鍵，按帳號 ID 隔離；原生使用 Keychain 等系統安全儲存，Web 使用該瀏覽器 storage。登出保留待確認意圖，供同帳號重新登入確認結果；App 內刪除帳號會清除本機該帳號意圖，若清除失敗顯示提示。另保存「撤回 AI 同意尚未確認」的標記。這不包含 session token、模型 key 或自然語言原文；清除裝置資料亦會移除意圖。

## 可選設定的安全界線

寄信未啟用時，在查帳號前就明確回 mail_disabled，避免忘記密碼畫面宣稱已寄出；實際 SMTP 送達失敗仍採 generic accepted 避免帳號探測。無 SMTP 可註冊／登入，不強制 Email ownership；Email 保持未驗證，年齡／監護人與 AI 同意門檻仍維持。現行 15–17 歲監護人聲明走 App 內流程，不要求 SMTP；SMTP 開啟後，新的重設信只寄給已驗證信箱；未驗證／未知信箱仍回相同 accepted，不能依收件能力取得未驗證識別所屬帳號。

供應商說明維護於版本化 `providerPolicies.ts`，附官方來源與查證日期。未確認的說明不放行舊的 AI 授權；使用者須同意目前版本。`reviewed=true` 代表營運者已閱讀並採用公開說明，不代表供應商作出額外保證，也不代替正式營運與上架驗收。

## 使用者自備的 AI 金鑰

| 風險 | 作法 |
|---|---|
| 資料庫外洩 | AES-256-GCM 加密，每筆獨立隨機 IV；主金鑰只在 API runtime，不進資料庫 |
| 把密文搬到別的帳號 | 加密時綁定帳號、供應商與金鑰版本，不符即無法解密 |
| 從畫面、日誌或匯出看到金鑰 | 回應只有末四碼；日誌遮蔽；匯出不含；App 送出後立即清空輸入框，不寫入裝置 |
| 被導向惡意網址 | 供應商主機固定在程式，不接受自訂網址 |
| 未成年人使用 | 只開放已聲明 18 歲以上者，儲存與每次使用都檢查 |
| 資格改變後金鑰留在伺服器 | 立即停止使用；設定頁仍列出「先前存的金鑰」，本人可移除 |
| 濫用驗證端點 | 每帳號每分鐘 10 次，另有每日與並行上限 |
| 主金鑰更換 | 舊值放 `AI_CREDENTIAL_ENCRYPTION_KEY_PREVIOUS`，只供解密並逐筆換新 |

年齡是使用者自行聲明，不是身分驗證。主金鑰遺失時無法還原，使用者需重新填寫。Gemini 的年齡條款限制見[部署說明](deployment.md#3-ai-供應商)。

### 雙語公開說明（2026-10-02）

`/privacy` 及 `/support` 提供繁中／英文與明暗主題；公開政策涵蓋帳號／資格與理財資料用途、可選 SMTP、外部 AI 接收者及傳送欄位、家庭分享、地區／保存、帳號刪除與最小 journal、裝置儲存／提醒、來源 IP／平台紀錄、不提供資料的影響及當事人權利（查詢或閱覽、製給複製本、補充或更正、停止蒐集處理利用、刪除）。新增或移除保存欄位、AI 傳送欄位或處理者時，要同步修改 `backend/src/http/public-page-content.ts` 的兩種語言。動態營運者、信箱、地區與供應商說明必須 HTML escape；帳號一次性 token 保留在 URL fragment、透過 POST 使用並清除網址，語言切換不得把 token 放入 query。政策未 reviewed 維持 503。內建的供應商說明在英文頁顯示對應譯文；營運者自訂的條款維持原文，不捏造訓練／保存或上游承諾；公開文字不能取代真實法律與平台設定驗收。

## Client 停止分享與發布檢查（2026-10-02）

孩子加入前以確認畫面選擇家庭摘要分享；邀請碼與 App 內監護人聲明都不驗證監護人身分，也不取代年齡資格或 AI 授權。離開家庭及停用邀請是減少分享的操作，Client 不再以 `canWrite=false` 阻擋，後端仍驗證 session、角色及家長不可留下無主家庭。新增或更新邀請、加入家庭仍需服務資格。退出後不刪個人帳號、流水或監護人／AI 設定。

發布腳本只 GET 公開 health、service-policy、雙語 privacy／support；不傳 session／帳號／財務資料，不寄信或呼叫 AI。它要求現行 15+ 政策、`guardianConsentMethod=in-app`、註冊開啟，以及 mail／Email 驗證能力彼此一致；disabled mail 加 `emailVerificationRequired=false` 合法。檢查無法證明監護人法定身分、客服收信、SMTP 真實送達或完整法遵；人工驗收仍必要。
