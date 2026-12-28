# 部署

## 1. 環境一覽

| 環境 | 用途 | 狀態 |
|---|---|---|
| 本機 | 開發與測試。根目錄 `compose.yaml` 啟動 `postgres`、`api`、`web` 三個容器，只供整合驗證，不是正式入口 | 可用 |
| Railway（Singapore） | 正式環境 | API 與資料庫已部署，2026-12-28 以合成帳號驗收，見 2.5。網址 `https://futuremint-ai-api-production.up.railway.app` |
| Coolify（自架） | 舊版 API 與資料庫 | 仍執行舊版，API 自動部署已關閉。舊資料不搬到 Railway，停用需另外授權。見第 11 節 |
| App Store、Google Play | App 發行 | 尚未送審。1.0.0（2）已由學生的 Apple 開發者帳號簽章並上傳 TestFlight 內部測試，商店資料已填寫，Android 尚未打包 |

部署單位只有兩個：

- **API**：`backend/Dockerfile`，預設 port 3000，Railway 由平台指定 `PORT`，健康檢查 `GET /api/health`，對外路徑 `/api/*`、`/privacy`、`/support`、`/account/*`、`/public.css`、`/account-actions.js`、`/app-icon.png`。
- **PostgreSQL**：只供 API 由私有網路連線，不公開。正式環境是 18，本機 Compose 與 CI 是 17。

測試用 Web（`app/Dockerfile`）不在正式環境建立。平台只讀 GitHub 上的 commit，未推送的修改不會部署；API 部署成功也不代表 App 已發布。

## 2. Railway：設定與驗收

本節是正式環境目前的設定，也是重建時的步驟。

### 2.1 GitHub 來源

