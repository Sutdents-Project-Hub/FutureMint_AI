# AGENTS.md

## 適用範圍與優先順序

- 本檔適用於整個 `FutureMint AI` repository；子目錄若有更具體的 `AGENTS.md`，只在該範圍內補充本檔。
- 依序遵守使用者當次指示、本檔、根目錄 `README.md`、`docs/` 與元件 README；內容衝突時先停止並確認。
- 目前階段：正式產品準備，尚未公開上線。新正式環境為 Railway（Singapore），API 與 PostgreSQL 已部署並以合成帳號驗收，iPhone 版已用學生的 Apple 開發者帳號打包並進入 TestFlight 內部測試，尚未送審；舊版仍在 Coolify 執行且自動部署已關閉，舊資料不搬移，停用需另外授權。
- Git repository 名稱：`FutureMint_AI`。全新專案的初始 branch 為 `main`。
- Project slug：`futuremint-ai`。
- 本機 Docker Compose project：`futuremint_ai`；主要 `compose.yaml` 必須明確設定頂層 `name: futuremint_ai`。
- Railway project：`futuremint-ai`，API service `futuremint-ai-api`；既有 Coolify project：`futuremint-ai`，services：`futuremint-ai-web`、`futuremint-ai-api`、`futuremint-ai-postgres`。
- Compose services 使用 `web`、`api`、`postgres`，不設定 `container_name`；容器名稱由 Compose project 與 service role 產生。
- 根目錄 `compose.yaml` 只供本機三容器整合驗證；正式環境使用 `backend/Dockerfile` 的 API 與平台受管 PostgreSQL；`app/Dockerfile` 的 Web 僅供選用測試，不得把本機 Compose 當正式入口。
- 產品型態：`hybrid`。
- Bootstrap 模式：`executable`；Flutter 與 Fastify API 均需以 manifest、lockfile、Dockerfile 與實際品質指令維持此狀態。

### 已確認功能領域

- 自然語言與手動記帳：收入、支出與訂閱事件，確認後才保存。
- 預算回饋、收支分析、訂閱追蹤、續訂提醒與換方案試算。
- 依個人摘要選題的金融微課程，正文來自受控教材。
- 教育性儲蓄與複利情境、虛擬投資練習。
- 家庭摘要分享。
- 系統預設 AI（註冊起 30 天的上架慶祝禮），以及成年使用者自備的 AI 金鑰或 ChatGPT 方案。

### 專案限制

- 訪客模式與 `demo` 供應商要能離線、可重複地驗證主流程；正式產品的帳號、安全與發布準備同步完成。
- 不串接支付、銀行、電子發票、證券交易或真實未成年人金融服務。
- 開發、測試與展示只使用合成資料，或取得同意且完成去識別的資料。
- 技術、操作與部署證據必須能由學生團隊自行維護及說明。

### 假設與未決事項

- 主 Persona 是開始管理零用錢與數位消費的中學生；正式服務採臺灣 15+，15–17 歲由家長或法定代理人在 App 內勾選聲明並確認。這不是身分驗證；服務資格、家庭摘要分享與 AI 授權各自獨立，正式未成年人營運條件仍待查核。
- 正式目標為 iPhone 與 Android 手機，只支援直式，不提供平板、Mac 與 Vision Pro 版；Web 僅供測試。Android 尚未簽章打包。正式 domain、Email 驗證與重設信的 SMTP 實際送達仍待確認；監護人同意可由 App 內完成。已決定不建立定期資料庫備份。
- Gemini 自備金鑰因 Google 條款的年齡限制維持關閉。ChatGPT 方案連結須由 OpenAI 核發 client ID（目前為候補制），取得前維持關閉，不得改用開源工具的共用 client ID。青少年可用性測試的同意／去識別方式尚待團隊定案。

## 專案事實與邊界

青少年 AI 金錢決策教練，將主動輸入的收入、支出與訂閱轉為預算回饋、個人化金融微課程與教育性複利預覽。

