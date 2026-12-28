# App Store 繁體中文資料草稿

分類：首次上架資料準備（2026-10-03）。已建立 App Store Connect record `6818587553`（SKU `futuremint-ai-ios`），儲存下列繁中商店欄位、審查備註與使用者指定的登入／既有審查聯絡資料。已設定臺灣免費供應、手動發佈，關閉 Mac／Vision Pro 相容供應；狀態仍為「準備提交」，沒有送審或公開。帳密與私人聯絡資料不保存於 repository。AI、新版後端及簽章待驗收，見 [測試與證據](testing-and-evidence.md)。

## 商店欄位

| 欄位 | 內容 |
|---|---|
| 名稱 | FutureMint AI |
| 副標題 | 記帳、訂閱管理與金錢學習 |
| 主要語言 | 繁體中文 |
| 主要類別 | 教育 |
| 次要類別 | 財經 |
| Bundle ID | `tw.futuremint.futuremintApp` |
| 目前專案版本 | `1.0.0 (1)`；尚無已簽章／處理完成的商店 build |
| 帳號 | 改用學生的 Apple 開發者帳號，需重新建立 App 紀錄與 Bundle ID |
| 支援 URL | 新 API 網址 `/support`（Railway 部署後填入；舊環境為 https://futuremint-ai-api.beioverworked.com/support ） |
| 隱私政策 URL | 新 API 網址 `/privacy`（同上） |
| 關鍵字 | 記帳,預算,零用錢,訂閱,儲蓄,複利,金錢教育,理財學習,收支,學生,目標,虛擬投資 |

### 行銷宣傳文字

從一筆日常支出開始，整理預算、檢視訂閱與學習金錢觀念。用教育情境探索儲蓄與複利，在虛擬投資練習中理解風險。

### 描述

FutureMint AI 陪你從生活中的每一筆收支開始，練習管理預算與理解金錢選擇。

【整理日常收支】
手動記錄收入與支出，查看收支變化與「需要／想要」分類。啟用第三方 AI 並同意資料處理說明後，可用繁體中文輸入消費內容，檢查及修改草稿，再自行確認保存。

【看清訂閱與預算】
管理月繳或年繳訂閱，分開查看訂閱承諾與實際付款。可選擇開啟手機本機續訂提醒；通知需授權，提醒設定需在 App 內同步。

【學習金錢觀念】
透過短篇教材理解預算、消費與風險。AI 功能需另外同意，拒絕 AI 仍可使用符合帳號資格的手動記帳及固定教材。18 歲以上使用者也可以改用自己的 AI 供應商金鑰，費用由自己的帳戶支付。

【探索未來情境】
FutureSeed 以合成路徑呈現儲蓄及複利情境。投資練習場使用延遲行情與虛擬資金，練習理解配置、價格變動及費用。

【自己決定分享】
孩子可自行選擇加入家庭，與家長分享預算、目標及學習摘要；不分享逐筆交易明細。家庭分享、監護人同意與 AI 授權各自獨立。

正式帳號服務面向臺灣 15 歲以上使用者；15–17 歲由家長或法定代理人在 App 內閱讀並勾選同意，不需要監護人 Email。也可使用合成資料的訪客體驗。使用者可匯出自己的資料，並在 App 內刪除帳號。

本 App 不連接銀行、支付或真實證券交易。教育試算及虛擬投資不代表即時報價、投資建議或報酬保證。

## 審查備註草稿

FutureMint AI is a Traditional Chinese financial education and budgeting app intended for Taiwan. It does not connect to banks, process payments, execute real securities trades, or offer guaranteed returns. The investment practice area uses virtual funds and delayed market data; FutureSeed charts are synthetic educational scenarios.

The dedicated review account is supplied in the sign-in fields. Guest mode provides synthetic data without registration. Account services are intended for ages 15+. For ages 15–17, a parent or legal guardian reads the disclosure and confirms on the child’s device; this is a declaration, not identity verification. No guardian email is required.

