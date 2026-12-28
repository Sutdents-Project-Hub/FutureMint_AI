# FutureMint AI

FutureMint AI 是給青少年的繁體中文金錢決策教練。從「今天買珍奶 75」開始，檢查草稿、確認記帳，再看這筆消費對當月預算和儲蓄目標的影響。

## 產品狀態

**1.0.0 尚未上線或送審。** 本機可用合成資料試用，也能啟動 API 測試帳號流程。正式平台為 iPhone 與 Android 手機，只有直式畫面，沒有平板版。Web 只供測試。

後端與資料庫已部署到 Railway（新加坡），並以合成帳號驗收。iPhone 版已用學生的 Apple 開發者帳號打包，正在 TestFlight 內部測試。舊版仍在 Coolify 執行，自動部署已關閉。舊資料不搬移，停用舊服務需另行授權。詳見[部署指南](docs/deployment.md)。

## 主要功能

- **日常記帳**　手動填寫或用文字整理多筆收支，確認後查看分類、趨勢與可用預算。
- **訂閱管理**　比較月繳與年繳成本，追蹤實際付款並設定續訂提醒。
- **金錢學習**　閱讀短篇教材，輸入生活中的金錢問題，由 AI 挑選對應的受控教材回答。
- **未來規劃**　用 FutureSeed 比較儲蓄情境，在投資練習場以虛擬資金體驗價格波動。
- **AI 免費體驗**　註冊後 30 天可直接使用系統 AI。成年使用者也能改用自己的金鑰，ChatGPT 方案連結待 OpenAI 開通。
- **帳號與家庭**　管理 AI 來源、家庭摘要分享、個人資料匯出與帳號刪除。

## 系統組成

```text
iPhone / Android / 測試用 Web（Flutter）
  ├─ 訪客模式 → 裝置記憶體中的合成資料
  └─ 帳號模式 → Fastify API
                  ├─ PostgreSQL
                  ├─ AI 供應商（選用）
                  ├─ SMTP（選用）
                  └─ 證交所延遲行情
```

## 專案結構

| 路徑 | 用途 |
|---|---|
| [app/](app/README.md) | Flutter 介面、裝置整合與打包工具 |
| [backend/](backend/README.md) | Node.js 26、Fastify 5、TypeScript 7 與資料庫遷移 |
| [design/](design/README.md) | 視覺規範、圖示及商店素材 |
| [docs/](docs/product-spec.md) | 產品、開發與維運文件 |
| [compose.yaml](compose.yaml) | 本機整合環境 |

## 快速開始

只想看畫面可直接跳到 App，選「先以訪客試用」。要測帳號可選完整的 Docker Compose 環境，或分開啟動 API 與 App。以下指令各自從專案根目錄執行。

### Docker Compose

啟動 Docker 後執行：

```sh
docker compose up -d --build --wait
docker compose ps
```

開啟 `http://localhost:14173/`，在 `http://localhost:13000/api/health` 確認 API 狀態。
預設使用 `AI_PROVIDER=demo` 和 PostgreSQL。資料庫使用本機信任驗證，僅適用隔離開發環境。
執行 `docker compose down` 停止服務並保留資料，加上 `-v` 會一併清除本機資料。

要改連接埠或改用真實 AI，將 [.env.example](.env.example) 複製為已忽略的 `.env` 再修改。API 的全部變數見 [backend/.env.example](backend/.env.example)，說明見[部署指南](docs/deployment.md)。

### API

使用 Node.js 26.15.1 與 npm。下列指令適用於 macOS 或 Bash，重啟後記憶體資料會清空。

```sh
cd backend
npm ci
AI_PROVIDER=demo DATA_PROVIDER=memory ALLOWED_ORIGINS=http://localhost:4173 npm run dev
```

健康檢查位於 `http://localhost:3000/api/health`。本機未設定營運資料時，`/privacy` 與 `/support` 回 503 是正常的。Windows 指令見[開發指南](docs/development-guide.md)。

### App

使用 Flutter 3.47.x、Dart 3.13.x 與 Chrome。另開終端機執行：

```sh
cd app
flutter pub get
flutter run -d chrome --web-port=4173 --dart-define=API_BASE_URL=http://localhost:3000/api/
```

## 品質檢查

安裝依賴後，分別在 `app/` 和 `backend/` 執行以下兩組指令。

```sh
dart format --output=none --set-exit-if-changed lib test integration_test
dart analyze lib test integration_test tool
flutter test
```

專案路徑含中文時，`flutter analyze` 會中斷，請改用 `dart analyze`。

```sh
npm run typecheck
npm test
npm run build
npm run evaluate:captures
npm audit --audit-level=high
```

未指定測試資料庫時會跳過 PostgreSQL 整合測試。完整步驟與結果見[測試指南](docs/testing.md)。

## 文件索引

- 產品與介面　[產品規格](docs/product-spec.md)、[設計規範](design/futuremint-ai/MASTER.md)、[商店資料](docs/store-listing.md)
- 開發與協作　[開發指南](docs/development-guide.md)、[App](app/README.md)、[API](backend/README.md)、[測試](docs/testing.md)
- 維運與資料　[架構](docs/architecture.md)、[資料與儲存](docs/data-and-storage.md)、[安全與隱私](docs/security-and-privacy.md)、[外部整合](docs/integrations.md)、[部署](docs/deployment.md)
- 版本與歷史　[變更紀錄](CHANGELOG.md)、[封存文件](docs/archive/README.md)

## 安全須知

開發只用合成資料。不要提交個資、實際環境設定、憑證或金鑰。系統 AI 金鑰與資料庫連線只交給 API，禁止寫進 App、Web 建置參數或日誌。教育試算與虛擬訂單不涉及真實資金。

## 授權

本專案採用 [MIT 授權](LICENSE)。插圖及圖示來源見[設計文件](design/README.md)。
