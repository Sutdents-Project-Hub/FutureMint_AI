# FutureMint AI Design System

本資料夾是 FutureMint Flutter Client 的非執行型設計支援資產，沒有 package manager、runtime 或獨立部署生命週期，因此不列入 Student Project Profile 的 executable components。

## 權威文件

- [MASTER.md](futuremint-ai/MASTER.md)：全域色彩、字體、間距、元件、響應式、動態、狀態與可及性規範。
- [App Store 截圖](app-store/README.md)：繁中 iPhone 6.9 吋原始截圖、上傳素材、來源與驗證界線。
- 若未來建立 `futuremint-ai/pages/<page>.md`，頁面 override 只覆蓋該頁明確列出的規則，其餘仍以 `MASTER.md` 為準。

## 與程式碼的關係

- Flutter tokens 與 Material theme 位於 `app/lib/design/`。
- `soft_components.dart` 提供 `SoftCard`、`SectionCard`、`GroupedList`、`IconTile`、`NoticeCard`、`EmptyState` 等共用元件；`app/lib/shared/app_page.dart` 的 `AppPage` 是唯一頁面外框。插圖位於 `app/assets/images/`，全部是本機 WebP，不依賴遠端圖片或字型。
- 新畫面先重用既有 semantic colors、type scale、spacing 與 components，不自行新增近似 token。
- 規範與實作改變時必須同步兩邊；不得只改文件或只改 UI，造成交接內容漂移。
- 2026-12-28 依使用者要求全面改版，規則已整併進 `MASTER.md`，先前逐次補充的版面說明不再適用。

淺色與深色都是正式主題。一般卡片以表面深淺與細框區隔，不使用發光效果或大量陰影。

`app/assets/images/` 的角色插圖來源依使用者 2026-10-03 確認：紫色、黃色等角色由團隊使用 ChatGPT 生成；它們不是學生自繪，也不是從第三方下載。依 [OpenAI 使用條款](https://openai.com/policies/row-terms-of-use/) 的 Content 條款，使用者與 OpenAI 之間的生成輸出權利歸使用者；團隊依此提供 App 使用。此紀錄不宣稱獨占著作權或保證不存在第三方權利。使用者另確認沒有使用未獲授權的他人圖片／知名角色，且團隊同意用於 App 上架。未提供的原始生成日期與逐張提示不另行杜撰。2026-12-28 將原 PNG 去除透明留白、置中並轉為 512px WebP，內容未重新繪製；原始 PNG 保留在 Git 歷史。App Store 使用狀態見 [上架素材與來源](app-store/README.md)。

## iPhone App icon（2026-10-01）

- 使用者核准替換 iOS icon；原稿為 [app-icon.png](futuremint-ai/assets/app-icon.png)，由 Codex 內建 imagegen 依本專案品牌方向產生，沒有使用第三方圖片或商標作為輸入。
- 視覺為靛紫滿版背景、暖金幣及象牙白／淡紫嫩芽，表達預算、儲蓄與學習。原稿保留完整方形、不透明背景，圓角由 iOS 呈現。
- 在 `app/` 執行 `python3 tool/generate_ios_icons.py`，使用 macOS `sips` 按現有 `AppIcon.appiconset/Contents.json` 輸出全部尺寸；1024px 項目亦由同一原稿產生。
- 本次範圍為 iOS launcher icon；App 內畫面、Web／Android 原有向量品牌與啟動畫面沿用既有資產。其他角色的來源確認與權利查核不因本次生成而完成。
- 生成提示：FutureMint 青少年金錢教育與預算教練的單一方形 App icon；置中的金幣與雙葉嫩芽整合標記，靛紫 `#6D5BD0` 滿版背景，暖金色、象牙白與淡紫色，清楚輪廓及柔和立體陰影，縮小至 60px 可辨識；無文字、貨幣符號、數字、商標、水印、手機 mockup、外框、預先圓角或透明角落。
- 完整 imagegen 提示存於 [app-icon.prompt.txt](futuremint-ai/assets/app-icon.prompt.txt)。生成原稿為 1254×1254，尺寸輸出由腳本負責，沒有對原稿重新繪製。

## 人工品質檢查

`mascot_peek_purple_level.webp` 由內建 imagegen 以團隊原有角色為參考整理而成，編修提示見 [learning-mascot.prompt.txt](futuremint-ai/assets/learning-mascot.prompt.txt)；原始生成日期未提供。

- 375px、768px、1024px、1440px 與 landscape 不溢位。
- 左側導覽以外的寬度達 900dp 時，首頁使用雙欄；表單與閱讀內容維持聚焦寬度。
- 標題、卡片、滑桿與底部按鈕對齊同一條左右邊界；插圖不得遮住文字、數值、表單或操作。
- 窄寬或 130% 以上字級時，多選項切換控制項應改為可換行的 chips／buttons，不能強迫所有項目維持單列。
- 亮／暗主題 body text 對比至少 4.5:1，狀態不只靠顏色表達。
- 互動目標至少 48×48dp，Web focus 清楚，鍵盤順序合理。
- 200% text scale、reduced motion、loading／empty／error／網路不可用／disabled 狀態可用。
- API 失敗不得靜默切換成合成資料；訪客模式必須由使用者明確選擇，並固定標示資料不會儲存。

手機寬度的亮／暗主題與 200% 字級溢位由 `app/test/features/mobile_layout_test.dart` 自動檢查；目前沒有自動化 design build；實測證據記錄於 [docs/testing-and-evidence.md](../docs/testing-and-evidence.md)。
