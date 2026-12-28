# App Store 與 Google Play 商店資料

適用於 FutureMint AI 1.0.0（建置編號 1）的繁體中文送審草稿。尚未送審。上傳時依各商店欄位及實際建置編號調整。

## 共用欄位

| 欄位 | 內容 |
|---|---|
| 名稱 | FutureMint AI |
| 副標題／簡短說明 | 記帳、訂閱管理與金錢學習 |
| 主要語言 | 繁體中文 |
| 類別建議 | 教育，次要類別為財經 |
| 營運名稱 | FutureMint AI 團隊 |
| 關鍵字 | 記帳,預算,零用錢,訂閱,儲蓄,複利,金錢教育,理財學習,收支,學生,目標,虛擬投資 |
| 支援網址 | API 網站根網址加 `/support` |
| 隱私權政策 | API 網站根網址加 `/privacy` |
| 刪除帳號說明 | API 網站根網址加 `/support#delete-account` |

網址使用正式 HTTPS 網站根目錄，不加 `/api/`。部署後須確認未登入也能開啟。

## 宣傳文字

從一筆日常支出開始，整理預算、檢視訂閱與學習金錢觀念。用教育情境探索儲蓄與複利，在虛擬投資練習中理解風險。

## 商店描述

FutureMint AI 陪你從生活中的每一筆收支開始，練習管理預算與理解金錢選擇。

**整理日常收支**

手動記錄收入與支出，查看收支變化與「需要／想要」分類。同意資料處理說明並啟用第三方 AI 後，可用繁體中文輸入消費內容，檢查及修改草稿，再自行確認保存。

**看清訂閱與預算**

管理月繳或年繳訂閱，分開查看固定支出與實際付款。可選擇開啟手機本機續訂提醒，通知需授權，提醒設定需在 App 內同步。

**學習金錢觀念**

透過短篇教材理解預算、消費與風險。AI 功能需另外同意，拒絕 AI 仍可使用符合帳號資格的手動記帳及固定教材。慶祝上架，每個帳號可免費使用 AI 30 天，不用設定金鑰。已聲明年滿 18 歲的使用者也可以選用自己的 AI 供應商金鑰。

**探索未來情境**

FutureSeed 以合成路徑呈現儲蓄及複利情境。投資練習場使用延遲行情與虛擬資金，練習理解配置與價格波動。

**自己決定分享**

孩子可自行選擇加入家庭，與家長分享預算、收支、訂閱及目標進度等摘要，不分享逐筆交易明細。家庭分享、監護人同意與 AI 授權各自獨立。

正式帳號服務面向臺灣 15 歲以上使用者。15–17 歲由家長或法定代理人在 App 內閱讀並勾選同意，不需要監護人信箱。也可使用合成資料的訪客體驗。使用者可匯出自己的資料，並在 App 內刪除帳號。

本 App 不連接銀行、支付或真實證券交易。教育試算及虛擬投資不代表即時報價、投資建議或報酬保證。

## 審查備註

FutureMint AI is a Traditional Chinese budgeting and financial education app for Taiwan. It does not connect to banks, process payments or execute securities trades. Investment practice uses virtual funds and delayed market data. FutureSeed uses synthetic scenarios.

Select “先以訪客試用” on the sign-in screen to explore sample data without registration. Use the dedicated credentials in the review form to test account features. Account services are for ages 15 and up. For ages 15–17, a parent or legal guardian reads and confirms a declaration on the user's device. This step does not verify identity or require a guardian email address.

AI requires separate consent to the displayed provider and data handling terms. OpenAI is the default and is included free of charge for 30 days after sign-up. The app does not sell AI access. Users who declare they are at least 18 may use their own key from an enabled provider. No personal API key is required for review. Keys do not unlock paid content. Eligible users can decline AI and still enter records manually and read lessons. Family summary sharing is optional.

To delete the account, open Settings (設定), select 刪除帳號與資料, enter the current password and type 刪除帳號 to confirm. Renewal reminders are scheduled locally on the phone with permission. The app uses no remote push service.

## 隱私權與資料安全問卷

以[資料與儲存](data-and-storage.md)、[安全與隱私](security-and-privacy.md)、[外部整合](integrations.md)及正式服務設定逐項填寫。帳號資料與使用者識別碼相關，不能概括填為「不收集資料」。

| 實際資料 | 待核對欄位或用途 |
|---|---|
| 電子郵件、帳號識別碼、年齡組別、同意紀錄 | Email、User ID、帳號管理與服務資格 |
| 收入、預算、目標、支出、商家、訂閱與虛擬訂單 | Other Financial Info、Purchase History、App Functionality |
| 問答輸入、教材進度、回饋與家庭關聯 | Other User Content、Product Interaction、Product Personalization |
| 使用者自備金鑰、供應商與模型，以及啟用後的 ChatGPT 授權憑證 | 帳號關聯資料、驗證與服務連線 |
| 來源 IP、平台連線與診斷紀錄 | 正式環境實際欄位、用途與保存期限 |

App 內監護人聲明不收集監護人信箱，舊寄信流程可能保有既有資料。無廣告追蹤、相片上傳及定位功能。仍須核對第三方 AI 接收範圍、平台日誌、傳輸保護、資料分享及刪除機制。

參考 [Apple App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/) 和[管理 App 隱私權](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/)。Google Play 資料安全表單須另行填寫。

## 年齡分級

依固定金融教材、AI 問答、模擬交易及外部連結回答問卷。沒有使用者間即時聊天或一般網頁瀏覽功能。帳號資格 15 歲以上不等同商店分級。自行聲明及家庭摘要不能當作身分查驗或家長內容控制。各商店分級與目標年齡層須另行確認。

## 權利與素材

角色與圖示的生成來源、使用權利及限制見[設計文件](../design/README.md)。證交所[資料集 11549](https://data.gov.tw/dataset/11549) 依[政府資料開放授權條款第 1 版](https://data.gov.tw/license) 顯名，保留 App 中的「行情資料授權」及非背書說明。此範圍不涵蓋其他即時行情。

## 送審前檢查

- [ ] 確認公開頁、客服、刪除流程與正式環境一致。用專用合成審查帳號驗收，憑證及聯絡資料只填商店私密欄位。
- [ ] 核對服務資格、家庭退出、AI 同意與撤回、金鑰管理、匯出及帳號刪除。依[測試指南](testing.md)在兩平台完成簽章版及真機通知驗收。
- [ ] 審查帳號要在送審前才註冊，或調高 `AI_GIFT_DAYS`，避免審查時 AI 已到期。啟用 ChatGPT 連結後，在商店描述與審查備註補上說明並提供測試方式。
- [ ] 舊截圖為改版前畫面，依[截圖說明](../design/app-store/README.md)重拍雙平台素材，確認內容權利。
- [ ] Apple 使用學生開發者帳號建立 App 紀錄與新 Bundle ID，核對[轉移條件](https://developer.apple.com/help/app-store-connect/transfer-an-app/app-transfer-criteria)、簽章、TestFlight、隱私、加密及年齡問卷。iOS 的 `ITSAppUsesNonExemptEncryption` 為 false，依最終依賴重新判斷。
- [ ] Google Play 完成開發者驗證、上傳金鑰、Play App Signing、資料安全、內容分級、目標年齡與刪除網址。依 [Play Console 說明](https://support.google.com/googleplay/android-developer/answer/14151465) 確認個人帳號的封閉測試要求。
- [ ] 核對版本、價格、臺灣供應範圍、裝置支援、審查備註與發布方式，再選擇建置版本。