- 已確認 executable components：`app/` 是 Flutter Android／iOS／Web Client；`backend/` 是 Fastify TypeScript／Node.js 26 LTS 後端。
- `design/` 是沒有 runtime、manifest 或部署生命週期的設計支援資產；`docs/` 是產品、架構、安全、測試與部署依據，`docs/archive/` 只保存歷史資料、不作為現況依據。兩者不冒充 executable component。
- 專案結構採公司慣例的固定 component roots：`app/`、`backend/`、`design/` 與 `docs/`；`app/`、`backend/` 本身就是 framework root，manifest 直接位於 component 根目錄，不得再建立 project-name 或 framework-name wrapper。
- Flutter、Fastify、Node.js 26 LTS 與 npm 是已實作且可驗證的技術選型；除非另行核准遷移，不為了套用公司新專案基線而更換框架、runtime 或 package manager。
- API 與 PostgreSQL 為獨立部署單位；Flutter Web 為可停用的測試入口。AI 僅由 API 呼叫：系統預設 OpenAI；已聲明 18 歲以上的使用者可改用自己的 OpenAI、Claude、Gemini、Grok 金鑰或 ChatGPT 方案，加密保存於後端，15–17 歲固定使用系統預設，不自動切換。系統 AI 的期限由 `AI_GIFT_DAYS` 決定，到期後停用而不改用別的來源。供應商／模型／公開條款變更須重新授權；未驗收的 DNS、資料庫、SMTP、備份與外部 AI 連線不得描述成已完成。
- Repository 與專案根目錄名稱維持 `FutureMint_AI`；Coolify resources 與新技術識別優先使用 `futuremint-ai` 或平台既有命名慣例。
- 新 component id、路徑與一般文件名使用能表達責任的 lowercase kebab-case；固定角色優先使用 `app`、`web`、`cms`、`backend`、`packages`、`design` 與 `docs`。
- 保留現有且可工作的框架慣例；新增 executable component 時直接建立在對應固定 root，不新增無必要的分類包層。
- 不建立未使用的 component root 或部署資源；若需求確實需要非標準結構，必須在 `docs/architecture.md` 記錄理由、影響與核准狀態。
- 不把不同執行環境、依賴或部署生命週期硬塞進同一元件；需要共用程式碼時，先確認至少有兩個真實使用者。
- Flutter／Web 不得直接持有任何 AI provider API key 或 PostgreSQL connection string；模型與資料存取一律經 Fastify API。AI 回覆必須經 schema／範圍驗證，金額、期限與複利使用確定性程式計算。
- Flutter UI 以 `design/futuremint-ai/MASTER.md` 為共用視覺、響應式與可及性依據；實作與規範衝突時先確認需求並同步兩邊，不靜默漂移。

## 工作方式

- 修改前先讀根 README、相關文件、manifest、設定與實際程式碼；不得只依資料夾名稱猜測。
- 小型文案或單點修正可直接處理；一般功能先說明假設、範圍與驗證；登入、權限、個資、資料庫、刪除、AI 外部服務、部署或跨元件變更先提出計畫與成功標準。
- 只做完成任務所需的最小一致修改；不要混入無關重構、格式化、重新命名、移檔或依賴升級。
- 發現不在範圍內的問題時記錄並回報，不要順手修。
- 以可觀察結果驗證：優先執行現有的 lint、typecheck、test、build 或實際操作；無法執行時明確回報原因與剩餘風險。
- 不得聲稱未實際執行的測試、部署、外部操作或人工驗收已完成。

## 變更分類與文件同步

