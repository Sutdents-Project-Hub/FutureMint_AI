# FutureMint App（Flutter）

iPhone 與 Android 為正式平台；iOS 不支援 iPad。Web 只供測試與預覽。

## 技術

- Flutter 3.47.x、Dart 3.13.x。Provider、go_router、http、flutter_secure_storage、shared_preferences、fl_chart。不安裝資料庫或 AI SDK。
- App 只知道 API 網址與公開營運資訊。AI 金鑰、資料庫連線都在後端。
- 視覺與版面規則見 [設計規範](../design/futuremint-ai/MASTER.md)。

| 資料夾 | 內容 |
|---|---|
| `lib/app/` | 路由、底部導覽、主題與 App 入口 |
| `lib/design/` | 顏色、間距、共用元件 |
| `lib/shared/` | 頁面外框 `AppPage`、金額、分類圖示、狀態提示 |
| `lib/features/` | 首頁、記一筆、紀錄、訂閱、提醒、學習、未來、設定、登入 |
| `lib/state/`、`data/`、`auth/`、`core/` | 狀態、API 與訪客資料、登入工作階段、資料模型 |
| `lib/reminders/`、`export/` | 本機提醒與資料匯出 |

## 主要行為

- 五個分頁保留各自的捲動位置與輸入；設定、訂閱、提醒與投資練習疊在分頁上，可用系統返回。
- 記帳先整理成草稿，確認後才保存。只接受文字與貼上，不提供圖片上傳或辨識。
- 多筆草稿逐筆確認或捨棄；已存一部分後不能重新整理。保存後沒收到回覆時鎖住該筆，以同一把冪等鍵「再次確認」；此狀態只在記憶體。金額共用 `lib/shared/amount_input.dart`，只收整數，上限 1 億。
- 紀錄的分類篩選由 API 分頁處理。登入帳號保存需要連線，失敗時草稿留在畫面，沒有離線佇列。
- 登出或登入失效時路由回到首頁，不保留前一人的頁面。
- 訪客資料只在記憶體，離開後清除。登入資料一律由 API 依工作階段判斷擁有者。
- 記帳、訂閱與虛擬下單會保存待確認的內容，連線中斷後以同一把冪等鍵確認，不重複入帳。
- AI 助理：預設使用系統 AI；已聲明 18 歲以上者可填自己的 OpenAI、Claude、Gemini 或 Grok 金鑰。金鑰只存在輸入框，送出後清空，不寫入裝置。切換來源後要重新同意。
- 拒絕 AI 仍可手動記帳、管理訂閱與閱讀固定教材。

## 手機權限

| 權限 | 平台 | 何時詢問 | 用途 |
|---|---|---|---|
| 通知 | iOS、Android 13+ | 使用者在設定開啟「訂閱提醒」時 | 續訂前一天 09:00 本機通知；內容不含名稱與金額 |
| 網路 | Android | 安裝時自動取得 | 連線 API |
| 開機完成 | Android | 安裝時自動取得 | 重開機後恢復提醒 |

不使用相機、相簿、定位、麥克風、通訊錄、廣告識別碼、精準鬧鐘或背景電量豁免。匯出資料透過系統分享面板，不需要儲存權限。Android 為非精準排程，省電模式可能延後送達。

## 本機執行

先啟動根 README 所述的 API，再執行：

```bash
flutter pub get
flutter run -d chrome --web-port=4173 \
  --dart-define=API_BASE_URL=http://localhost:3000/api/
```

`API_BASE_URL` 必須以 `/api/` 結尾，API 的 `ALLOWED_ORIGINS` 要包含 `http://localhost:4173`。

## 品質檢查

```bash
dart format --output=none --set-exit-if-changed lib test integration_test
dart analyze lib test integration_test
flutter test
python3 tool/test_release_readiness.py
python3 tool/test_release_packaging.py
bash tool/build_ios_validation.sh
```

專案路徑含中文時，`flutter analyze` 會因工具本身的問題中斷，請用 `dart analyze`，規則相同。

## 正式打包

兩個平台共用同一份公開設定。先把 `.env.appstore.example` 複製成已忽略的 `.env.appstore.local`，填入正式 API、隱私權、支援網址、客服信箱、營運者與版本號。腳本會先檢查公開服務是否符合設定，不符就停止；它不上傳、不送審。

### iPhone

1. 在 Xcode → Settings → Accounts 登入學生的 Apple 開發者帳號。
2. 把 `ios/Flutter/Signing.local.xcconfig.example` 複製成 `Signing.local.xcconfig`，填入該帳號的 Team ID 與 Bundle ID。這個檔案不提交，換帳號不必改專案檔。
3. 執行 `bash tool/build_ios_release.sh`，產物在 `build/release-ios/`。
4. 用 Transporter 或 Xcode 上傳，先在 TestFlight 實機測試通知、匯出與登入。

### Android

1. 建立自己的上傳金鑰，妥善備份。遺失後要向 Google 申請重設。

   ```bash
   keytool -genkeypair -v -keystore ~/futuremint-upload.jks \
     -alias upload -keyalg RSA -keysize 4096 -validity 10000
   ```

2. 把 `android/key.properties.example` 複製成 `android/key.properties` 並填入路徑與密碼。金鑰檔與設定檔都不提交；使用除錯金鑰時會拒絕打包。
3. 執行 `bash tool/build_android_release.sh`，產物是 `build/release-android/` 內的 AAB。
4. 上傳到 Play Console 的內部測試，啟用 Play App Signing。

商店文案、隱私問卷與雙平台待辦見 [商店資料](../docs/app-store-metadata.md)。

## 測試用 Web 映像

```bash
docker build \
  --build-arg BUILD_ENV=validation \
  --build-arg API_BASE_URL=http://localhost:13000/api/ \
  --build-arg PRIVACY_POLICY_URL=http://localhost:13000/privacy \
  --build-arg SUPPORT_URL=http://localhost:13000/support \
  --build-arg SUPPORT_EMAIL=local-validation@example.invalid \
  --build-arg SERVICE_OPERATOR=FutureMint-local-validation \
  -t futuremint-web .
```

Nginx 監聽 3000，深層連結會回到 `index.html`。`API_BASE_URL` 編譯在產物中，改網址要重新建置。不得把任何金鑰放進 Dart define。

## 其他

- 圖示原稿在 `design/futuremint-ai/assets/app-icon.png`，更換後在 `app/` 執行 `python3 tool/generate_ios_icons.py`。
- iOS 只使用系統 HTTPS，`ITSAppUsesNonExemptEncryption=false`；新增加密套件時要重新評估。
- 年齡、監護人、家庭與寄信規則見 [安全與隱私](../docs/security-and-privacy.md)，實測結果見 [測試證據](../docs/testing-and-evidence.md)。
