# 部署說明

## 目前狀態（2026-12-28）

| 環境 | 狀態 |
|---|---|
| Railway | 使用者決定的新正式環境，專案 `futuremint-ai` 已建立、寫入權限已確認。**尚未部署** API 與資料庫 |
| Coolify | 仍執行舊版 API 與 PostgreSQL。舊資料不搬到 Railway |
| App Store／Google Play | 尚未送審。App 會改用學生的 Apple 開發者帳號重新打包 |

本次程式改版後，舊的 Coolify 設定 `AI_PROVIDER=liangjie` 不再有效：

- Coolify 的 API 已開啟自動部署時，推送 `main` 會觸發建置，新容器會在設定檢查階段停止，舊容器繼續服務。
- 推送前先關閉 Coolify 自動部署，或先照本文件更新它的環境變數。

根目錄 `compose.yaml` 只供本機三容器整合。平台只讀 GitHub 上的 commit，沒有推送的修改不會部署。API 部署成功不代表 App 已發布。

## 1. Railway：第一次部署

正式只需要兩個服務：API 與 PostgreSQL。Flutter Web 是選用的測試入口，不需要建立。

### 1.1 GitHub 來源

1. 由 GitHub 組織 `Sutdents-Project-Hub` 的擁有者，到 [Railway GitHub App](https://github.com/apps/railway-app) 按 Install 或 Configure，選「Only select repositories」並只勾選 `FutureMint_AI`。不是擁有者時，GitHub 會送出申請，需等擁有者核准。
2. Railway 專案內至少一位成員，要在自己的 Railway 帳號連結 GitHub，且該 GitHub 帳號對此 repository 有貢獻者權限。
3. 在 Railway 專案新增服務，選 GitHub Repo → `FutureMint_AI`。
4. 服務的 Settings 設定：

| 欄位 | 值 |
|---|---|
| 服務名稱 | `futuremint-ai-api` |
| Root Directory | `/backend` |
| Branch | `main` |
| Wait for CI | 開啟，測試沒過就不部署 |
| Region | Southeast Asia（Singapore），`asia-southeast1-eqsg3a` |
| Healthcheck Path | `/api/health` |
| Watch Paths | `/backend/**`，只改 App 時不重建後端 |

依據：[GitHub 自動部署](https://docs.railway.com/deployments/github-autodeploys)、[Monorepo](https://docs.railway.com/deployments/monorepo)、[地區](https://docs.railway.com/deployments/regions)、[健康檢查](https://docs.railway.com/deployments/healthchecks)。

### 1.2 資料庫

1. 新增 PostgreSQL，**先選 Singapore 再寫入資料**。日後搬移地區會停機。
2. 不開啟 Public Access。API 用私有網址連線，填 `DATABASE_URL=${{Postgres.DATABASE_URL}}`（`Postgres` 換成實際服務名稱）。
3. 填 `DATABASE_SSL=false`。同環境的私有網路已由 [WireGuard 加密](https://docs.railway.com/networking/private-networking)；Railway 的資料庫憑證是自簽的，開啟驗證反而無法連線。不得改用公開網址並略過憑證檢查。
4. 備份是否開啟尚待使用者決定，建議開啟每日與每週備份。[Railway Backups](https://docs.railway.com/volumes/backups) 是增量備份，每日備份保留 6 天、每週 27 天、每月 89 天；費用依備份獨有的資料量，以 [Volume 單價](https://docs.railway.com/pricing/plans)（2026-12-28 為每 GB 每月 US$0.15）計算。
5. `BACKUP_RETENTION_DAYS` 填已開啟排程中最長的保留天數（每日加每週為 `27`，全部關閉為 `0`），隱私權頁會依此顯示。Pro／Enterprise 方案以範本建立的資料庫預設三種排程都開啟，此時要填 `89`，或先關閉不需要的排程。

### 1.3 環境變數

以 [backend/.env.railway.example](../backend/.env.railway.example) 為範本。機密只填在 Railway 的 Variables，不寫進 repository。

| 變數 | 要填什麼 |
|---|---|
| `OPENAI_API_KEY` | 你自己的 OpenAI 金鑰，建議為本服務另開專案並設定每月上限。沒填時服務仍可啟動，系統 AI 顯示尚未設定 |
| `OPENAI_MODEL` | `gpt-6-luna` |
| `AI_CREDENTIAL_ENCRYPTION_KEY` | 用來加密使用者自備金鑰。在本機執行 `openssl rand -base64 32`，把結果直接貼到 Railway，不要存在別處。沒填時停用自備金鑰 |
| `AI_BYOK_PROVIDERS` | 建議 `openai,anthropic,xai`。Gemini 已完成，但上線前要先處理第 3 節的條款限制 |
| `SERVICE_OPERATOR` | 公開的營運者名稱，已確認為 `FutureMint AI 團隊` |
| `SUPPORT_EMAIL` | 真的收得到信的客服信箱。目前暫用工作室信箱，值只放平台設定與本機的 `app/.env.appstore.local`，兩邊需一致 |
| `DATA_REGION` | 依實際地區填寫，選 Singapore 時填 `新加坡 Singapore（Railway）`，中英文頁都看得懂 |
| `PRIVACY_POLICY_REVIEWED` | 看過 `/privacy` 內容後才改 `true`。production 要求為 `true` |
| `CLIENT_IP_HEADER` | `x-real-ip`。Railway 只保證這個標頭是真實來源位址，且沒有公開代理網段 |
| `PUBLIC_BASE_URL` | 不填就使用 Railway 產生的網域。綁定自己的網域後改填該網址 |

`PORT` 與 `RAILWAY_PUBLIC_DOMAIN` 由 Railway 提供，不要手動設定。

### 1.4 部署後檢查

1. 部署紀錄依序出現設定檢查、migration 001–013、開始監聽。
2. `/api/health` 回 200，`/privacy` 與 `/support` 兩種語言都正常。
3. `/api/service-policy` 的 `ai.provider` 為 `openai`、`ai.reviewed` 為 `true`。
4. 用兩個不同網路各自連續請求，確認限流分開計算。
5. 用合成帳號走完：註冊、年齡聲明、記一筆、重新部署後資料仍在、匯出、刪除帳號。
6. 用合成文字試系統 AI；再以 18 歲以上的合成帳號試自備金鑰的驗證、切換、重新同意與移除。
7. 最後才把 API 網址寫進 App 的正式設定並打包。

## 2. 共用環境變數

完整名稱與說明見 [backend/.env.example](../backend/.env.example)。設定錯誤時程式只列出變數名稱並停止，不會略過。

| 變數 | 預設與作用 |
|---|---|
| `AI_PROVIDER` | `openai`；`demo` 只供本機。舊值 `liangjie` 會停止啟動 |
| `AI_CREDENTIAL_ENCRYPTION_KEY_PREVIOUS` | 輪替加密金鑰時填舊值，只用來解密；讀到的資料會改用新金鑰重存 |
| `AI_BYOK_PROVIDERS` | 未設定時為 `openai,anthropic,xai`；`gemini` 需明確加入；`none` 全關 |
| `AI_BYOK_DAILY_USER_LIMIT` | 200，自備金鑰的每人每日上限 |
| `AI_DAILY_USER_LIMIT`／`AI_DAILY_GLOBAL_LIMIT`／`AI_MAX_CONCURRENCY` | 30／300／5，系統 AI 上限，以台北日期計算。這是次數限制，不是費用保證 |
| `AI_OPERATION_TIMEOUT_MS`／`AI_MAX_OUTPUT_TOKENS` | 12000／2048 |
| `DATABASE_POOL_MAX` | 10 |
| `DATABASE_SSL`／`DATABASE_SSL_CA` | 使用外部 TLS 資料庫時設 `true`，可附 CA。不提供關閉憑證驗證的選項 |
| `TRUSTED_PROXY_CIDRS` | 能確認代理位址的平台使用，例如 Coolify。與 `CLIENT_IP_HEADER` 擇一 |
| `ALLOWED_ORIGINS` | 未填時使用 API 自己的網址。只有啟用 Flutter Web 時才加入它的完整網址 |
| `BACKUP_RETENTION_DAYS` | 0。只影響公開說明，不會建立或刪除備份 |
| `MINIMUM_AGE` | 15，正式環境不可更改 |
| `PRIVACY_POLICY_VERSION` | `2026-12-28-byok-v3` |

## 3. AI 供應商

- 系統預設是 OpenAI 官方 API，模型 `gpt-6-luna`。程式固定關閉回應保存（`store:false`）。
- 使用者可改用自己的 OpenAI、Claude、Gemini 或 Grok 金鑰，費用由自己的帳戶支付。限已聲明 18 歲以上且符合服務資格的帳號；15–17 歲固定使用系統預設。
- 切換供應商、模型、資料說明或隱私版本後，舊的 AI 同意會失效，需重新同意。
- 失敗時不會自動換成別家，也不會改用系統金鑰。
- 供應商資料說明在 [providerPolicies.ts](../backend/src/config/providerPolicies.ts)，附查證日期與網址。

**上線前要決定：Gemini。** Google 的 [Gemini API 條款](https://aistudio.google.com/docs/terms)要求使用者年滿 18 歲，也不允許用在以未滿 18 歲者為對象、或他們可能使用的 App。FutureMint 服務 15 歲以上學生，即使只開放成年人填金鑰仍可能不符合。建議先不啟用，取得 Google 書面確認後再把 `gemini` 加進 `AI_BYOK_PROVIDERS`。

## 4. 可選寄信與帳號功能

MAIL_PROVIDER未填或disabled時不要求SMTP憑證，可啟動production：

- 可使用訪客；資料僅在App記憶體，結束或切換帳號後消失。
- 可註冊及登入，不要求 Email 驗證；Email 是未驗證的登入識別，不寫入 `emailVerifiedAt`，不自動標記成年或監護人同意。
- 新的驗證／忘記密碼／舊式監護人寄信回 `mail_disabled`；App 說明寄信停用並提醒保存密碼，不能只憑該 Email 人工恢復帳號。
- 成年帳號完成服務聲明後可使用正式功能；15–17 歲由家長或法定代理人在孩子登入的 App 內勾選聲明並確認，未完成者可使用訪客，不能寫入正式資料。流程不要求監護人 Email，也不驗證身分；家庭分享及 AI 授權另外詢問，可在孩子設定撤回監護人同意。
- 舊版已簽發的 Email 確認連結仍只依其 policy version、revision、到期與一次性規則使用；新 App 內流程核准時會清除舊 guardian tokens。公開 support 頁說明當前狀態。

若要提供 Email 驗證與已驗證信箱的密碼重設，再啟用 SMTP：

```dotenv
MAIL_PROVIDER=smtp
SMTP_HOST=
SMTP_PORT=465
SMTP_USER=
SMTP_PASSWORD=
SMTP_FROM=
```

host／帳號／憑證由郵件服務提供；port只接受465或587，強制TLS。SMTP_FROM為已驗證可寄送的純Email。SMTP_USER／PASSWORD只放Runtime secret。正式送達、DNS SPF／DKIM／DMARC、權限及費用另驗收。

### 公開網址、語言與 App Store

政策與支援由 API 的 SSR routes 提供，不需要 Web Resource，使用者不需登入。部署的 `PRIVACY_POLICY_REVIEWED=true` 且公開資訊完整時回 200；未審核環境回 503 服務準備中。

- App 與 App Store 可共用 `PUBLIC_BASE_URL/privacy`；聯絡支援使用 `PUBLIC_BASE_URL/support`。
- 網頁提供繁體中文／English 切換；可用 `/privacy?lang=zh-Hant`、`/privacy?lang=en` 及同樣的 support query。未指定時依 `Accept-Language`，無匹配則繁中。App build 設定仍使用不帶 query 的原本網址。
- 公開頁左上角使用 iPhone App icon（API 的 `public/app-icon.png`）；`npm run build` 複製到 `dist/public/`，Docker image 包含此資產，不需額外 resource 或環境變數。
- 預設淺色及可選 `?theme=dark` 取自 App 的紫色、靛色、圓角與表面 tokens，不載入第三方素材、字型或追蹤。
- 本版政策為 `2026-12-28-byok-v3`，新增自備 AI 金鑰與各供應商說明。未設定 `PRIVACY_POLICY_VERSION` 即採內建版本；既有環境若有舊的明確值或 `MINOR_CONSENT_DISCLOSURE` 覆寫，需更新或移除。隱私版本變更後使用者需重新同意 AI。
- 政策先列重點，再依序說明蒐集項目與用途、處理者、AI 傳送內容、年齡與監護人、家庭分享、保存期限、刪除、裝置資料、不提供的影響及當事人權利；項目對照[個人資料保護法](https://law.moj.gov.tw/LawClass/LawAll.aspx?PCode=I0050021)第 3、8 條整理，不是律師審閱。`MINOR_CONSENT_DISCLOSURE` 與 `AI_DATA_TERMS_DISCLOSURE` 只有另外設定時才會附加在頁面上。
- Google Play 的刪除帳號網址可用 `PUBLIC_BASE_URL/support#delete-account`。
- 營運者須重新閱讀新版政策，核對 `SERVICE_OPERATOR`、`SUPPORT_EMAIL`、`DATA_REGION` 與供應商公開條款。`PRIVACY_POLICY_REVIEWED` 是內容確認，不能取代真正審核，也不能填虛構資料。

Apple 要求 iOS App 提供 Privacy Policy URL，並允許各語言的隱私 URL 本地化；同一可切換語言的公開頁可供 App 及商店使用。App Privacy 資料標籤需另依實際資料流填寫，並非只填網址即可完成。[Apple App Privacy 設定](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/)、[Review Guidelines 5.1.1](https://developer.apple.com/app-store/review/guidelines/)。

## 5. App 打包與轉移到學生帳號

App 的步驟見 [app/README.md](../app/README.md)。順序如下：

1. API 在 Railway 驗收完成，取得最終網址。
2. 學生的 Apple 開發者帳號生效後，在該帳號註冊新的 Bundle ID，把 Team ID 與 Bundle ID 填進本機忽略的 `app/ios/Flutter/Signing.local.xcconfig`；公開網址、客服與版本號填進 `app/.env.appstore.local`。
3. 執行 `app/tool/build_ios_release.sh`。它先檢查公開服務，再產生 IPA，不會上傳或送審。
4. 現有 App Store Connect 紀錄尚未發布過版本，不符合 [Apple 的 App 轉移條件](https://developer.apple.com/help/app-store-connect/transfer-an-app/app-transfer-criteria)。所以要在學生帳號建立新的 App 紀錄。Bundle ID 綁定原開發團隊，刪除後也不一定能在別的帳號重新註冊，建議直接用學生帳號的新 Bundle ID。

### iPhone 正式 archive 的公開配置檢查（2026-10-02；2026-10-03 更新監護人與寄信條件）

`app/tool/check_release_readiness.py` 使用 Python 3 標準函式庫，只 GET 公開端點，不登入、寄信、呼叫 AI 或寫入資料。`build_ios_release.sh` 會在建置前強制執行；不提供略過阻擋的選項。可先獨立檢查：

```bash
cd app
set -a
source .env.appstore.local
set +a
python3 tool/check_release_readiness.py
```

需要檢查：正式 HTTPS URL；health 為 hosted／postgres；臺灣 15+ 現行 policy 及服務資格 gate；`guardianConsentMethod=in-app`；註冊開啟且 mail／Email verification 能力一致（`mailEnabled=false` 時 `emailVerificationRequired` 必須為 false）；外部 AI 公開政策完整且已核准；繁中／英文隱私及支援頁均為 200，營運者／客服與 App build 一致。SMTP disabled 且 Email verification disabled 是可接受配置，不會因寄信停用阻擋 15+ archive。Cloudflare 對公開 Email 的 HTML 改寫會在本機解碼核對，不執行網頁 script。失敗回非零 exit code，阻止正式 IPA。

`MAIL_PROVIDER=disabled` 可同時用於最小 API 與新版 App 內監護人流程，不提供新的 Email 驗證／重設信。若上架設定選擇啟用 SMTP，仍須驗收真實送達；AI reviewed 只能在實際查核供應商後確認。此檢查不取代以下人工驗收：

- 合成成年與 15–17 歲帳號：註冊、符合 runtime 能力的 Email 驗證及密碼重設、App 內監護人聲明與撤回、個人設定、家庭加入／退出；家長只看摘要，孩子不看家長帳務。監護人身分需另由營運查核，程式不驗證。
- 若啟用 SMTP：信件送達、過期／重寄、已驗證信箱的密碼重設與舊 session 失效；客服信箱可收信，不能依未驗證 Email 復原。
- API 重啟後仍能重新登入及取回資料、匯出／刪除；真實 PostgreSQL 跨帳號隔離。
- 已核准 provider／model 的真實 AI 連線、限額及資料條款；Apple Team、Bundle ID、signed TestFlight、真機、App Privacy／年齡問卷及送審資訊。

上述動作另依授權操作。純設定檢查通過、CI validation build 或 API healthy 皆不表示已送審或正式營運驗收完成。

## 6. Coolify 現行環境

在 Railway 驗收完成前保留。停用、刪除或搬移都需要使用者另外授權。

- API 使用私人 repository 的 `main`、Base Directory `/backend`、Dockerfile `/Dockerfile`、port 3000、健康檢查 `/api/health`。
- 若要繼續在 Coolify 執行新版，照 [backend/.env.coolify.example](../backend/.env.coolify.example) 更新變數：`AI_PROVIDER=openai`、`OPENAI_MODEL`、`OPENAI_API_KEY`，移除全部 `LIANGJIE_*`。所有變數只開 Runtime，值含 `$` 時使用 Literal。
- 反向代理位址確認後設定 `TRUSTED_PROXY_CIDRS`，不可信任全部網段，也不可使用 `CLIENT_IP_HEADER`。
- 後台的健康檢查會在容器內執行 `curl`，[Coolify 文件](https://coolify.io/docs/applications/configuration/health-checks)要求映像內必須有它，所以 `backend/Dockerfile` 保留 curl，不可移除。
- 測試 Web 維持停止並關閉自動部署。只停止容器仍可能被下一次推送重新啟動。

### 2026-10-29 資安維護

使用者已授權本輪安全修版提交 main 與既有 API Resource 正式部署；以下較早未部署／不做還原指當時範圍。測試 Web 必須維持 stopped、Auto Deploy=false，不新增 Resource、不調 provider／model。API 18 項既有設定已關閉 build-time 旗標，runtime 與原加密值保持；不得把 runtime secrets 重新設為 build arguments。這不代表歷史 build cache 已清除或憑證已輪替。

PostgreSQL 已沿原卷採用 `postgres:17.11-futuremint-security-20261029`，固定本機 image `sha256:0ee7ce21a6f7f5351fe88e29d21bc5ccc2aaba5c555cf62f2178467c221e4328`。僅更新 libssl3／libcrypto3 3.5.9-r0、zlib 1.3.2-r1 與相依 musl 1.2.6-r3；Postgres／plpgsql binary 不變。冷副本與正式切換前完整資料、schema、roles、序列、large objects、collation 及 Unicode／實際文字排序相等，恢復 API 寫入後禁止回灌升前副本。舊 PG 保全容器 stopped、restart=no，不得啟動。

**本機映像限制**：Coolify standalone Database 的 start／restart 工作會強制 pull，此 tag 不在公開 registry；不得盲按 UI 啟動或重啟。既有 Compose 已保存安全 tag 與 `pull_policy: never`，後續維護須先核現機 image／卷／身分，沿保留的本機映像進行受控啟動。原基底無 RepoDigest，已將精確舊 image 保存為 `postgres:17.11-futuremint-base-20261029`；此 base 與安全 image 都須保留。異機重建需另取得原材料並重新驗證，不保證可從公開 registry 直接重建。

本輪僅為單次維護建立 VPS 上加密備份及隔離還原；不增加定期備份、不改 BACKUP_RETENTION_DAYS=0、不改供應商、公開政策或費用。正式客戶資料／憑證不下載工作站。正式部署完成須另核對 commit、實際 runtime、原卷、migration registry、公開 TLS／權限與 Web 停止狀態；CI 成功不代替此驗收。

## 7. 維運與故障處理

- 日誌不得出現 Authorization、密碼、金鑰、記帳原文、SQL 連線字串或供應商回應。
- 設定錯誤：補上錯誤列出的變數，不略過檢查。
- 資料庫連線失敗：核對私有網址、服務是否在同一環境、`DATABASE_SSL`。不要公開資料庫來繞過。
- 系統 AI 失敗：核對金鑰、模型權限、額度與對外連線。手動記帳不受影響。
- 自備金鑰全部要求重新輸入：檢查 `AI_CREDENTIAL_ENCRYPTION_KEY` 是否被改掉。遺失原值時無法還原，只能請使用者重新填寫。
- 退回舊版：可重新部署前一個正常版本，但資料庫 migration 不會跟著退回。013 之後新增的來源與金鑰資料，舊版程式不認得。
- 證交所行情連線失敗時顯示標明來源的教育快照，不當成即時行情。

實際驗證紀錄見 [測試與證據](testing-and-evidence.md)。

## 8. 隔離還原與刪除帳號對帳

以下只適用於日後啟用備份並進行還原時；本輪不建立定期備份，也不執行還原。011 會將帳號刪除時的 SHA-256 ID 雜湊與時間保存在最小 journal，與帳號刪除同一 transaction。沒有 Email、密碼或帳務；journal 不隨 account cascade 消失。此機制只涵蓋套用 011 後的刪除，歷史刪除需營運者另外確認。

1. 備份／journal 放入加密、限制存取的受控儲存，備份保留天數需與實際設定一致。還原前另從目前 live DB 匯出最新 journal，不能只用舊備份內的 journal。
2. 在隔離且尚未接流量的資料庫還原，採用不同資料庫名稱，例如 `futuremint_restore`；套用最新 migrations。保留原 DB／volume。
3. 使用 API 已編譯的工具；環境值只放維運機器 secret，不貼在 shell 歷史／文件。`DATABASE_URL` 指向目前來源、`RESTORE_DATABASE_URL` 指向隔離還原 DB；僅允許 PostgreSQL URL，query options 只支援 `sslmode`，不得用 query 改 host／database。

```bash
node dist/scripts/reconcileRestoredAccounts.js export /protected/latest.deletion-journal.json
node dist/scripts/reconcileRestoredAccounts.js preview /protected/latest.deletion-journal.json
# 由營運者確認還原 DB 無應用流量後，在該維運環境設定：
# RESTORE_RECONCILIATION_MAINTENANCE=true
node dist/scripts/reconcileRestoredAccounts.js apply /protected/latest.deletion-journal.json
```

`export` 建立權限 0600 的新檔、不覆蓋既有檔；`preview` 只計數；`apply` 在 transaction 中移除對應帳號及其 cascade 資料、保存 journal，重跑不新增刪除。工具拒絕來源與還原 DB 同名，即使不同 host／credentials／URL 別名也拒絕；maintenance 旗標仍需人員確認隔離狀態。

4. 驗收已刪帳號無法登入、其帳務／sessions 不存在、未刪帳號及家庭摘要正常，再依既有核准流程切換資源。重新開放前，停止舊環境寫入並再匯出／對帳最終 journal，避免對帳後的新刪除遺失。
5. 最小 journal 需保留到所有早於刪除時間的備份及副本都已銷毀；在此前不可清空。排程、異地整合、備份到期銷毀及 production 還原演練尚未執行。