1. 由 GitHub 組織 `Sutdents-Project-Hub` 的擁有者到 [Railway GitHub App](https://github.com/apps/railway-app) 按 Install 或 Configure，授權範圍要包含 `FutureMint_AI`。不是擁有者時，GitHub 會送出申請，要等擁有者核准。
2. Railway 專案至少有一位成員，在自己的 Railway 帳號連結 GitHub，且該 GitHub 帳號對此 repository 有貢獻者權限。
3. 在專案新增服務，選 GitHub Repo → `FutureMint_AI`，然後依下表設定。

| 欄位 | 值 |
|---|---|
| 服務名稱 | `futuremint-ai-api` |
| Root Directory | `/backend` |
| Branch | `main` |
| Wait for CI | 開啟，測試沒過就不自動部署 |
| Region | Southeast Asia（Singapore），`asia-southeast1-eqsg3a` |
| Healthcheck Path | `/api/health` |
| Watch Paths | `/backend/**`，只改 App 時不重建後端 |

CI 含 iOS 建置，GitHub 沒有 macOS 主機可用時該工作會被取消，整次 CI 就不算通過。這時先確認其他工作都通過，再重跑該工作，或在 Railway 手動部署最新的 commit。

依據：[GitHub 自動部署](https://docs.railway.com/deployments/github-autodeploys)、[Monorepo](https://docs.railway.com/deployments/monorepo)、[地區](https://docs.railway.com/deployments/regions)、[健康檢查](https://docs.railway.com/deployments/healthchecks)。

### 2.2 資料庫

1. 用 Railway 的 PostgreSQL 範本建立。**先選 Singapore 再寫入資料**，日後搬地區會停機。服務與硬碟（Volume）的地區分開設定，兩者都要確認。
2. 不開啟 Public Access。API 的 `DATABASE_URL` 填私有網址參照 `${{Postgres.DATABASE_URL}}`（`Postgres` 換成實際服務名稱），不得使用 `DATABASE_PUBLIC_URL`。
3. 填 `DATABASE_SSL=false`。同環境私有網路已由 [WireGuard 加密](https://docs.railway.com/networking/private-networking)；平台資料庫憑證是自簽的，開啟驗證反而無法連線。不得改用公開網址並略過憑證檢查。
4. 不開啟資料庫備份，見第 8 節。

### 2.3 變數

以 [backend/.env.railway.example](../backend/.env.railway.example) 為範本，在 Railway 的 Variables 填值。範本只含名稱與安全預設，機密只填在平台。變數的完整說明見第 4 節。

缺少下列任一項，正式環境會拒絕啟動：

- `DATABASE_URL`、`SUPPORT_EMAIL`。
- `SERVICE_OPERATOR`（範本已填 `FutureMint AI 團隊`）與 `DATA_REGION`（範本為 `新加坡 Singapore（Railway）`，地區不同時要改）。
- 公開網址：先在 Railway 產生網域，平台會提供 `RAILWAY_PUBLIC_DOMAIN`；使用自己的網域時改填 `PUBLIC_BASE_URL`。
- `PRIVACY_POLICY_REVIEWED=true`。依 2.4 讀過公開頁面後才設定。

`CLIENT_IP_HEADER=x-real-ip`（範本已有）不影響啟動，但缺少時所有使用者會共用同一個限流。

下列兩項不影響啟動，但缺少時對應功能停用：

- `OPENAI_API_KEY`：系統 AI 回「尚未設定」。此變數已[封存](https://docs.railway.com/variables#sealed-variables)，專案成員與 API 都讀不到原值；更換時直接填新值再部署。
- `AI_CREDENTIAL_ENCRYPTION_KEY`：自備金鑰與 ChatGPT 連結停用。以 `openssl rand -base64 32` 產生後填入 Railway。輪替時要讀出舊值，所以不封存。遺失就無法解密已保存的金鑰，可在密碼管理工具等受控的加密位置保留一份，不留明文副本。

`PORT` 與 `RAILWAY_PUBLIC_DOMAIN` 由 Railway 提供，不要手動設定。

### 2.4 部署、健康檢查與網域

1. **先審閱公開頁面。** 正式環境要 `PRIVACY_POLICY_REVIEWED=true` 才能啟動，所以審閱在本機完成：`NODE_ENV` 不設 `production`，使用 `DATA_PROVIDER=memory`，填入準備公開的營運者、信箱、地區與網址，並暫時設 `PRIVACY_POLICY_REVIEWED=true`（未設時兩頁只回 503），再讀 `/privacy` 與 `/support` 的中英文內容。要看到與正式環境相同的 AI 說明，還要設 `AI_PROVIDER=openai`、相同的 `AI_BYOK_PROVIDERS`，以及一把臨時產生的 `AI_CREDENTIAL_ENCRYPTION_KEY`；不需要 `OPENAI_API_KEY`。
2. 決定網址。綁定自己的網域時，把 `PUBLIC_BASE_URL` 設成該 HTTPS origin（不帶路徑、port 與尾端 `/`）。它也是 CORS 預設允許的來源，以及信件連結與 App 設定使用的網址。
3. 內容確認後，在 Railway 填齊變數並部署。部署紀錄依序出現：設定檢查通過、migration 001–014 套用、開始監聽。設定有誤時，只會列出變數名稱後結束。
4. `GET /api/health` 回 200 並含 `status`、`version`、`mode`、`aiProvider`、`dataProvider`、`requestId`；資料庫不通時回 503。

目前使用 Railway 產生的網址，憑證由平台管理。自訂網域尚未設定；日後更換時，App 的正式設定也要改並重新打包。

### 2.5 驗收順序

1. `/api/health` 為 200，`/privacy` 與 `/support` 兩種語言都正常（`?lang=zh-Hant`、`?lang=en`）。
2. `/api/service-policy` 的 `data` 中，`ai.provider` 是 `openai`、`ai.reviewed` 是 `true`、`guardianConsentMethod` 是 `in-app`。
3. 用兩個不同網路各自連續請求，確認限流分開計算，且偽造的 `X-Real-IP` 被平台覆寫。
4. 用合成帳號走完：註冊、年齡聲明、個人設定、記一筆、重新部署後資料仍在、匯出、刪除帳號。另用 15–17 歲的合成帳號走一次 App 內監護人聲明與撤回。
5. 用合成文字試系統 AI；再用 18 歲以上的合成帳號試自備金鑰的驗證、切換、重新同意與移除。
6. 最後才把 API 網址寫進 App 的正式設定並打包（第 7 節）。

2026-12-28 已完成第 1、2、4、5 項。第 3 項已確認偽造的 `X-Real-IP` 無效，且平台紀錄的來源是實際 IP；第二個網路尚未實測。第 6 項的 iPhone 版已打包並進入 TestFlight 內部測試，真機操作待驗收，Android 尚未打包。結果見[測試與驗收](testing.md)。

## 3. AI 供應商

- 系統預設是 OpenAI 官方 API，模型 `gpt-6-luna`，程式固定 `store:false`。
- 已聲明 18 歲以上並符合服務資格的使用者，可改用自己的 OpenAI、Claude、Gemini 或 Grok 金鑰，費用由該帳戶支付。15–17 歲固定使用系統預設。
- 系統 AI 是上架慶祝禮，每個帳號從註冊起可用 30 天。要延長或縮短就改 `AI_GIFT_DAYS`，部署後所有帳號一起重算；`0` 為不限期。15–17 歲沒有其他 AI 來源，要讓他們繼續使用就要延長。
- 18 歲以上的使用者也可連結自己的 ChatGPT 方案。預設關閉，要等 OpenAI 核准，並重新打包 App 才會出現。申請與開通步驟見 [外部整合](integrations.md#chatgpt-方案)。
- 切換來源、模型、資料說明或隱私版本後，舊的 AI 同意失效，使用者要重新同意。失敗時不會自動換成別家，也不會改用系統金鑰。
- 供應商的模型、資料說明與來源在 [providerPolicies.ts](../backend/src/config/providerPolicies.ts)，說明見 [外部整合](integrations.md)。

**Gemini 維持關閉。** Google 的 [Gemini API 條款](https://aistudio.google.com/docs/terms)要求使用者年滿 18 歲，也限制用於以未滿 18 歲者為對象或可能由他們使用的應用。FutureMint 服務 15 歲以上學生，即使只讓成年人填金鑰仍可能不符，因此 `AI_BYOK_PROVIDERS` 維持 `openai,anthropic,xai`。取得 Google 書面確認後，才把 `gemini` 加進該變數。

## 4. 環境變數

常用變數的範本見 [backend/.env.example](../backend/.env.example)；程式在 `backend/src/config/`。設定錯誤時列出變數名稱並停止，不會略過。

### 必填（正式環境）

| 變數 | 值 |
|---|---|
| `NODE_ENV` | `production` |
| `DATA_PROVIDER` | `postgres` |
| `DATABASE_URL` | PostgreSQL 連線網址（機密） |
| `SERVICE_OPERATOR` | 公開的營運者名稱 |
| `SUPPORT_EMAIL` | 有人收信的客服信箱。網域不得是 `.invalid`、`.example`、`.test` 等保留網域 |
| `DATA_REGION` | 實際資料所在地區 |
| `PRIVACY_POLICY_REVIEWED` | 營運者讀過公開政策後設 `true` |
| `PUBLIC_BASE_URL` 或 `RAILWAY_PUBLIC_DOMAIN` | API 的公開 HTTPS origin；至少要有其一，否則 CORS 沒有可用的來源而啟動失敗 |

### 選填

| 變數 | 預設與範圍 |
|---|---|
| `HOST`、`PORT` | `0.0.0.0`、`3000`（1–65535） |
| `AI_PROVIDER` | `openai`。另一個有效值 `demo` 只供本機與測試，正式環境不接受 |
| `OPENAI_API_KEY` | 無。未填時系統 AI 停用（機密） |
| `OPENAI_BASE_URL` | 不需要設定；若設定，只接受 OpenAI 官方網址 |
| `AI_CREDENTIAL_ENCRYPTION_KEY`、`AI_CREDENTIAL_ENCRYPTION_KEY_PREVIOUS` | 無。32 位元組的 base64；未填時自備金鑰停用（機密）。換新方式見 [安全與隱私](security-and-privacy.md) |
| `DATABASE_SSL`、`DATABASE_SSL_CA` | `false`。外部 TLS 資料庫設 `true`，可附 PEM 根憑證；沒有關閉憑證驗證的選項 |
| `DATABASE_POOL_MAX` | `10`（1–100） |
| `OPENAI_MODEL` | `gpt-6-luna`，必須在程式的允許清單內 |
| `OPENAI_DATA_RECIPIENTS`、`OPENAI_DATA_TERMS_DISCLOSURE`、`OPENAI_DATA_TERMS_REVIEWED` | 覆寫系統 OpenAI 的公開說明。覆寫後須另設 `OPENAI_DATA_TERMS_REVIEWED=true` |
| `AI_GIFT_DAYS` | `30`（0–3650），系統 AI 從註冊起可用的天數；`0` 為不限期 |
| `CHATGPT_OAUTH_CLIENT_ID` | 無。OpenAI 核發後才填；未填時 ChatGPT 連結停用。啟用時須有 `AI_CREDENTIAL_ENCRYPTION_KEY` 與公開網址 |
| `CHATGPT_OAUTH_CLIENT_SECRET` | 無。OpenAI 有提供 secret 時才填（機密） |
| `APP_LINK_APPLE_APP_IDS`、`APP_LINK_ANDROID_PACKAGE`、`APP_LINK_ANDROID_CERT_SHA256` | 無。ChatGPT 登入後回到 App 所需的識別資料，啟用時 iOS 與 Android 至少填一組 |
| `AI_BYOK_PROVIDERS` | 未設為 `openai,anthropic,xai`；`gemini` 要明確加入；空值或 `none` 全關 |
| `AI_BYOK_DAILY_USER_LIMIT` | `200`（1–10000），自備金鑰與 ChatGPT 方案每人每日上限 |
| `AI_DAILY_USER_LIMIT`、`AI_DAILY_GLOBAL_LIMIT` | `30`（1–10000）、`300`（1–1000000），系統 AI，以台北日期計算 |
| `AI_MAX_CONCURRENCY` | `5`（1–100） |
| `AI_OPERATION_TIMEOUT_MS`、`AI_MAX_OUTPUT_TOKENS` | `12000`（1000–15000）、`2048`（256–4096） |
| `ALLOWED_ORIGINS` | 未填用 API 自己的 origin。只有啟用測試 Web 時才加入它的完整 HTTPS origin，不用 `*` |
| `CLIENT_IP_HEADER`、`TRUSTED_PROXY_CIDRS` | 擇一，同時設會啟動失敗。見 [安全與隱私](security-and-privacy.md) |
| `MAIL_PROVIDER`、`SMTP_*` | `disabled`。見第 5 節 |
| `PRIVACY_POLICY_VERSION` | `2026-12-28-gift-v4`，內建值 |
| `MINIMUM_AGE` | `15`，正式環境不可更改 |
| `BACKUP_RETENTION_DAYS` | `0`（0–3650）。只影響隱私頁的備份說明，不會建立或刪除備份 |
| `MINOR_CONSENT_DISCLOSURE`、`AI_DATA_TERMS_DISCLOSURE` | 內建說明；設定後會附加在隱私頁 |

`ALLOW_DEMO_SEED` 不要在正式環境設定。`RESTORE_DATABASE_URL` 與 `RESTORE_RECONCILIATION_MAINTENANCE` 只在第 8 節的維運機器上臨時使用。

### 機密

只放平台的 runtime 變數，不當作 build 參數，也不寫進 repository：`DATABASE_URL`、`OPENAI_API_KEY`、`AI_CREDENTIAL_ENCRYPTION_KEY`、`AI_CREDENTIAL_ENCRYPTION_KEY_PREVIOUS`、`CHATGPT_OAUTH_CLIENT_SECRET`、`SMTP_USER`、`SMTP_PASSWORD`。值含 `$` 的變數，在 Coolify 要用 Literal 設定避免插值。

## 5. 郵件（SMTP）

`MAIL_PROVIDER` 未填或 `disabled` 時：

- 不需要 SMTP 憑證，正式環境可啟動。
- 可註冊與登入，不要求 Email 驗證；Email 是未驗證的登入識別，不寫入驗證時間。
- 驗證、忘記密碼與舊式監護人寄信端點回 503 `mail_disabled`。忘記密碼要聯絡客服。
- 15–17 歲的監護人聲明走 App 內流程，不需要 SMTP。

要提供 Email 驗證與已驗證信箱的密碼重設，改為：

```dotenv
MAIL_PROVIDER=smtp
SMTP_HOST=
SMTP_PORT=465
SMTP_USER=
SMTP_PASSWORD=
SMTP_FROM=
```

主機、帳號與憑證由郵件服務提供。port 只接受 465 或 587，強制 TLS。`SMTP_FROM` 是已驗證可寄送的純 Email，網域不得是保留網域。啟用後所有新帳號都要驗證信箱，未驗證帳號只能使用少數端點。實際送達、SPF／DKIM／DMARC 與費用都尚未驗證。

## 6. 公開頁與政策版本

- `/privacy`、`/support` 由 API 提供，不需登入。`PRIVACY_POLICY_REVIEWED=true` 且資料完整時回 200，否則回 503「服務準備中」。
- 語言可用 `?lang=zh-Hant` 或 `?lang=en` 指定，否則依 `Accept-Language`，沒有匹配則用繁體中文。`?theme=dark` 切換深色。
- App 與商店設定使用不帶 query 的網址。Google Play 的刪除帳號網址可用 `PUBLIC_BASE_URL/support#delete-account`。
- 頁首圖示是 `backend/public/app-icon.png`，建置時複製到 `dist/public/`。更新 App 圖示時要同步這個檔案。
- 政策版本改變會使所有人的 AI 同意失效。若既有環境設有 `PRIVACY_POLICY_VERSION` 或 `MINOR_CONSENT_DISCLOSURE` 覆寫，要更新或移除，避免內容與現行流程不符。
- 營運者上線前要讀過兩種語言的頁面，核對營運者、信箱、地區與供應商說明。維護規則見 [安全與隱私](security-and-privacy.md)。

Apple 要求 iOS App 提供隱私權政策網址，並允許各語言使用不同網址。App Privacy 資料標籤要另依實際資料流填寫。見 [App Privacy 設定](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/)、[Review Guidelines 5.1.1](https://developer.apple.com/app-store/review/guidelines/)。商店資料見 [商店上架資料](store-listing.md)。

## 7. App 發布檢查

App 的打包步驟見 [app/README.md](../app/README.md)。與部署有關的順序：

1. API 在 Railway 驗收完成，取得最終網址。
2. 在學生的 Apple 開發者帳號註冊 Bundle ID，把 Team ID 與 Bundle ID 填進被忽略的 `app/ios/Flutter/Signing.local.xcconfig`；公開網址、客服、營運者與正整數的 `APPLE_BUILD_NUMBER` 填進被忽略的 `app/.env.appstore.local`（範本是 `.env.appstore.example`）。值含空白時要加引號，例如 `SERVICE_OPERATOR="FutureMint AI 團隊"`。
3. 執行 `app/tool/build_ios_release.sh` 或 `app/tool/build_android_release.sh`。兩者在建置前都會先執行 `app/tool/check_release_readiness.py`，沒有略過選項。
4. 上傳到 App Store Connect。每次上傳都要把 `APPLE_BUILD_NUMBER` 加 1，`1` 與 `2` 已用過。目前用 Xcode 26.4 建置；Apple 從 2027 年 4 月起只接受 Xcode 27 以上的上傳。App 紀錄建在學生帳號，舊帳號的紀錄沒有發布過版本，無法[轉移](https://developer.apple.com/help/app-store-connect/transfer-an-app/app-transfer-criteria)，不再使用。

### 裝置範圍

App 只提供給手機，畫面固定直式。

| 平台 | 設定 | 結果 |
|---|---|---|
| iPhone | `TARGETED_DEVICE_FAMILY = 1`，`Info.plist` 只列直式 | 只有 iPhone 版 |
| iPad | 沒有 iPad 版 | 可用相容模式開啟手機版畫面，無法完全擋掉。Apple [審查規範 2.4.1](https://developer.apple.com/app-store/review/guidelines/) 希望 iPhone App 在 iPad 上也能執行，送審前要確認能正常開啟 |
| Mac、Vision Pro | App Store Connect「定價與供應狀況」取消供應 | 已關閉 |
| Android | `AndroidManifest.xml` 要求 `android.hardware.telephony`，主畫面鎖定直式 | Google Play 依裝置宣告的硬體篩選，略過沒有行動通訊功能的裝置，手機不必插 SIM 卡。有行動網路的平板仍符合條件，要擋就在 Play Console 裝置目錄排除。[Android 16](https://developer.android.com/about/versions/16/behavior-changes-16) 起，寬度 600dp 以上的螢幕（平板、展開的摺疊機）會忽略直式鎖定 |

`check_release_readiness.py` 只對公開端點發 GET，不登入、不寄信、不呼叫 AI，也不改帳號或業務資料。它檢查：

- 網址是正式 HTTPS，`API_BASE_URL` 以 `/api/` 結尾。
- `/api/health` 為 `ok`、`hosted`、`postgres`。
- `/api/service-policy` 的 `data`：最低年齡 15、臺灣、政策版本 `tw-service-age-15-in-app-v2`、`guardianRequiredUnder18=true`、`guardianConsentMethod=in-app`、`eligibilityRequired=true`、`privacyPolicyVersion` 不為空、註冊開放，且不在沒有寄信服務時要求 Email 驗證。
- 系統 AI 供應商是 `openai`，說明已確認且完整，與 health 一致。
- 兩種語言的隱私與支援頁都是 200，且含營運者與客服信箱。
- Android 另檢查 `ANDROID_BUILD_NUMBER` 與 `android/key.properties`。

通過只代表公開設定正確。以下仍要人工驗收：寄信、監護人身分、密碼復原、重啟後資料、真實 AI 連線與額度、簽章版 App、TestFlight 與真機。

## 8. 備份、隔離還原與刪除對帳

**備份：** 目前決定不開啟，`BACKUP_RETENTION_DAYS` 維持 `0`。資料庫損毀或誤刪時，使用者資料無法復原；使用者可在 App 內自行匯出。日後要開啟時，[Railway Backups](https://docs.railway.com/volumes/backups) 是增量備份，每日備份保留 6 天、每週 27 天、每月 89 天；費用依備份獨有的資料量，按 [Volume 單價](https://docs.railway.com/pricing/plans)計算（2026-12-28 查證為每 GB 每月 US$0.15）。

`BACKUP_RETENTION_DAYS` 要填實際啟用中最長的保留天數（每日加每週為 `27`，全部關閉為 `0`），隱私頁依此顯示。Pro 與 Enterprise 方案以範本建立的資料庫，預設三種排程都開，此時要填 `89` 或先關閉不需要的排程。

**刪除 journal：** 啟用備份後，要定期匯出 journal，加密並存放在資料庫主機以外、限制存取的位置。只在還原前才從線上資料庫匯出並不夠：線上資料庫一旦損毀，備份之後的刪除紀錄就會消失，已刪除的帳號可能隨還原復活。journal 要保留到所有早於刪除時間的備份與副本都已銷毀。migration 011 之前的刪除沒有紀錄，還原更早的備份時要另外查核。

**隔離還原與對帳**（尚未演練）：

1. 在尚未接流量的資料庫還原，套用最新 migration，並保留原資料庫。還原庫的**資料庫名稱**必須與來源不同，例如 `futuremint_restore`；只換主機或帳號會被工具拒絕。
2. 在受控的維運環境執行映像內已編譯的工具。映像以 `node` 使用者執行，要掛載該使用者可寫入、限制存取的目錄；以下以 `/protected` 表示。
3. 設定 `DATABASE_URL`（來源）與 `RESTORE_DATABASE_URL`（還原庫）。兩個網址都不要帶 query；需要 TLS 時改用 `DATABASE_SSL` 與 `DATABASE_SSL_CA`。值不貼在 shell 歷史或文件。
4. 匯出最新 journal、預覽，再套用：

```bash
node dist/scripts/reconcileRestoredAccounts.js export /protected/journal-1.json
node dist/scripts/reconcileRestoredAccounts.js preview /protected/journal-1.json
# 確認還原庫沒有應用流量後，在維運環境設定 RESTORE_RECONCILIATION_MAINTENANCE=true
node dist/scripts/reconcileRestoredAccounts.js apply /protected/journal-1.json
```

`export` 建立權限 0600 的新檔，不覆蓋既有檔；`preview` 只計數；`apply` 在交易中移除對應帳號與其連帶資料，可以重跑。來源資料庫已無法連線時，改用最近一次異地保存的 journal。

5. 驗收已刪帳號無法登入、帳務與工作階段不存在，未刪帳號與家庭摘要正常。
6. 切換前停止舊環境寫入，以**新檔名**再匯出一次並重新對帳。沒有最後一次對帳的證據就不切換。

## 9. 退版

- 可以重新部署前一個正常版本，但資料庫 migration 不會退回。013、014 新增的來源值、金鑰與 ChatGPT 憑證，舊版程式不認得。退版前先確認舊版與目前資料庫相容，不相容就修正後往前發布。
- 退到 migration 014 之前的版本時，選用 ChatGPT 的帳號會被舊版當成使用系統 AI，而且沒有贈送期限。已有人連結時，先清空 `CHATGPT_OAUTH_CLIENT_ID` 停止新連結，再刪除 `user_ai_credentials` 中 `provider='chatgpt'` 的資料，並把這些人的 AI 來源改回系統，才可退版。
- 要長期關閉 ChatGPT 連結時，清空 `CHATGPT_OAUTH_CLIENT_ID` 只會停用功能，不會刪除已存的憑證。`DELETE /api/ai/chatgpt` 仍可移除本人資料，但停用後無法代為向 OpenAI 撤銷，請先公告使用者中斷連結。
- 不退回仍依賴明文家庭邀請碼的舊版 API（migration 006 之前）。
- 退版不是資料還原。沒有可用備份時，不能宣稱能還原資料。新環境恢復寫入後，不要再把升級前的副本還原回去，否則會遺失之後的資料。
- 正式資料與憑證不下載到個人電腦。
- 已簽出的 App 不會因 API 部署而更新。

## 10. 故障處理

| 現象 | 處理 |
|---|---|
| 啟動時列出變數名稱 | 補上或修正該變數，不略過設定檢查 |
| 資料庫連線失敗 | 核對私有網址、服務是否在同一環境、`DATABASE_SSL`。不要公開資料庫來繞過 |
| 系統 AI 失敗 | 核對金鑰、模型權限、額度與對外連線。手動記帳不受影響 |
| 使用者反映 AI 突然不能用 | 先看是否過了贈送期限。要延長就調高 `AI_GIFT_DAYS` 並部署 |
| 自備金鑰全部要求重新輸入 | 檢查 `AI_CREDENTIAL_ENCRYPTION_KEY` 是否被改。原值遺失就無法還原，只能請使用者重填 |
| 所有使用者共用同一個限流 | 來源 IP 設定錯誤，重新實測第 2.5 節第 3 項 |
| 證交所連線失敗 | App 顯示標明來源的降級快照，不需處理 |
| 日誌出現敏感內容 | 日誌不得含 Authorization、密碼、金鑰、記帳原文、連線字串或供應商回應；發現時先限制存取並修正，再依 [安全與隱私](security-and-privacy.md) 處理外洩 |

## 11. 舊環境（Coolify）

保留到 Railway 驗收完成。停用、刪除或搬移都需要另外授權。

- 設定範本是 [backend/.env.coolify.example](../backend/.env.coolify.example)。所有變數只開 Runtime，不開 Buildtime。若 `AI_PROVIDER` 仍是舊值，新版程式會在設定檢查階段停止，要改成 `openai`。殘留的 `LIANGJIE_*` 變數不會被讀取，應一併移除。
- 來源 IP：設 `TRUSTED_PROXY_CIDRS` 為實際反向代理的 IP 或最小 CIDR，不可信任全部網段，也不要設 `CLIENT_IP_HEADER`。與 Railway 相反。
- 後台的健康檢查會在容器內執行 `curl`，所以 `backend/Dockerfile` 要保留 curl，不可移除。
- 測試 Web 維持停止，並關閉 Auto Deploy。只停止容器仍可能被下一次推送重新啟動。
- API 的 Auto Deploy 已關閉。若重新開啟，推送 `main` 會建置新版；`AI_PROVIDER` 仍是舊值時，新容器會在設定檢查階段停止，由舊容器繼續服務。
- **PostgreSQL 使用只存在主機上的本機映像**：`postgres:17.11-futuremint-security-20261029`，由 `postgres:17.11-futuremint-base-20261029` 建立。這個 tag 不在公開 registry，後台對資料庫的 start 與 restart 會強制 pull，因此**不可從後台直接啟動或重啟**。兩個映像都要保留。升級前留下的舊 PostgreSQL 容器不要啟動，避免兩個資料庫程序使用同一份資料。維運時先核對現機的映像、資料卷與資料庫身分，再沿用已保存、設有 `pull_policy: never` 的 Compose 受控啟動。異機重建需要另行取得原材料並重新驗證，不保證能從公開 registry 重建。
