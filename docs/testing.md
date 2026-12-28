# 測試與驗收

以合成資料驗證[產品規格](product-spec.md)。先測計算與權限，再測跨頁狀態、資料庫與發布產物。真機送達、外部服務與正式環境另行驗收。

## 測試範圍

| 層次 | 主要檢查 |
|---|---|
| API 領域與 HTTP | 預算、訂閱日期、試算、欄位驗證、帳號隔離、錯誤回應、免費 AI 期限，以及 ChatGPT 連結（以模擬的 OpenAI 服務測試） |
| PostgreSQL | 遷移、並行寫入、同意資格、AI 請求限制與金鑰、刪除後還原核對 |
| Flutter | 狀態與元件、訪客流程、跨帳號切換、斷線重試、放大字級、免費 AI 公告與到期 |
| Android 原生 | 提醒排程規則與匯出暫存檔 |
| 發布工具 | 隔離打包、公開設定檢查及產物排除測試套件 |

## API 與資料庫

在 `backend/` 使用 Node.js 26.15.1。先用 `npm ci` 安裝依賴。
完整測試需要獨立、可拋棄的 PostgreSQL 17 資料庫。測試連線須能建立及刪除 schema。禁止指向正式或共用資料庫。

本機可用拋棄式容器，只綁定本機、沒有密碼，停止後資料即清除：

```sh
docker run --rm -d --name futuremint-test-db -p 127.0.0.1:55432:5432 \
  -e POSTGRES_HOST_AUTH_METHOD=trust -e POSTGRES_DB=futuremint_test postgres:17-alpine
FUTUREMINT_TEST_DATABASE_URL=postgresql://postgres@127.0.0.1:55432/futuremint_test npm test
docker stop futuremint-test-db
```

容器啟動約需數秒，太早連線會失敗，重跑測試即可。Windows PowerShell 先執行 `$env:FUTUREMINT_TEST_DATABASE_URL = 'postgresql://postgres@127.0.0.1:55432/futuremint_test'`，再執行 `npm test`。改用有密碼的資料庫時，不要把連線字串寫進指令歷史或文件。

未設定或留空時，五組資料庫測試會跳過。請檢查 Vitest 的 skipped 數量。一般 `DATABASE_URL` 不能替代測試變數。

```sh
npm run typecheck
npm run build
npm run evaluate:captures
npm audit --audit-level=high
```

### 合成記帳案例

[評估程式](../backend/scripts/evaluateCaptures.ts) 在固定參考時間，以 `DemoAiProvider` 解析 [30 筆合成輸入](../backend/test/fixtures/capture-evaluation.json)。案例包含收入、多筆支出、訂閱、分帳、缺金額、相對日期、折扣、否定句及無關文字。

檢查草稿數、拒絕結果、類型、分類、金額、日期與格式。報告輸出至 `backend/reports/capture-evaluation.md` 及同名 JSON。既有回歸基準為 30／30 筆通過，僅衡量固定規則回歸，不可推論外部 AI 準確率、真實使用分布或教育成效。報告受版本控制，每次執行都會更新產生時間；沒有要更新基準時，用 `git restore backend/reports/` 還原。

## App 與發布工具

在 `app/` 執行。單獨追查斷線或回覆順序時，可執行 `flutter test test/state/uncertain_results_test.dart`。

```sh
flutter pub get
dart format --output=none --set-exit-if-changed lib test integration_test
dart analyze lib test integration_test tool
flutter test
python3 -m unittest discover -s tool -p 'test_release_*.py'
```

有 Android SDK 與 JDK 時，先從 `app/` 執行 `flutter build apk --debug` 準備本機 Gradle 工具，再到 `app/android/` 執行 `./gradlew :app:testDebugUnitTest`。Windows PowerShell 使用 `.\gradlew.bat :app:testDebugUnitTest`。

在安裝 Xcode 的 macOS 從 `app/` 執行 `bash tool/build_ios_validation.sh`。這只檢查未簽章的 iPhone release。正式簽章步驟見 [App 文件](../app/README.md)。

## 持續整合

[CI](../.github/workflows/ci.yml) 在推送到 `main` 或以 `main` 為目標的 Pull Request 執行。

