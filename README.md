# FutureMint AI

青少年的 AI 金錢決策教練，支援 iPhone 與 Android。使用者用繁體中文輸入收入、支出或訂閱，系統整理成可修改的草稿，確認後才保存，再由程式計算預算、訂閱提醒、學習規劃、複利試算與虛擬投資練習。

**目前狀態（2026-12-28）**

- 本機完成產品化改版：全新介面、系統 AI 改用 OpenAI、成年使用者可自備 OpenAI／Claude／Gemini／Grok 金鑰、後端升級 Node.js 26 LTS。
- 新正式環境選定 Railway（Singapore），專案已建立但**尚未部署**；舊版仍在 Coolify 執行，舊資料不搬移。
- App 尚未送審，會改用學生的 Apple 開發者帳號重新打包。
- 實測結果與未驗證項目見[測試證據](docs/testing-and-evidence.md)。

## 命名對照

| 用途 | 名稱 |
|---|---|
| GitHub repository／本機根資料夾 | `FutureMint_AI` |
| Project slug／Railway project／Coolify project | `futuremint-ai` |
| 本機 Docker Compose project | `futuremint_ai` |
| 部署服務 | `futuremint-ai-api`、PostgreSQL；選用測試 `futuremint-ai-web` |

主要 `compose.yaml` 明確設定 `name: futuremint_ai`；Compose services 使用 `web`、`api`、`postgres` 且不設定 `container_name`。

## 現在可以做什麼

- 用繁體中文輸入「今天買珍奶 75」、「打工薪水 1500」或「Netflix 390 四個人分」。
- 查看解析來源（使用中的 AI 或示範模式），修正金額／項目／分類／需要或想要後再確認保存。
- 在紀錄頁編輯或刪除自己已保存的收入、支出與訂閱；預算與分析會立即重算。
- 用電子郵件與密碼註冊、登入、登出；SMTP 可選擇啟用信箱驗證與密碼重設。15–17 歲帳號由孩子登入後交給家長或法定代理人在 App 內勾選聲明並確認；未啟用 SMTP 也能完成此流程。Email 只在未驗證時作登入識別，不代表家長身分驗證。
- 在第三方 AI 功能啟用前分段查看當前供應商、接收方、資料類別與用途，從詳細資訊查看完整同意版本；可選擇不啟用或日後撤回，未同意時 Client 與 API 都會擋住第三方 AI 請求。
- 已登入帳號可在 App 內輸入目前密碼並二次確認，刪除帳號及其預算、紀錄、課程、虛擬投資與家庭關聯。
- 在「設定 → AI 助理」選擇系統預設的 OpenAI；18 歲以上可改用自己的 OpenAI、Claude、Gemini 或 Grok 金鑰，隨時測試、更換或移除。金鑰加密保存在伺服器，只顯示末四碼。
- 每個帳號只能讀寫自己的 PostgreSQL profile、事件與課程資料；重啟 API 後資料仍保留。
- 先看六個月收支、需要／想要比例與圖形化提醒，再查看長期交易明細。
- 由 AI 依分類摘要選擇教材主題與順序，教學內容來自受控繁體中文教材，並保留可完成的三分鐘微課。
- 在學習頁自由輸入問題，選擇「一句話重點／生活例子／一步一步」回答方式；學習規劃仍會依帳號摘要調整。
- 在訂閱續訂前收到使用頻率檢查提醒；提醒不會直接把訂閱判定為浪費。
- 以已省金額、每月投入與期間比較「穩穩存 1.5%」、「慢慢長 5%」與「高風險 8%」三條版本化合成路徑，並用 AI 陪讀員解釋回檔、分散與複利。
- FutureSeed 可套用從零開始、穩定累積或長期目標情境，也能自由輸入問題與選擇回答方式。
- 在投資練習場查看證交所官方每日成交快照，用虛擬現金買賣五個跨產業教學標的；持倉、成本、配置、報酬與訂單紀錄由程式計算，登入後保存到 PostgreSQL。
- 擲出可重現的市場事件卡，再由 AI 陪讀員解釋波動、集中、題材、現金與費用；骰子不決定買賣，也不提供明牌。
- 家長可建立家庭邀請碼，孩子加入後，家長只能查看孩子的預算、可用金額、目標進度與提醒數量摘要；不共享交易明細，孩子也不會取得家長資料。
- 從設定開啟四步使用介紹與不讀取交易明細的制式客服機器人。
- AI 尚未啟用時顯示淡紫資訊提示，仍可使用手動功能；虛擬投資金額是預估，送出後顯示伺服器實際成交價與行情日期，資料更新時明確提示。
- 以訪客模式體驗；訪客資料只留在 App 記憶體，重新整理後清除。

