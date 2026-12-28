# FutureMint AI App

Flutter 用戶端支援 iPhone 與 Android 手機，只有直式畫面，沒有平板版。Web 僅供測試。版本與依賴見 [pubspec.yaml](pubspec.yaml)，開發環境與檔案位置見[開發指南](../docs/development-guide.md)。

## 本機執行

以下指令從 `app/` 執行。先依[專案首頁](../README.md)啟動獨立 API，或在登入頁選「先以訪客試用」。

```sh
flutter pub get
flutter devices
flutter run -d chrome --web-port=4173 --dart-define=API_BASE_URL=http://localhost:3000/api/
```

在模擬器或手機上可執行 `flutter run -d <裝置代號>`。Android 模擬器要連電腦上的 API，加上 `--dart-define=API_BASE_URL=http://10.0.2.2:3000/api/`，只有除錯版允許這個 HTTP 位址。實機的 localhost 指向手機本身，連測試服務時用 `--dart-define=API_BASE_URL=https://api.example.invalid/api/` 的格式替換為可連線的 HTTPS 網址。

## 狀態與重試

[路由](lib/app/app_router.dart)保留五個分頁各自的輸入和捲動位置。設定、訂閱、提醒與投資練習可用系統返回鍵退出。登出或登入失效後重設導覽。

[AppController](lib/state/app_controller.dart) 透過 [SessionStore](lib/auth/session_store.dart) 依帳號保存待確認的操作。手機使用安全儲存，測試用 Web 使用瀏覽器偏好儲存，請勿在共用瀏覽器使用真實資料。

- 已送出且結果未明的記帳草稿、訂閱建立與虛擬訂單會保留原內容與冪等鍵。重開後登入同一帳號可再次確認。尚未送出的普通輸入不保證恢復。
- 撤回 AI 同意時，裝置先停用 AI，背景重送直到伺服器確認。重開後也會接續。
- 登出清除登入憑證，待確認操作保留到結果確定，或在本機 App 刪除帳號。若裝置寫入失敗，關閉後可能無法恢復。
- 免費 AI 體驗的說明依帳號記在本機，每個帳號在每台裝置只跳一次。刪除帳號時一併清除。
- 帳號寫入需要連線，沒有通用離線佇列。訪客資料只留在記憶體。詳見[資料與儲存](../docs/data-and-storage.md)。

## 手機權限

| 權限 | 平台 | 取得時機 | 用途 |
|---|---|---|---|
| 通知 | iPhone、Android 13 以上 | 主動開啟訂閱提醒時詢問 | 本機續訂提醒 |
| 網路 | Android | 安裝時自動取得 | API 連線 |
| 接收開機完成事件 | Android | 安裝時自動取得 | 重開機或更新 App 後恢復有效提醒 |

不要求相機、相簿、定位、麥克風、通訊錄、廣告識別碼、精準鬧鐘或背景電量豁免。手機匯出走系統分享面板，不要求儲存權限。提醒時機與限制見[產品規格](../docs/product-spec.md)。

## 檢查

```sh
dart format --output=none --set-exit-if-changed lib test integration_test
dart analyze lib test integration_test tool
flutter test
python3 -m unittest discover -s tool -p 'test_release_*.py'
```

macOS 可執行 `bash tool/build_ios_validation.sh` 檢查未簽章產物。Android 原生測試與真機驗收見[測試指南](../docs/testing.md)。

## 商店打包

使用 Bash、Python 3 和對應平台的開發工具。將 [.env.appstore.example](.env.appstore.example) 複製為 `.env.appstore.local`，填寫正式公開資料。這個檔案由 Shell 載入，含空格的值要加引號。

| 欄位 | 內容 |
|---|---|
| `API_BASE_URL` | 以 `/api/` 結尾的正式 HTTPS 網址 |
| `PRIVACY_POLICY_URL`、`SUPPORT_URL` | 隱私權與支援頁 |
| `SUPPORT_EMAIL`、`SERVICE_OPERATOR` | 客服信箱與「FutureMint AI 團隊」 |
| `APPLE_BUILD_NUMBER`、`ANDROID_BUILD_NUMBER` | 對應商店的建置編號 |
| `APP_LINK_HOST` | 選填。只在開通 ChatGPT 方案連結時填 API 的網域，須與 `API_BASE_URL` 相同。留空時選項不會出現，打包也不需要 Associated Domains |

發布腳本會連線核對公開服務，設定不符就停止。兩平台都在隔離目錄準備發布內容，不會自行上傳或送審。禁止將系統金鑰放進 Dart define 或提交本機簽章檔。

### iPhone

1. 選一種簽章方式，並先登記新的 Bundle ID。
   - App Store Connect API 金鑰：在 `.env.appstore.local` 填 `APPLE_API_KEY_ID` 與 `APPLE_API_ISSUER_ID`，`.p8` 放在 `~/.appstoreconnect/private_keys/`。金鑰需要「管理」權限，由 Apple 在雲端簽章，不必登入 Xcode，也不必登記裝置。這個方式還不支援 `APP_LINK_HOST`。
   - Xcode 帳號：在 macOS 的 Xcode 登入學生的 Apple 開發者帳號，確認團隊及簽章資格。
2. 複製 `ios/Flutter/Signing.local.xcconfig.example` 為同目錄的 `Signing.local.xcconfig`，設定 `DEVELOPMENT_TEAM` 和 `PRODUCT_BUNDLE_IDENTIFIER`。有設定 `APP_LINK_HOST` 時，該 Bundle ID 還要開啟 Associated Domains。
3. 執行 `bash tool/build_ios_release.sh`。從 `build/release-ios/` 對應的建置目錄取得 IPA。
4. 上傳前檢查簽章與版本，透過 TestFlight 驗收登入、通知與匯出。

### Android

1. 以 Android Studio 或 JDK 的 keytool 建立上傳金鑰，存放於專案外並安全備份。
2. 複製 `android/key.properties.example` 為 `android/key.properties`。填寫 `storeFile`、`storePassword`、`keyAlias`、`keyPassword`。相對路徑從 `android/` 起算，發布不得使用除錯金鑰。
3. 執行 `bash tool/build_android_release.sh`。在 `build/release-android/` 對應的建置目錄取得 `futuremint-ai.aab`。
4. 透過 Play Console 設定 Play App Signing，先進行內部測試。雙平台提交條件見[商店資料](../docs/store-listing.md)。

## 測試用 Web

從專案根目錄執行 `docker compose build web` 可依 [Compose 設定](../compose.yaml) 產生驗證映像。
公開網址在建置時寫入，變更後須重建。API 的 `ALLOWED_ORIGINS` 必須包含完整的 Web 來源，含通訊協定和連接埠。