| 工作 | 檢查內容 |
|---|---|
| API checks | PostgreSQL 17、依賴稽核、Vitest、型別、建置、合成案例 |
| Flutter checks | 格式、靜態分析、兩組發布工具測試、Flutter 測試及 Web 驗證建置 |
| iOS unsigned archive check | macOS 未簽章 iPhone 建置 |
| Docker image build checks | API 與測試用 Web 映像建置 |

Android 原生單元測試、正式簽章與部署須另行執行。

## 手動驗收

- [ ] 訪客試記兩筆支出，確認一筆、捨棄一筆。離開後重進，確認資料重設。
- [ ] 分別測未滿 15 歲、15–17 歲與成年流程。監護人同意撤回後仍可匯出及刪除，不能繼續寫入。
- [ ] 拒絕 AI 後手動記帳並閱讀教材。測試切換來源、撤回逾時及重開，確認舊回覆無法重啟 AI。
- [ ] 用新帳號確認免費 AI 公告只出現一次，日期與 AI 助理頁相同。再用註冊超過期限的帳號，確認 AI 停用、手動功能正常。
- [ ] 送出記帳、訂閱與訂單時模擬回覆遺失。切換帳號、重新登入再確認，每筆只寫入一次。
- [ ] 篩選下一頁才有的分類，編輯與刪除後核對可用預算。檢查月底、閏日及跨時區續訂。
- [ ] 在兩平台測拒絕、允許、點擊及登出後清除通知，Android 另測重新開機。分享匯出檔並檢查不含金鑰。
- [ ] 以兩個帳號測邀請、退出與摘要範圍，再用無關帳號驗證隔離。
- [ ] 重跑相同 FutureSeed 情境，核對曲線。檢查行情日期、備援標示與餘額不足的訂單。
- [ ] 核對亮暗主題、200% 字級、載入、空白、失敗與重試狀態。iPhone 與 Android 手機只支援直向，Web 與展開的摺疊機另查橫向。
- [ ] 以螢幕閱讀器、完整鍵盤操作、色覺模擬與減少動態效果走過主要流程。
- [ ] 用隔離帳號檢查刪除後無法登入及舊備份還原後的刪除核對。保留去識別化結果。

## 最近一次完整結果

2026-12-28 本機及隔離環境驗證紀錄，使用合成資料。以下數字不代表遠端 CI 或商店驗收。

| 項目 | 結果 |
|---|---|
| Flutter 測試 | 489／489 通過 |
| API 測試 | 39 檔，398／398 通過，分別以真實 PostgreSQL 17 與 18 執行，無跳過 |
| 發布工具 | 25／25 通過 |
| Android 原生 | 11／11 通過，含提醒 8 項、匯出 3 項 |
| npm audit | 0 項已知弱點 |
| iOS release | 未簽章建置成功。簽章版 1.0.0（4）通過 Apple 上傳檢查，已進入 TestFlight 內部測試 |
| 靜態檢查 | Dart 分析、格式及 API 型別檢查通過 |

iPhone 模擬器已連接本機的正式映像，走過註冊、預算設定、AI 同意、整理兩筆支出、分析、學習、教練、未來試算、投資練習、自備金鑰被拒與刪除帳號，並檢視亮暗主題。15–17 歲帳號另走過家長同意流程。iPad 模擬器能以相容模式開啟登入畫面，其他頁面沒有在 iPad 上走過。`app/integration_test/demo_flow_test.dart` 的離線訪客流程也在模擬器通過。模擬器另檢視過訪客與斷線畫面、Android 登入、提醒排程及分享面板。隔離 API 容器已檢查健康狀態、帳號、訂閱、篩選與公開頁面。

免費 AI 另在模擬器看過公告、資料說明、AI 助理頁與到期後的首頁、記一筆及學習頁，公告與 AI 助理頁也檢視過深色與放大字級。到期狀態以修改本機測試資料庫的註冊時間產生。15–17 歲帳號的期限與到期回應由隔離 API 容器及自動測試確認。