- 工作中新增或發現功能、需求、流程、既有行為變更、缺陷、測試結果或實作事實時，先分類為釐清、缺陷修正、已核准範圍調整、範圍變更或新能力。
- 使用者當次明確要求即代表目前敘述方向已獲核准；一般範圍內實作與文件同步不需額外等待批准。只有結果會實質改變架構、權限／安全、保存資料、破壞性行為、外部服務／成本／授權、production／部署、產品驗收或其他明示關卡時才停止確認。
- 實作前辨識受影響的權威文件，完成前在同一任務同步；文件同步是完成條件，不是之後再補的工作。
- 產品定位、功能範圍、行為與驗收更新 `docs/product-spec.md`；使用者或維運看得到的變化記入 `CHANGELOG.md`。
- 元件邊界、API、資料、安全或外部整合更新 `docs/architecture.md`、`docs/data-and-storage.md`、`docs/security-and-privacy.md`、`docs/integrations.md` 及受影響的 `app/README.md`／`backend/README.md`。
- 啟動、指令、環境變數、Compose、部署、rollback 或 hosting resource 改變時，更新根 `README.md`、元件 README、`.env.example` 與 `docs/deployment.md` 中實際受影響的文件。
- 測試範圍、結果或限制改變時更新 `docs/testing.md`；商店文案、權限或問卷依據改變時更新 `docs/store-listing.md`；開發環境或協作流程改變時更新 `docs/development-guide.md`。視覺規範或 UI 行為改變時同步 `design/README.md`、`design/futuremint-ai/MASTER.md` 與對應 Client 實作／測試。
- 文件只寫現況，直接改寫受影響的段落，不在文末追加日期紀錄；過程留在 commit 與 `CHANGELOG.md`。同一規則只在一份文件完整說明，其他地方用連結。
- 優先更新既有權威文件，不為了形式新增空 Markdown；不把規劃、假設或未執行結果寫成已實作或已驗證。
- Repository 是公開的，文件不得出現真實信箱、人名、開發者團隊或商店紀錄編號、主機 IP、內部主機名稱與平台資源 ID。
- 完成回報列出變更分類與同步文件；若沒有文件需要變更，說明文件仍與實作一致的具體理由。

## README 與文件同步

- `README.md` 是專案入口，內容只記錄已確認的目標、功能、結構、技術、啟動、測試、環境變數名稱、部署狀態與文件連結。
- 未驗證的指令、port、URL、帳號、部署值或 healthcheck 必須標示為尚未驗證，不得猜測。
- 功能、架構、依賴、指令、環境變數、資料、部署或限制改變時，同步更新根 README、相關元件 README 與 `docs/`。
- 元件邊界改變時同步更新 `docs/architecture.md`；個資、資料庫、AI 或外部 API 改變時同步更新 `docs/security-and-privacy.md`、`docs/data-and-storage.md` 與 `docs/integrations.md`。
- 測試數量、建置結果或平台限制改變時同步更新 `docs/testing.md`；設計規範改變時同步 `design/README.md`、`MASTER.md` 與 Client `lib/design/`。

## 資料、秘密與授權

- 真實 API key、token、secret、password、private key、cookie、憑證、Webhook URL、production `.env`、個資與未公開資料不得寫入程式、文件、log、commit 或範例。
- `.env.example` 只保留變數名稱與安全 placeholder；前端或 App 可見的設定不得被當成秘密，敏感操作必須由可信任後端或平台執行。
- `backend/.env.example` 是安全的變數名稱索引；本機實際值放在已忽略的 `.env`，部署值放平台的 runtime 環境變數。`DATABASE_URL`、`OPENAI_API_KEY`、`AI_CREDENTIAL_ENCRYPTION_KEY` 等秘密只能設為 runtime secret，不得設成前端 build argument 或寫入 repository。
- 合約、協議、報價、法務／商業文件、客戶或學生個資預設不提交；若確實需要公開，先逐檔確認內容與授權。
- 使用資料集、模型、圖片、字型、套件或程式碼前確認來源與授權；README 記錄必要 attribution，不自行選擇 LICENSE。

## Git、Commit 與 Pull Request