決賽只使用合成資料與測試帳號，不串接支付、銀行、電子發票、證券下單或真實未成年人金融服務。FutureSeed 曲線是版本化合成情境；投資練習場使用證交所延遲日資料但只記虛擬訂單。兩者都不是即時報價、買賣建議或報酬預測。

## 部署架構

```mermaid
flowchart LR
    G["Private GitHub repository"] -->|"push main"| A["Railway：Fastify API"]
    U["iPhone／Android App"] -->|"HTTPS /api"| A
    A -->|"私有網路"| P["Railway：PostgreSQL"]
    A -->|"系統預設"| L["OpenAI API"]
    A -->|"成年使用者自備金鑰"| B["OpenAI／Claude／Gemini／Grok"]
    A -->|"每日快照"| T["TWSE OpenAPI"]
```

App 只知道 API 網址，不會取得資料庫連線或 AI 金鑰。設定步驟見 [部署說明](docs/deployment.md)。

## 專案結構

```text
FutureMint_AI/
├── app/                  # Flutter iPhone／Android；Web 供測試
├── backend/              # Fastify TypeScript API；PostgreSQL migrations
│   ├── migrations/              # 啟動前自動執行的版本化 SQL
│   ├── src/contracts/            # API 契約與 Zod 驗證
│   ├── src/domain/               # 確定性財務計算
│   ├── src/application/          # Use cases 與 ports
│   ├── src/adapters/             # AI 供應商／TWSE／PostgreSQL／Memory adapters
│   └── src/http/                 # Fastify routes、CORS、rate limit、錯誤處理
├── design/futuremint-ai/  # 設計規範，非部署元件
├── docs/                         # 產品、架構、競賽、測試與部署文件
└── AGENTS.md                     # 開發、資料與 Git 安全規則
```

本專案採固定 component roots：Flutter 直接位於 `app/`，Fastify 直接位於 `backend/`，設計資產位於 `design/`。`pubspec.yaml`／`package.json` 直接位於 component 根目錄，不得再包成 project-name、framework-name 或其他額外層級。

## 本機快速啟動

前置需求：Node.js 26.x、npm、Flutter 3.47.x／Dart 3.13.x；要測持久化需 PostgreSQL 17。

### Docker Compose：一個專案群組

```bash
docker compose up -d --build --wait
```

Docker Desktop 會顯示一個可展開的 `futuremint_ai` Compose 專案，內含 `web`、`api`、`postgres` 三個服務容器；這保留正式環境的部署邊界，不把資料庫與 Web 強塞進同一容器。

- Web：`http://localhost:14173/`
- API health：`http://localhost:13000/api/health`
- 停止服務：`docker compose down`
- 停止並清除本機資料：`docker compose down -v`

Compose 預設使用 `NODE_ENV=development`、`AI_PROVIDER=demo`、PostgreSQL named volume 與只在私有 Docker network 內生效的免密碼本機設定。它適合本機展示，不可直接當 production database 設定；production 會拒絕 demo provider、memory repository、沒有 API origin 可作 CORS 預設或設定非 HTTPS origin，避免健康檢查正常但 Web 主線失效。

