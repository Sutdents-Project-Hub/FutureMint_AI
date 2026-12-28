# App Store 與 Google Play 商店資料

適用於 FutureMint AI 1.0.0（建置編號 4）的繁體中文商店資料。App Store Connect 已依本文件填寫，尚未送審。Google Play 尚未建立。

## 共用欄位

| 欄位 | 內容 |
|---|---|
| 名稱 | FutureMint AI - 記帳與金錢學習 |
| 副標題／簡短說明 | 一句話記帳，看懂預算與訂閱 |
| 主要語言 | 繁體中文 |
| 類別 | 教育，次要類別為財經 |
| 營運名稱 | FutureMint AI 團隊 |
| 關鍵字 | 零用錢,存錢,收支,儲蓄,複利,理財,學生,大學生,帳本,花費,目標,金錢教育,虛擬投資,訂閱管理,省錢 |
| 支援網址 | API 網站根網址加 `/support` |
| 隱私權政策 | API 網站根網址加 `/privacy` |
| 刪除帳號說明、隱私權選擇 | API 網站根網址加 `/support#delete-account` |

網址使用正式 HTTPS 網站根目錄，不加 `/api/`。部署後須確認未登入也能開啟。名稱與副標題已有的字詞不重複放進關鍵字。

## App Store 供應設定