- 維護者及代表維護者工作的代理直接在 `main` 開發、提交與推送，不建立或使用工作分支，也不建立 Pull Request。GitHub 只允許維護者帳號推送 `main`；其他成員及代表他們工作的代理依 `docs/development-guide.md` 用分支與 Pull Request。
- 每次 commit 或 push 前，先執行 `git status --short --branch`、`git branch --show-current` 與 `git remote -v`，確認目前位於 `main`、工作樹狀態、變更範圍及 remote。
- 只有使用者明確要求時才可 commit 或 push；這些授權不包含 release 或部署。
- 若目前不在 `main`，先確認切回 `main` 不會丟失或覆蓋變更；有未提交或不明變更時停止並整理清楚。
- 若遠端要求 PR、review 或其他檢查，或拒絕直接更新，遵守遠端限制並回報，不得 force-push 或以 bypass 繞過保護。
- commit 採 Conventional Commits：`<type>(<scope>): <繁體中文描述>`；`type`／`scope` 維持英文，Commit subject 描述與 Commit body 預設使用繁體中文，一次提交只包含一個可理解、可回滾的目的。
- 建議類型：`feat`、`fix`、`docs`、`chore`、`refactor`、`test`、`build`、`ci`、`style`、`perf`、`revert`。
- 提交前必須檢查 staged、unstaged、untracked 與 diff，排除秘密、`.env`、憑證、個資、內部文件、合約、報價與其他不應提交內容。
- 只 stage 明確路徑，不使用 `git add .`。發現敏感內容時不得 commit 或 push；疑似外洩的憑證需提醒輪替。不確定檔案性質時先詢問。

## 部署與交接

- 部署不是初始化的一部分；未經明確要求，不建立 Railway／Coolify／雲端資源、資料庫、DNS、bucket、secret、release 或 production 連線。
- 有 `docs/deployment.md` 時以其為部署依據；設定尚未驗證時保持「尚未驗證」，不得複製其他專案的 port、domain、Docker 或 healthcheck。
- 若新增可獨立部署 component，先為它建立自己的 Dockerfile Resource 契約（base directory、port、healthcheck、公開路由、runtime／build variables、backup 與 rollback），而不是加入 production Compose。
- 交接給學生前，確認 README 能說明目前能做什麼、如何啟動與驗證、已知限制、環境變數來源、部署狀態及下一步。

## 完成回報

- 回報變更分類、變更檔案、行為差異、實際執行的驗證與結果、同步文件、未驗證事項、剩餘風險及需要人工決定的項目；若沒有文件變更，說明理由。

## 部署契約

- 正式只啟動 API／PostgreSQL；測試 Web 停止並關閉其 Auto Deploy，原生 App 不依賴 Web。不得以 API deploy 冒充商店發布。
- `MAIL_PROVIDER` 未填或 `disabled` 可啟動 production、註冊及登入，不要求 Email 驗證；信箱只作未驗證登入識別、不改寫 emailVerifiedAt。新的驗證／重設／監護人寄信停用；符合新政策的 15–17 歲帳號可由本人登入後交由家長或法定代理人在 App 內勾選聲明，不以此證明身分。SMTP 啟用後要求信箱驗證，寄信重設只使用已驗證信箱；不依未驗證 Email 處理帳號復原。舊 email guardian token 流程仍存在，受服務政策版本與資格 revision 限制。
- `BACKUP_RETENTION_DAYS` 預設 `0`，表示不建立定期資料庫備份；不刪 volume、既有備份或最小刪除 journal。
- 公開說明的內建預設在 `backend/src/config/publicConfig.ts`；真實營運者、客服、API origin、資料地區與政策確認仍需設定。
- 供應商公開說明維護於 `backend/src/config/providerPolicies.ts`，附官方來源與查證日期；系統 OpenAI 可用 `OPENAI_DATA_*` 覆寫；缺少／未確認時只停用外部 AI，API 手動功能仍可啟動。不得虛構上游、保存或訓練承諾。