要用真實 AI 做本機整合驗證，將根目錄 `.env.example` 複製為已忽略的 `.env`，設定 `AI_PROVIDER=openai` 與 `OPENAI_API_KEY`；要測自備金鑰再加上 `AI_CREDENTIAL_ENCRYPTION_KEY`（`openssl rand -base64 32`），再執行 `docker compose up -d --build --wait`。金鑰只會注入 API runtime；不可寫入前端 Dart define、Web image build argument、文件或版本控制。

### 無外部服務的 Demo API

```bash
cd backend
npm ci
AI_PROVIDER=demo \
DATA_PROVIDER=memory \
ALLOWED_ORIGINS=http://localhost:4173 \
npm run dev
```

API 預設監聽 `http://localhost:3000`，健康檢查是 `http://localhost:3000/api/health`。

### PostgreSQL 與真實 AI

將 `backend/.env.example` 複製為已忽略的 `.env`，填入本機 PostgreSQL 連線與 OpenAI 金鑰後：

```bash
cd backend
npm run migrate
npm run dev
```

`AI_PROVIDER=demo` 可在沒有金鑰時驗證完整帳號與資料流程；`AI_PROVIDER=openai` 沒填金鑰時仍可啟動，只停用系統 AI。真實 `.env` 不得提交。

### Flutter Web

```bash
cd app
flutter pub get
flutter run -d chrome \
  --web-port=4173 \
  --dart-define=API_BASE_URL=http://localhost:3000/api/
```

API 的 `ALLOWED_ORIGINS` 必須包含完整前端 origin，例如 `http://localhost:4173`；多個 origin 用逗號分隔，不使用任意 `*`。

### iOS App Store release build

`app/.env.appstore.example` 只是可提交的變數名索引。實際值應放在已忽略的 `app/.env.appstore.local`，再由受控腳本驗證 build number 與正式 HTTPS API URL：

```bash
cd app
cp .env.appstore.example .env.appstore.local
# 在本機填入真實值，不要提交此檔
./tool/build_ios_release.sh
```

腳本會拒絕 `localhost`、`example.invalid`、非 HTTPS 或未以 `/api/` 結尾的 `API_BASE_URL`、無效 build number，以及與 Xcode Runner 不一致的 Bundle ID，避免 iOS archive 誤連手機自身或建置錯誤身分。它只產生 IPA，不上傳、不送審；Apple Team、Bundle ID 歸屬與 signing 仍需在正確的開發者帳號驗證。

## 個別 Docker image 建置

```bash
docker build -t futuremint-ai-api backend

docker build \
  --build-arg BUILD_ENV=validation \
  --build-arg API_BASE_URL=http://localhost:13000/api/ \
  --build-arg PRIVACY_POLICY_URL=http://localhost:13000/privacy \
  --build-arg SUPPORT_URL=http://localhost:13000/support \
  --build-arg SUPPORT_EMAIL=local-validation@example.invalid \
  --build-arg SERVICE_OPERATOR=FutureMint-local-validation \
  -t futuremint-ai-web app
```

API image 每次啟動先做無 I/O 的完整設定 preflight，通過後在 `DATA_PROVIDER=postgres` 時執行 idempotent migration，再啟動 Fastify；映像內建健康檢查 `/api/health`。GitHub 來源、環境變數、備份與退版步驟見 [部署說明](docs/deployment.md)。

## 品質指令

API：

```bash
cd backend
npm ci
npm test
npm run typecheck
npm run build
npm run evaluate:captures
npm audit --omit=dev
```

Flutter：

```bash
cd app
flutter pub get
dart format --output=none --set-exit-if-changed lib test integration_test
dart analyze lib test integration_test
flutter test
flutter build web --release \
  --dart-define=BUILD_ENV=validation \
  --dart-define=API_BASE_URL=http://localhost:3000/api/
```

專案路徑含中文時，目前版本的 `flutter analyze` 會因工具本身的問題中斷，改用上面的 `dart analyze`，檢查規則相同。

根目錄 [.env.example](.env.example) 是本機 Compose 的安全範例，可複製為 `.env`。真實金鑰與資料庫連線只放已忽略的 `.env` 或平台 runtime 變數。

