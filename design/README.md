# 介面與品牌素材

[設計規範](futuremint-ai/MASTER.md) 定義明暗主題、排版、響應式行為與可及性。Flutter 對應實作在 [lib/design](../app/lib/design/) 及 `app/lib/shared/app_page.dart`。調整共用規則時，請同步規範、元件與版面測試。此目錄不獨立部署。

## 角色插圖

[App 插圖](../app/assets/images/)與[商店宣傳圖](app-store/art/)使用同一套團隊角色。使用位置與規則見[設計規範](futuremint-ai/MASTER.md#插圖角色)。

- `mascot_yellow`、`mascot_orange` 由團隊使用 ChatGPT 生成，是角色的原始造型，沒有完整的提示紀錄。
- `brand_mark` 與 `crew_welcome`、`crew_learn_peek`、`crew_gift`、`crew_offline`、`crew_mail`、`crew_family`、`crew_goal`、`crew_all_clear` 由 Codex 內建 imagegen 參考團隊既有角色與 App 圖示生成，提示全文、參考圖與後製見[紀錄](futuremint-ai/assets/app-art.prompt.txt)。
- `crew_write`、`crew_analyze`、`crew_remind`、`crew_grow` 由同名商店宣傳圖縮成 512 像素。

團隊確認未使用未授權圖片或知名角色，並同意作為 App 與商店素材。這些角色並非學生手繪或第三方下載。舊版角色與圖示已移除，保留在 Git 歷史。

[商店宣傳圖角色](app-store/art/) 由 Codex 內建 imagegen 參考上述既有角色生成，提示全文、參考圖與後製見[紀錄](app-store/art/store-art.prompt.txt)。

## iPhone 圖示

[方形原稿](futuremint-ai/assets/app-icon.png) 由 Codex 內建 imagegen 依[品牌提示](futuremint-ai/assets/app-icon.prompt.txt) 生成，未以第三方圖片或商標為輸入。使用不透明的靛紫背景、金幣與嫩芽，圓角由系統套用。

在 macOS 的 `app/` 執行 `python3 tool/generate_ios_icons.py`。[腳本](../app/tool/generate_ios_icons.py) 檢查方形 RGB PNG，依 iOS 圖示目錄的 `Contents.json` 用 `sips` 輸出各尺寸。此腳本只處理 iOS 圖示。

## 使用權利

依 [OpenAI 使用條款](https://openai.com/policies/row-terms-of-use/) 的 Content 條款，在使用者與 OpenAI 之間，輸出權利歸使用者。這項來源紀錄不保證獨占著作權，也不能排除第三方權利。商店使用方式見[截圖說明](app-store/README.md)。
