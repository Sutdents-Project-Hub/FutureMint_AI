# 商店截圖

**這六張圖是改版前的畫面，送審前須重拍。** 原圖來自 iPhone 17 Pro Max 模擬器的繁體中文訪客模式，使用合成資料，未登入真實帳號或呼叫外部 AI。角色來源及權利見[設計文件](../README.md)。

[原始 PNG](zh-Hant/iphone-6.9/) 與 [JPEG](zh-Hant/iphone-6.9/upload/) 均為 1320 × 2868 像素，供 iPhone 6.9 吋版面參考。

| 檔名主體 | 畫面 |
|---|---|
| `01-budget-overview` | 預算首頁 |
| `02-spending-analysis` | 收支與需要／想要分析 |
| `03-review-entry` | 記帳草稿 |
| `04-subscription-tracking` | 訂閱追蹤 |
| `05-learning-roadmap` | 學習路線 |
| `06-futureseed-scenarios` | FutureSeed 試算 |

## 重拍與輸出

1. 用待送審介面及合成資料重走各情境。分別擷取 iPhone 與 Android 畫面，保留資料來源及訪客提示。
2. iPhone 在 Simulator 使用 Save Screen，保留原始 PNG。從 `zh-Hant/iphone-6.9/` 執行下列指令轉檔，保留尺寸與構圖。

```sh
mkdir -p upload
for file in *.png; do
  sips -s format jpeg -s formatOptions 100 "$file" --out "upload/${file%.png}.jpg"
done
```

3. 對照 [Apple 截圖規格](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/) 與各商店實際欄位，逐張確認無透明通道、個資、憑證或真實交易。不得以舊圖代替新版驗收。
