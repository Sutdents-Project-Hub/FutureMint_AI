# 學生專案 Profile

> Schema：Student Project Profile v1｜Profile JSON 只存 repository 外暫存位置。

## 基本資訊

- Project name：FutureMint AI
- Repository name：`FutureMint_AI`
- Project slug：`futuremint-ai`
- Local Docker Compose project：`futuremint_ai`
- Railway project：`futuremint-ai`（尚未部署）；Coolify project：`futuremint-ai`（舊版仍執行）
- Coolify services：`futuremint-ai-web`、`futuremint-ai-api`、`futuremint-ai-postgres`
- Stage：正式產品準備（2026-09-06 使用者核准）；競賽原型為既有來源
- Product type：`hybrid`
- Bootstrap mode：`executable`
- Deployment：`Railway`（使用者 2026-12-28 決定，尚未部署）；舊版在 self-hosted Coolify
- Team collaboration：`true`

## 結構與技術決策

- `structure_exception`：無。採固定 component roots：`app/`、`backend/`、`design/` 與 `docs/`。
- Framework root 證據：`app/pubspec.yaml` 與 `backend/package.json` 直接位於 component 根目錄，沒有 project-name／framework-name wrapper，也沒有巢狀 `.git/`。
- `technology_source`：`existing-project`。Flutter、Fastify、Node.js 26 與 npm 是競賽期間已實作且通過品質檢查的技術選型；公司基線只作未指定技術之新專案預設，不自動觸發遷移。

## Executable components

- `client`：path=`app`，kind=`app`，framework=`Flutter`，package_manager=`flutter`，quality=analyze, test, build，deployment=iPhone App Store 與 Google Play（簽章／送審未完成）；Web 映像僅供選用測試。
- `api`：path=`backend`，kind=`backend`，framework=`Fastify`，package_manager=`npm`，quality=test, typecheck, build, evaluate:captures，deployment=Railway，以 `backend/Dockerfile` 建置。
- `database`：平台受管的 PostgreSQL，schema 由 `backend/migrations` 管理；它不是 source component，但有獨立資料／備份生命週期。

`design` 與 `docs` 是非執行型支援資產，不列入 executable components。

## 摘要

青少年 AI 金錢決策教練，將主動輸入的收入、支出與訂閱轉為可理解的預算回饋、個人化金融微課程與教育性未來預覽。正式目標為 private GitHub → Railway。

## 功能領域

- 自然語言收入、支出與訂閱事件解析
- 青少年預算回饋與金錢決策教練
- 訂閱追蹤、續訂提醒與換方案試算
- 個人化金融微課程
- 教育性儲蓄與複利情境預覽

## 技術與資料邊界

- Flutter Web／Android 保留 Demo；正式 iOS 只支援 iPhone。前端僅持有公開 API／隱私／支援與營運設定。
- Fastify 是唯一可接觸系統 AI 金鑰、使用者自備金鑰與 PostgreSQL URL 的 component。
- PostgreSQL 是帳號資料 source of truth；訪客模式只用 Client memory。
- AI 回覆一律重新驗證；金額、期限與複利由 deterministic code 計算。
- 不連銀行、支付、電子發票、證券或真實未成年人金融服務。
- 決賽只使用合成或取得同意且去識別的資料。

## Bootstrap 證據

- Flutter 有 manifest、lockfile、Dockerfile 與 analyze／test／build。
- API 有 manifest、lockfile、Dockerfile、migration 與 test／typecheck／build／evaluation。
- PostgreSQL adapter 有 unit tests，且 migrations 與 API persistence 已用 PostgreSQL 17 本機容器驗證。
- `executable` 只代表可建置與有品質證據；不代表 Railway 部署、真實 AI、網域或備份已完成。

## 未決事項

- 正式網域、Railway 用量上限與監控。
- 系統 OpenAI 金鑰與費用上限；Gemini 自備金鑰是否開放（條款限制）。
- 學生 Apple 開發者帳號、Bundle ID 與簽章；Google Play 帳號與測試要求。
- 本輪不建立定期資料庫備份；日後若啟用，另設定排程、保留、異地儲存及隔離還原。
- 臺灣 15 歲門檻與 15–17 歲 App 內監護人聲明已實作；不代表法定代理人身分已驗證。客服更正、資料地區、供應商條款及 Email 驗證／重設的 SMTP 實際送達仍需營運驗收。
- 訂閱方案資料授權。
- Android 實機與 iOS signing。

## 2026-12-28 產品化改版

分類：新能力、範圍調整與既有行為變更。

- 系統 AI 改為 OpenAI；成年使用者可改用自己的 OpenAI、Claude、Gemini 或 Grok 金鑰。
- App 全面改版：固定頁面外框、分頁保留狀態、統一間距與圖示、設定與 AI 助理獨立成頁。
- 後端升級 Node.js 26 LTS 與全部直接依賴，補強安全設定，加入 Railway 部署契約。
- Android 補齊分享匯出、圖示、啟動畫面與正式簽章設定。
- 元件邊界、訂閱合約、家庭、年齡與監護人規則不變。完整行為見 [專案範圍](project-overview.md)。