AI processing requires separate in-app consent showing the current provider and data handling terms. The default provider is OpenAI. Users who declared they are 18 or older may optionally use their own API key from OpenAI, Anthropic or xAI; no key is needed for review and the app does not sell or unlock any digital content through keys. Manual records and fixed learning materials remain available to eligible users who decline AI. Family summary sharing is optional and separate from guardian approval and AI consent.

Account deletion is available in the app settings and requires the current password and confirmation. Renewal notifications are scheduled locally on iPhone after notification permission is granted; no remote push notification service is used.

內部送審前置（未填入 Apple 備註）：新版 API 與 migration 012 上線後，重新驗收審查帳號及 15–17 歲 App 內監護人流程；SMTP 不再是必需條件。仍須驗收目前外部 AI 服務／資料說明及已簽章 iPhone build。

## 隱私與問卷填寫依據

尚未提交 App Privacy 回答。需依正式部署與供應商資料流核對，不能填「不收集資料」。程式保存帳號 Email／帳號 ID、年齡分組、使用者輸入的收支／預算／目標／訂閱、教材進度、虛擬投資與家庭關聯；新的監護人流程只記錄同意方式／狀態，不收集監護人 Email；舊 Email 流程可能保留先前資料。這些資料與帳號關聯，用於 App 功能。來源 IP 與請求紀錄另需按代管平台實際保留方式核對。

Apple 的「其他財務資訊」涵蓋收入等資料；不連銀行不等於不收集財務資訊。可對應的項目包括 Email、User ID、Other Financial Info、Purchase History（自填支出、商家、訂閱及日期需核對此分類）、Other User Content、Product Interaction、Other Data Types，最終選項與用途需逐項對照現行問卷，不以此草稿代替營運者確認。帳號資料多與 User ID 關聯，主要用於 App Functionality；依摘要選課另需按實際資料類別判斷 Product Personalization，不把所有用途一律勾選。

目前程式沒有廣告 SDK／跨 App 廣告追蹤、相片上傳或定位權限；AI 接收方與上游用途仍需核對，不能以「沒有廣告 SDK」推論所有第三方用途。年齡分級由 Apple 問卷產生，服務資格 15+ 不等同商店分級；不得直接猜填分級或兒童類別。

使用者於 2026-10-03 確認公開營運名稱為「FutureMint AI 團隊」，並確認紫色、黃色等角色由團隊使用 ChatGPT 生成，並非學生自繪或第三方下載。來源及 OpenAI 輸出權利條款見 [Design README](../design/README.md)。新 iOS icon 的生成紀錄仍只涵蓋該 icon。年齡問卷可依固定金融教材、不提供使用者互相聊天或一般網頁瀏覽等程式事實回答；家庭摘要及自我年齡／家長聲明不冒充身分驗證或內容家長控制。

