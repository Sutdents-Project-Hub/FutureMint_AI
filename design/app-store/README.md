# 商店宣傳圖

六張圖由標題、角色與實際 App 畫面組成。手機裡的畫面是 iPhone 模擬器截圖，用本機 API 與合成帳號拍攝，沒有真實帳號、交易或外部 AI。角色來源及權利見[設計文件](../README.md)。

| 上傳檔名 | 標題 | 使用畫面 |
|---|---|---|
| `01-coach` | 你的第一位金錢教練 | `01-budget-overview` |
| `02-quick-entry` | 一句話就記好一筆 | `03-review-entry` |
| `03-spending` | 錢花去哪一眼看懂 | `02-spending-analysis` |
| `04-subscriptions` | 每個訂閱都記得住 | `04-subscription-tracking` |
| `05-lessons` | 3 分鐘認識一個觀念 | `05-learning-roadmap` |
| `06-future` | 每月存一點未來差多少 | `06-futureseed-scenarios` |

| 尺寸 | 原始截圖 | 上傳檔 | 像素 |
|---|---|---|---|
| 6.9 吋 | [iphone-6.9](zh-Hant/iphone-6.9/) | [upload](zh-Hant/iphone-6.9/upload/) | 1320 × 2868 |
| 6.3 吋 | [iphone-6.3](zh-Hant/iphone-6.3/) | [upload](zh-Hant/iphone-6.3/upload/) | 1206 × 2622 |

## 修改與輸出

標題、顏色與角色位置在 [compose.html](compose.html)。在 macOS 執行 `./render.sh`，會用 Google Chrome 重新輸出兩種尺寸的 JPEG。需要網路載入 Google Fonts 的 [Chiron GoRound TC](https://fonts.google.com/specimen/Chiron+GoRound+TC)（SIL Open Font License）。

App 畫面改變時，用合成資料在兩種模擬器重拍，以相同檔名覆蓋原始截圖後再輸出。上傳前對照 [Apple 截圖規格](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)，逐張確認：

- 標題說的功能在該畫面看得到，不誇大 AI 或報酬。
- 角色沒有遮住主要數字，未來試算保留「不代表實際報酬」說明。
- 沒有透明通道、個資、憑證、真實交易或第三方商標。

這些圖只適用 iPhone，Android 需另拍畫面。