以深色與 235% 字級在 iPhone 模擬器走過訪客的首頁、記一筆、確認草稿、紀錄、編輯、學習與未來試算，沒有版面錯誤，文字與按鈕都能使用。底部導覽在大字級只顯示圖示。登入、註冊與設定的大字級由自動測試確認。

介面改版後，在 iPhone 模擬器以合成資料逐頁看過首頁、紀錄、編輯、分析、記一筆、學習、微課、未來、訂閱、提醒、投資練習、設定、家庭、AI 助理與找不到頁面，包含淺色、深色與輔助使用特大字級，另看過資料說明、免費 AI 公告、草稿、刪除確認、下單與常見問題面板。320 寬以測試輸出的畫面檢視。冷啟動到登入頁在兩種外觀下都沒有黑色閃爍。這些都還沒在實體 iPhone 上看過。

### 真實 OpenAI

以真實金鑰在本機執行正式映像，資料皆為合成。金鑰不在 CI 使用，結果需人工重跑。

| 項目 | 結果 |
|---|---|
| 記帳整理（`gpt-6-luna`） | 46 個案例各跑 2 次，90／92 次與預期完全相同，金額全部正確。差異在類型或分類判斷，例如文具算學習還是購物 |
| 回覆時間 | 中位數 1.3 秒，95% 在 2.9 秒內 |
| 其他可選模型 | 各測 46 個案例，`gpt-6.1-terra` 41 個、`gpt-6.2-sol` 43 個相同，金額全部正確 |
| 其他 AI 功能 | 微課程、學習計畫、教練、拒答個股建議、惡意指令測試、撤回同意 |
| 自備金鑰 | 驗證、只顯示末四碼、切換來源、重新同意、匯出不含金鑰、移除後回到系統預設 |
| 日誌與資料庫匯出 | 搜尋不到金鑰、密碼、Email、記帳原文與登入 token |

### 正式環境

2026-12-28 對 Railway 的公開網址執行，使用合成帳號，測完已全部刪除。

| 項目 | 結果 |
|---|---|
| 啟動 | 設定檢查通過，migration 001–014 全部套用；更新版本時只套用新增的 014 |
| 公開頁面與上架設定 | `/privacy`、`/support` 中英文皆為 200，發布檢查 25／25 通過，HTTP 轉址到 HTTPS |
| 帳號與記帳 | 註冊、未滿 15 歲被拒、記帳、重送不重複、訂閱、分析、試算、投資練習、匯出、跨帳號隔離、刪除後無法登入 |
| 15–17 歲與家庭 | 監護人聲明前不能寫入、聲明後可用、家長只看到彙總、退出後停止分享、撤回後停用 AI |
| AI | 記帳整理、微課、學習規劃、教練、拒答個股建議、撤回同意；8 次整理的回覆時間中位數 2.5 秒，最長 4.3 秒 |
| 免費 AI | 更新後以成年與 15–17 歲帳號確認：期限 30 天、每日 30 次、同意後可整理記帳與使用教練、撤回後停用。ChatGPT 連結維持關閉，公開頁沒有提到它。到期狀態未在正式環境測試 |
| 自備金鑰 | 以 OpenAI 驗證、切換、重新同意、匯出不含金鑰與移除；Gemini 被拒 |
| 重新部署 | 切換期間健康檢查沒有失敗，登入狀態與資料仍在 |
| 限流 | 同一來源超過每分鐘 120 次後回 429，偽造來源標頭無法繞過 |
| 日誌 | 搜尋不到金鑰、密碼、連線字串、Email、記帳原文與登入 token |

## 尚未驗證

ChatGPT 方案連結只以模擬的 OpenAI 服務測過，取得 client ID 前沒有接上真實登入。Claude、Gemini、Grok 的真實金鑰與回答品質，OpenAI 的長期額度與費用，SMTP 實際寄達，TestFlight 版在真機上的操作、簽章版 Android、真機通知送達，不同網路的限流分開計算，還原演練，以及青少年可用性測試均未完成。螢幕閱讀器、完整鍵盤、色覺與減少動態效果沒有做過人工驗收。`app/integration_test/` 的跨畫面流程未納入 CI。公開政策仍待營運與法律查核。