參考：[Apple App Privacy Details](https://developer.apple.com/app-store/app-privacy-details/)、[管理 App 隱私權](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy/)。

## 尚待取得與製作

- Apple 協議、Bundle ID 註冊及 App record 已完成；仍需 Apple signing identity、signed build 與 TestFlight。
- 審查聯絡姓名／電話／Email 已依使用者指示沿用 EmoChess；公開營運名稱已由使用者於 2026-10-03 確認為「FutureMint AI 團隊」，ASC 版權欄位已保存為「2026 FutureMint AI 團隊」，production 公開設定仍待同步，並與審查聯絡人分開。
- 已從目前 1.0.0(1) 模擬器版本製作六張 1320×2868 繁中 iPhone 6.9 吋截圖，見 [素材與來源](../design/app-store/README.md)。使用合成訪客資料，原生 PNG 保留，JPEG 無透明通道；已上傳 ASC 並重新載入確認六張，6.5 吋沿用 6.9 吋；仍待最終 signed build 對照。
- 新版 API／migration 與 App 內監護人流程、AI 資料處理條款與功能、通知真機驗收，以及新版審查帳號完整流程。
- 免費價格及臺灣供應已保存；內容權利聲明已保存；仍須 App Privacy、年齡問卷、加密、build 選擇與提交檢查。

## 剩餘人工資料與接續操作（2026-10-04）

使用者已暫停上架流程，待學生確認自行申請的開發者帳號。現有 ASC record 仍屬 MIN HSIEN LI 團隊；後續改用學生團隊時需重新核對 Team、Bundle ID、商店 record 與簽章，既有程式、文案及截圖可沿用。本輪保留現有 Apple 資源，沒有移轉、刪除或送審。

- **Apple 登入與簽章**：Xcode 顯示 MIN HSIEN LI 團隊，Runner 已配置 Automatic signing。使用者已允許建立憑證；2026-10-04 實際建立 Apple Development 時，Apple 回覆登入名稱或密碼不正確。使用者完成重新登入後，Xcode 憑證列表顯示 `Missing Private Key`，本機仍為 0 valid identities，未取得可用本機簽章。既有雲端 Distribution 憑證未撤銷、私鑰未匯出；簽章處理依暫停指示停止，不把 Team 設定視為已簽章。密碼或驗證碼不保存於文件。
- **公開名稱**：名稱已確認為「FutureMint AI 團隊」；ASC 已保存「2026 FutureMint AI 團隊」；本機 App 公開配置已更新並通過格式驗證；production 政策仍待同步。
- **原插圖**：使用者確認紫色、黃色等角色由團隊使用 ChatGPT 生成，非學生自繪或第三方下載；已核對 OpenAI 條款中的輸出權利，詳見 Design README。新 App icon 的生成來源不涵蓋其他角色。
- **年齡問卷**：App 有自行選擇年齡及服務資格門檻，不查驗身分證件；是否依 Apple 當前定義填入「年齡確認」已請營運者確認。問卷尚未保存，不能將準備中的回答視為完成。
- **App Privacy**：程式端收集項目已整理於上節；正式 API／平台請求日誌的欄位、保存期限及供應商處理用途仍待證據。診斷資料與用途分類尚未保存或發布。

2026-10-04 對舊環境的公開配置檢查發現營運名稱不一致，新環境部署時直接填 `FutureMint AI 團隊` 即可，再重跑 `app/tool/check_release_readiness.py`。

Xcode 與 iPhone 17 Pro Max 模擬器已重新開啟；模擬器仍可顯示既有 FutureMint AI 訪客畫面。ASC 起初導向登入且 Chrome 擴充功能視窗阻擋操作；使用者處理後，已重新讀取 FutureMint AI 的 App 資訊頁，確認登入恢復、狀態仍是準備提交。這些恢復操作不代表 signed build、問卷或送審完成。

原先待向量界確認的資料條款已不再需要：系統 AI 於 2026-12-28 改為 OpenAI，公開資料說明見 [外部整合](integrations.md#各家資料處理公開說明的依據)。

內容權利聲明已完成：已核對 TWSE 開放資料 11549 與顯名義務，App 補上「行情資料授權」；使用者確認 AI 角色沒有使用未授權的第三方圖片／知名角色，且團隊同意用於上架。依明確授權在 ASC 保存「是，此 App 具有第三方內容的必要權利」，重新載入確認保留。

## 2026-12-28 更新：學生帳號與雙平台

- 現有商店紀錄屬於另一個開發團隊，且從未發布過版本，不符合 [Apple 的轉移條件](https://developer.apple.com/help/app-store-connect/transfer-an-app/app-transfer-criteria)。需在學生帳號建立新的 App 紀錄與 Bundle ID，文案與問卷依據可沿用。
- 舊截圖是改版前的畫面，送審前要以新版重新製作。
- App 只要求通知權限，且只在使用者開啟訂閱提醒時詢問。隱私問卷要加入「使用者自備的 API 金鑰」屬於帳號相關資料的判斷。
- Google Play 需另外完成：開發者帳號驗證、資料安全表單、內容分級、目標年齡層與內容、隱私權政策網址、刪除帳號網址（可用 API 網址 `/support#delete-account`）、上傳金鑰與 Play App Signing。個人帳號可能需要先完成封閉測試，以 [Play Console 說明](https://support.google.com/googleplay/android-developer/answer/14151465)為準。
