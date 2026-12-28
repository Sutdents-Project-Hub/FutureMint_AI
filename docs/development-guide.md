# 開發指南

第一次參與時，先用 Chrome 跑訪客模式，修改一個畫面並通過相關測試。需要測登入或資料保存時，再啟動本機 API。

## 環境安裝

兩個平台都需要 [Git](https://git-scm.com/downloads)、[Chrome](https://www.google.com/chrome/)、[VS Code](https://code.visualstudio.com/download) 和 Flutter SDK。使用 Flutter 3.47.x 及隨附的 Dart 3.13.x。CI 使用 Flutter 3.47.8。

### macOS

1. 安裝 Git。若系統提示安裝 Command Line Tools，完成後重開終端機。
2. 將 Chrome 和 VS Code 放進「應用程式」。在 VS Code 的擴充功能安裝 Flutter，確認 Dart 擴充功能也已啟用。
3. 按 `Shift+Command+P`，選 `Flutter: New Project`，依提示下載 SDK 到使用者可寫入的英文路徑，加入 PATH 後取消建立專案。
4. 要跑 iPhone 模擬器才需安裝 Xcode 與對應模擬器，並依 `flutter doctor` 補齊工具。

### Windows

1. 安裝 Git for Windows、Chrome 和 VS Code。用 PowerShell 操作以下指令。
2. 在 VS Code 安裝 Flutter 與 Dart 擴充功能。按 `Ctrl+Shift+P`，選 `Flutter: New Project` 下載 SDK，例如放在 `C:\dev\flutter`。
3. 將 SDK 的 `bin` 加入使用者 PATH，取消建立專案，重開 VS Code 與 PowerShell。

找不到下載選項時，依 [Flutter 官方安裝說明](https://docs.flutter.dev/install/with-vs-code) 安裝，再用 `Flutter: Change SDK` 指定 SDK。兩個平台都可安裝 Android Studio，透過 SDK Manager 安裝 Android SDK Platform 37，建立模擬器。

### 環境檢查

```sh
git --version
flutter --version
dart --version
flutter doctor -v
flutter devices
```

只開發 Web 時，確認 Flutter 和 Chrome 可用即可。獨立 API 需要 Node.js 26.15.1 與 npm。要跑完整三個服務，可依[快速開始](../README.md)使用 Docker Compose。

## 取得專案

登入 GitHub，在 `Sutdents-Project-Hub/FutureMint_AI` 的 Code 選單複製 HTTPS 或 SSH 位址。沒有寫入權限時先建立 fork，複製自己的 fork 位址。將下列角括號和內容一起替換。

```sh
git clone <複製的位址>
cd FutureMint_AI
git status --short --branch
git remote -v
```

用 VS Code 開啟整個專案。採用 fork 時，另以 `git remote add upstream <原專案位址>` 指向團隊專案。後文更新主線時把 `origin main` 換為 `upstream main`，推送個人分支仍用 `origin`。

## 訪客模式與熱重載

從專案根目錄執行：

```sh
cd app
flutter pub get
flutter run -d chrome --web-port=4173
```

選「先以訪客試用」，輸入「早餐 65，飲料 40」，檢查草稿與紀錄。未啟動 API 時帳號功能無法連線。

保持終端機執行。儲存 Dart 檔後按 `r` 熱重載，按 `R` 重新啟動，按 `q` 結束。初始化或全域狀態改動要重新啟動。改動原生程式、建置參數或依賴後，停止再重新執行。

## 本機 API

另開終端機，從專案根目錄進入 `backend/` 並執行 `npm ci`。使用記憶體資料與規則解析，不需要外部金鑰。

macOS 或 Bash：

```sh
AI_PROVIDER=demo DATA_PROVIDER=memory ALLOWED_ORIGINS=http://localhost:4173 npm run dev
```

Windows PowerShell：

```powershell
$env:AI_PROVIDER = 'demo'
$env:DATA_PROVIDER = 'memory'
$env:ALLOWED_ORIGINS = 'http://localhost:4173'
npm run dev
```

開啟 `http://localhost:3000/api/health` 檢查服務。回到 App，在設定按「建立帳號或登入」離開訪客模式，再用合成資料註冊。本機未設定營運資料時，隱私權與支援頁顯示「服務準備中」是正常的。API 重啟會清空記憶體資料。跨次測試需要保存時，使用[本機 Compose 環境](../README.md)。

## 程式位置

Flutter 畫面透過控制器與資料層交換資料。以下路徑相對於 `app/lib/`。

| 想改的內容 | 先看這些檔案 |
|---|---|
| 啟動與導覽 | `main.dart`、`app/future_mint_app.dart`、`app/app_router.dart`、`app/app_shell.dart` |
| 顏色、字體、間距、共用元件 | `design/tokens.dart`、`design/theme.dart`、`design/soft_components.dart` |
| 頁面外框、金額輸入 | `shared/app_page.dart`、`shared/amount_input.dart` |
| 登入、資格、首次設定 | `features/auth/auth_screen.dart`、`features/auth/eligibility_screen.dart`、`features/auth/onboarding_screen.dart` |
| 首頁與預算 | `features/dashboard/dashboard_screen.dart`、`features/dashboard/widgets/budget_hero.dart` |
| 記帳與草稿 | `features/capture/capture_screen.dart`、`features/capture/draft_editor.dart` |
| 明細與圖表 | `features/records/records_screen.dart`、`features/records/analysis_widgets.dart` |
| 訂閱與方案試算 | `features/subscriptions/subscription_coach.dart`、`features/subscriptions/plan_calculator.dart` |
| 提醒清單與排程 | `features/notifications/notification_center_screen.dart`、`reminders/subscription_reminders.dart` |
| 學習與問答 | `features/learning/learning_screen.dart`、`features/learning/coach_chat_card.dart` |
| 試算與投資練習 | `features/future_seed/future_seed_screen.dart`、`features/future_seed/investment_lab_screen.dart` |
| 設定、家庭、AI | `features/settings/settings_screen.dart`、`features/settings/family_screen.dart`、`features/settings/ai_assistant_screen.dart` |
| 狀態與工作階段 | `state/app_controller.dart`、`state/session_controller.dart`、`auth/session_store.dart` |
| 資料契約、API 與訪客實作 | `core/future_mint_repository.dart`、`data/api_repository.dart`、`data/demo_repository.dart` |

API 從 `backend/src/http/server.ts` 追到 `application/futureMintService.ts`。請求驗證看 `backend/src/contracts/schemas.ts`，計算看 `backend/src/domain/`。資料庫與外部服務的變動須先確認影響，詳見[架構](architecture.md)。

## 介面規則

沿用 `AppPage`、共用元件與語意色彩。先做窄螢幕，確認深淺主題、200% 字級不溢位；iPhone 與 Android 手機只支援直向，Web 與展開的摺疊機另查橫向。觸控目標至少 48 × 48 dp，內文對比至少 4.5:1。狀態要有文字或圖示，含載入、空白、錯誤與重試。完整規則見[設計規範](../design/futuremint-ai/MASTER.md)。

## 學生成員的 Git 流程

`main` 有分支保護，只有維護者可推送，禁止強制推送或刪除主線。其他成員使用短期分支與 Pull Request（PR），由維護者合併。平台沒有強制 PR 審查。

### 開始工作

先確認工作目錄乾淨。有不明修改時先釐清來源。以下以調整記帳提示為例。

```sh
git status --short --branch
git switch main
git pull --ff-only origin main
git switch -c fix/capture-hint
```

### 提交前檢查

執行[專案首頁](../README.md)中受影響元件的格式、分析、測試及建置。畫面變動要實際操作，必要時附合成資料截圖。行為改變時同步文件與測試。

```sh
git status --short --branch
git diff
git add app/lib/features/capture/capture_screen.dart
git diff --cached
git diff --cached --check
git commit -m "fix(app): 說明記帳草稿的確認方式"
git push -u origin fix/capture-hint
```

只加入自己已檢查的檔案。提交標題格式為 `<type>(<scope>): <繁體中文動詞開頭的描述>`，類型與範圍用英文。每次提交只做一件可以獨立還原的事。

### PR 與衝突

1. 到 GitHub 建立 PR，目標為原專案的 `main`。依 [PR 範本](../.github/pull_request_template.md) 填寫目的、範圍、實際驗證、風險及未測項目。
2. 依意見在同一分支修改、重測、提交並執行 `git push`，原 PR 會更新。
3. 若主線有變動，在乾淨的工作分支執行 `git fetch origin` 和 `git merge origin/main`。fork 使用 `upstream`。有衝突時用 `git status` 找檔案，逐段確認雙方意圖，移除衝突標記後逐檔加入，再執行 `git merge --continue`、重測及推送。不確定時用 `git merge --abort` 回到合併前並請維護者協助。
4. 維護者合併後切回 `main`，執行 `git pull --ff-only origin main`，確認修改已納入，再用 `git branch -d fix/capture-hint` 清理本機分支。若 Git 拒絕刪除，先核對合併紀錄。

### 維護者

維護者及受託代為操作的 AI 代理直接在 `main` 工作。先同步主線，完成檢查、逐檔加入與提交，再執行 `git pull --rebase origin main`。遇到衝突先解決並逐檔加入，執行 `git rebase --continue`，或用 `git rebase --abort` 中止。重測後執行 `git push origin main`。授權與交付規則見 [AGENTS.md](../AGENTS.md)。

## 常見問題

- **找不到 Flutter**　重開終端機，確認 SDK 的 `bin` 在 PATH，且 VS Code 指向同一份 SDK。
- **找不到 Chrome**　確認已安裝瀏覽器，重新執行 `flutter devices`。
- **分析中斷**　專案路徑含中文時，改用 `dart analyze lib test integration_test tool`。
- **連線失敗**　先看健康檢查。若改用其他 Web 連接埠，須同步調整 API 的 `ALLOWED_ORIGINS` 並重啟。Compose 和獨立 API 的預設連接埠不同。
- **推送遭拒**　檢查目前分支、遠端與寫入權限。不要強制推送或把憑證貼進問題回報。

## 檔案與秘密

不要修改或提交別人的本機設定、實際 `.env`、簽章檔、金鑰庫、憑證或個資。不要手改 `build/`、`.dart_tool/`、`node_modules/` 等產物。一般畫面任務不要順手升級依賴、修改鎖定檔、遷移、權限或部署設定。

提交前檢查未追蹤檔、暫存及未暫存差異。發現疑似秘密時先停止提交，保留本機檔並通知維護者處理。已外洩的憑證須評估更換。