已實際執行的結果與未驗證項目記錄在 [測試與證據](docs/testing-and-evidence.md)。

GitHub Actions workflow 位於 [.github/workflows/ci.yml](.github/workflows/ci.yml)，會在 `main` push 與 Pull Request 執行 API／Flutter 的測試、型別／靜態檢查與 build；本輪變更尚未在遠端 CI 執行。

## 環境變數與秘密

前端 build arguments 均為公開設定：

- `API_BASE_URL`：必須是以 `/api/` 結尾的 API HTTPS base URL。改值後必須重新 build 前端。
- `BUILD_ENV=production`、`PRIVACY_POLICY_URL`、`SUPPORT_URL`、`SUPPORT_EMAIL`、`SERVICE_OPERATOR`：正式公開政策／支援及營運者，production 不接受 validation placeholder。

API 變數名稱與說明在 [backend/.env.example](backend/.env.example)；部署範本為 [Railway](backend/.env.railway.example) 與 [Coolify](backend/.env.coolify.example)。必填項目與取得方式見 [部署說明](docs/deployment.md)。

不得提交真實 API key、password、connection string、production `.env`、個資、合約或商業文件。機密只放 API 的 runtime 變數，不可放前端或 Docker build arguments。

## 文件索引

- [部署說明](docs/deployment.md)
- [Hosting Resources](docs/hosting-resources.md)
- [系統架構](docs/architecture.md)
- [資料與儲存](docs/data-and-storage.md)
- [外部整合與 AI](docs/integrations.md)
- [安全、身份與隱私](docs/security-and-privacy.md)
- [測試與證據](docs/testing-and-evidence.md)
- [Demo 腳本](docs/demo-script.md)
- [競賽與展示準備](docs/competition.md)
- [專案範圍與驗收](docs/project-overview.md)
- [學生專案 Profile](docs/project-profile.md)
- [學生前端協作教學](docs/student-frontend-guide.md)（Flutter Web、VS Code 與 Git／GitHub）
- [Flutter Client](app/README.md)
- [Fastify API](backend/README.md)
- [Design System](design/README.md)
- [團隊開發規則](AGENTS.md)

## 授權

本專案採用 [MIT License](LICENSE)，著作權標示為 FutureMint AI Contributors。

## 維護與交接

- 功能、資料契約、品質指令或驗證結果改變時，同步更新根 README、元件 README 與測試文件。
- AI provider、資料庫、環境變數或部署狀態改變時，同步更新整合、資料、安全與部署文件。
- 所有 commit／push 都必須先依 [AGENTS.md](AGENTS.md) 掃描 staged、unstaged、untracked 與 diff。
- 新增套件、模型、資料或素材時仍需逐項確認來源、競賽規則與 attribution。

## 服務規則摘要

- **年齡**：正式帳號限臺灣 15 歲以上。15–17 歲由家長或法定代理人在 App 內勾選聲明，18 歲以上自行聲明；這是聲明，不是身分驗證。未滿 15 歲只能用合成資料的訪客模式。
- **三個獨立選擇**：監護人同意、家庭摘要分享、AI 授權互不代替，都可撤回。
- **訂閱**：合約與實際付款分開，新增訂閱不會自動記成支出。
- **提醒**：由手機本機排程，續訂前一天 09:00 通知；需使用者自己開啟，不使用遠端推播。
- **寄信**：SMTP 可選。關閉時可註冊與登入，但沒有 Email 驗證與忘記密碼。
- **公開頁**：API 提供 `/privacy` 與 `/support`，繁中與英文，審核確認前回 503。
- **上架檢查**：`app/tool/build_ios_release.sh` 會先核對公開服務與 App 設定，不符就停止。它不登入、不寄信、不呼叫 AI、不上傳。

完整規則見 [專案範圍](docs/project-overview.md)、[安全與隱私](docs/security-and-privacy.md) 與 [商店資料](docs/app-store-metadata.md)。