| 設定 | 內容 |
|---|---|
| 價格 | 免費，沒有 App 內購買 |
| 供應地區 | 只有臺灣，新地區不自動加入 |
| 裝置 | 只有 iPhone。Mac 與 Vision Pro 關閉 |
| 發布方式 | 核准後手動發布 |
| 內容版權 | 含第三方內容且有使用權利，見[權利與素材](#權利與素材) |
| 版權標示 | 2026 FutureMint AI 團隊 |
| 商店圖 | 6.9 吋與 6.3 吋各 6 張，另有頁首圖與搜尋結果圖 |
| 輔助使用標示 | 深色介面、放大文字。只標示實測過的項目，目前是草稿，Apple 要求上架後才能發佈 |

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

FutureMint AI is a Traditional Chinese budgeting and money education app for students in Taiwan. It is an educational tool, not a financial service. It holds no funds, connects to no bank or broker, processes no payments, executes no trades and gives no investment advice. Investment practice uses virtual cash and delayed public market data. FutureSeed uses synthetic scenarios. The app is free, with no in-app purchases, ads or tracking.

HOW TO REVIEW
1. Without an account: tap “先以訪客試用” (try as guest) on the sign-in screen. Sample data runs on the device.
2. With an account: use the credentials in this form. The account is declared 18 or older.
3. AI entry: open Settings (設定) > AI 助理, read the data disclosure and tap 啟用 AI. Then open 記一筆, type 午餐吃便當 100 元 and tap 幫我整理. The app shows a draft and saves only after you confirm.
4. Subscriptions: tap 訂閱 on the home screen. Renewal reminders are optional local notifications. The app uses no remote push service.
5. Account deletion: Settings > 刪除帳號與資料, enter the password and type 刪除帳號.

AI AND PRIVACY
AI is off until the user reads and accepts a disclosure naming the provider, model and data sent. OpenAI is the default and is free for 30 days after sign-up. Users can withdraw consent at any time. Those who decline AI can still enter records manually and read lessons. Users who declare they are at least 18 may use their own key from an enabled provider. Keys do not unlock paid content, the app does not sell AI access, and no key is needed for review.

AGE
Accounts are for ages 15 and up. For ages 15–17, a parent or legal guardian reads and confirms a declaration on the user's device. This step does not verify identity or require a guardian email address. Family summary sharing is optional and separate from both AI and guardian consent.

## 隱私權與資料安全問卷

答案依[資料與儲存](data-and-storage.md)、[安全與隱私](security-and-privacy.md)及 `/privacy` 頁面填寫。以下全部標為「與使用者身分連結」，沒有任何一項用於追蹤或廣告。

| App Store 資料類型 | 實際內容 | 用途 |
|---|---|---|
| 電子郵件地址 | 登入 Email | App 功能 |
| 使用者識別碼 | 帳號編號 | App 功能 |
| 其他財務資訊 | 收入、支出、預算、目標與虛擬訂單 | App 功能、產品個人化 |
| 購買記錄 | 使用者自己記錄的消費、商家與訂閱 | App 功能、產品個人化 |
| 其他使用者內容 | 送交 AI 的記帳文字與提問 | App 功能 |
| 產品互動 | 教材進度與 AI 使用次數 | App 功能、產品個人化 |
| 其他診斷資料 | 來源 IP 與請求紀錄 | App 功能 |
| 其他資料類型 | 年齡區間、同意紀錄、家庭關聯與加密的自備 AI 憑證 | App 功能 |

App Store 問卷已發佈。新增或移除保存欄位、處理者或用途時，要同時更新問卷與 `/privacy`。App 內監護人聲明不收集監護人信箱，舊寄信流程可能保有既有資料。App 沒有相片上傳與定位功能。

參考 [Apple App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/) 和[管理 App 隱私權](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/)。Google Play 資料安全表單須另行填寫。

## 年齡分級

App Store 問卷的內容項目全部填「無」或「否」：沒有賭博、使用者間聊天、約會、位置分享、公開的使用者內容或不受限的網頁瀏覽。正式帳號只開放 15 歲以上，因此把分級手動提高為 16+，iOS 26 之前的系統顯示為 17+。15 歲的使用者仍可註冊，但裝置若設有年齡限制，可能無法下載。

帳號資格不等同商店分級，自行聲明及家庭摘要也不能當作身分查驗或家長內容控制。Google Play 的分級與目標年齡層另行填寫。

## 權利與素材

角色與圖示的生成來源、使用權利及限制見[設計文件](../design/README.md)。證交所[資料集 11549](https://data.gov.tw/dataset/11549) 依[政府資料開放授權條款第 1 版](https://data.gov.tw/license) 顯名，保留 App 中的「行情資料授權」及非背書說明。此範圍不涵蓋其他即時行情。

## 送審前檢查

- [ ] 確認公開頁、客服、刪除流程與正式環境一致。用專用合成審查帳號驗收，憑證及聯絡資料只填商店私密欄位。
- [ ] 核對服務資格、家庭退出、AI 同意與撤回、金鑰管理、匯出及帳號刪除。依[測試指南](testing.md)在兩平台完成簽章版及真機通知驗收。
- [ ] 審查帳號要在送審前才註冊，或調高 `AI_GIFT_DAYS`，避免審查時 AI 已到期。啟用 ChatGPT 連結後，在商店描述與審查備註補上說明並提供測試方式。
- [x] App Store 的名稱、說明、關鍵字、商店圖、分類、價格、供應地區、年齡分級與審查備註已填寫。商店圖規格見[商店圖說明](../design/app-store/README.md)，Android 另拍。
- [x] 發佈 App Store 隱私權問卷。
- [x] 在「商務」完成歐盟數位服務法宣告，選擇「不是貿易商，或不打算在歐盟發佈」。日後若要在歐盟供應，須重新評估。Apple 要求不在歐盟供應的帳號也要宣告，見[說明](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements/)。
- [x] 審查資訊已填入聯絡人，[審查備註](#審查備註)已更新成本文件的版本。Apple 要求先有聯絡人才能修改備註。
- [ ] 註冊審查帳號，並把密碼填入審查資訊。
- [ ] 上架後發佈輔助使用標示。
- [ ] 1.0.0（4）在真機完成 TestFlight 驗收，並確認 App 在 iPad 相容模式能正常操作。iOS 的 `ITSAppUsesNonExemptEncryption` 為 false，依賴改變時重新判斷。
- [ ] Google Play 完成開發者驗證、上傳金鑰、Play App Signing、資料安全、內容分級、目標年齡與刪除網址。依 [Play Console 說明](https://support.google.com/googleplay/android-developer/answer/14151465) 確認個人帳號的封閉測試要求。
- [ ] 送審前重新核對版本、供應範圍、審查備註、發布方式與選用的建置版本。
