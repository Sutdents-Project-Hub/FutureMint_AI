# Hosting Resources

## 目前規劃（2026-12-28）

| 單位 | Railway（新正式環境，尚未部署） | Coolify（仍執行舊版） |
|---|---|---|
| API | `futuremint-ai-api`，Root Directory `/backend`，Singapore | `futuremint-ai-api`，Base Directory `/backend` |
| 資料庫 | Railway PostgreSQL，Singapore，不公開 | `futuremint-ai-postgres`，PostgreSQL 17.11 本機安全映像，不公開 |
| Flutter Web | 不建立 | `futuremint-ai-web`，停止且關閉自動部署 |

- Railway 專案由家長的工作區付費，使用者受邀管理。工作區內的 `mcp-write-probe` 是確認寫入權限的測試服務，依使用者指示保留。
- 舊環境資料不搬移。Coolify 在 Railway 驗收完成前保留，停用需另外授權。
- AI 供應商、SMTP 與證交所是 API 呼叫的外部服務，不是部署單位。
- 地區選 Singapore，因為它是 Railway 目前唯一的亞洲地區，離臺灣使用者最近。資料地區說明要跟著填新加坡。

## 各單位責任

### API

- Node.js 26 LTS 多階段映像。啟動時先檢查設定，再執行 migration，才開始接受流量。
- 對外路徑：`/api/*`、`/privacy`、`/support`、`/account/verify`、`/account/reset-password` 與自有靜態檔。
- 健康檢查 `/api/health` 會確認資料庫可用。
- 機密只放 runtime：`DATABASE_URL`、`OPENAI_API_KEY`、`AI_CREDENTIAL_ENCRYPTION_KEY`、SMTP 憑證。

### PostgreSQL

- 只供 API 由私有網路連線，不開公網。
- 資料卷獨立於 API 映像。退回舊版 API 不會退回資料庫，因此 migration 必須向前相容。
- 目前選擇不建立定期備份（`BACKUP_RETENTION_DAYS=0`）。正式開放前建議開啟平台備份，並驗收還原與刪除不復活；會增加費用，需先確認。

### Flutter Web（選用測試）

- 由 `app/Dockerfile` 編譯後以 Nginx 提供，port 3000。只含公開網址與營運資訊，沒有機密。

## GitHub 與部署

平台讀取 GitHub 的 commit，不讀取本機檔案。推送 `main` 時，已開啟自動部署的 API 會重新建置；資料庫不受影響。App 需另外打包送審。設定步驟見 [部署說明](deployment.md)。

## 容量與可靠度

- 限流、AI 額度與帳號鎖都在 PostgreSQL，跨 API instance 共用。增加 instance 前要重算資料庫連線數（`DATABASE_POOL_MAX` × instance 數）。
- 建議在 Railway 設定每月用量上限與告警，在 OpenAI 專案設定每月費用上限。
- AI 或資料庫中斷時只顯示真實狀態；訪客模式與固定教材仍可使用，不冒充正式結果。

資料與秘密邊界見 [資料與儲存](data-and-storage.md) 及 [安全與隱私](security-and-privacy.md)。Coolify 的 PostgreSQL 映像限制見 [部署說明](deployment.md#2026-10-29-資安維護)。
