# 外部整合與 AI

## 整合狀態

| 整合 | 已實作 | 已驗證 | 尚未驗證 |
|---|---|---|---|
| OpenAI（系統預設） | Responses API、結構化輸出、`store:false`、逾時／429／拒答處理 | 假連線測試 | 真實金鑰、額度、內容品質與延遲 |
| Claude／Gemini／Grok／OpenAI（自備金鑰） | 各家連線、金鑰驗證、加密保存、切換與重新同意 | 假連線與 PostgreSQL 測試；以假金鑰連到 OpenAI、Claude、Grok 官方主機，都正確回報金鑰無效 | 四家真實金鑰、生成內容與模型權限；Gemini 條款限制 |
| PostgreSQL | accounts／sessions／profiles／events／lessons repository、migration、idempotency | PostgreSQL 17 本機容器與 API 重啟持久化 | Railway 私有連線、備份還原、正式容量 |
| Railway | 專案已建立；環境變數範本與部署步驟 | MCP 可讀寫專案並建立服務 | GitHub 來源、部署、網域、資料庫與完整主線 |
| Coolify | Dockerfile、health check、變數範本 | 舊版曾部署成功 | 本次改版未部署，需先更新變數 |
| GitHub | private repository `main`、`.github/workflows/ci.yml` CI | 基線 `af7a5df` CI 成功：122 API／121 Flutter、未簽章 iOS 與 images | 本輪新狀態尚未執行遠端 CI；Auto Deploy 新狀態待驗收 |
| 家庭帳號 | PostgreSQL family groups／members、邀請碼與摘要權限 | InMemory／PostgreSQL repository 契約與 service tests | 尚未做 production 多帳號實機驗收；已實作更新／停用，未提供家庭所有權轉移 |
| 15–17 歲監護人聲明 | `GET /api/service-policy` 回報 `guardianConsentMethod=in-app`；登入本人呼叫 `/api/privacy/guardian-consent/in-app`；SMTP disabled 可用 | 本機 API／Flutter 測試 | App 內聲明不驗證法定代理人身分；新版本尚待部署與外部流程驗收 |
| 第三方 AI 同意 | App 內 disclosure、啟用／撤回、versioned PostgreSQL state、AI route server gate | Auth／HTTP／Flutter unit 與 widget tests | 正式環境完整流程 |
| TWSE 市場資料 | 官方 OpenAPI adapter、timeout、schema、15 分鐘 cache、明確 fallback | 本機實際取得 2026-07-14 每日成交快照 | 正式環境對外連線、上游可用性與長期欄位穩定性 |
| 虛擬投資 | 教學標的、虛擬買賣、持倉／成本／配置／訂單、事件骰子 | API／Flutter tests、PostgreSQL 重啟持久化 | 不含即時行情、配息、手續費、公司行動或真實成交撮合 |

## AI 供應商

### 選用模型（2026-12-28 查證官方文件）

| 供應商 | 用途 | 推薦模型 | 其他可選 |
|---|---|---|---|
| OpenAI | 系統預設、自備金鑰 | `gpt-6-luna` | `gpt-6.1-terra`、`gpt-6.2-sol` |
| Anthropic Claude | 自備金鑰 | `claude-haiku-5-5` | `claude-sonnet-5-6`、`claude-opus-5-6` |
| Google Gemini | 自備金鑰 | `gemini-3.5-flash-lite` | `gemini-3.8-flash` |
| xAI Grok | 自備金鑰 | `grok-4.7` | `grok-4.3` |

- 選 `gpt-6-luna` 的理由：本服務只做短文整理與教材選題，它支援結構化輸出，牌價每百萬 token 輸入 US$0.10、輸出 US$0.50，是三個可選 OpenAI 模型中最低的。
- 舊的 `gpt-4o-mini`、`gpt-4o`、`gpt-4.1` 系列將於 2027-01-14 停用，已從允許清單移除。
- 量界智算已移除。`AI_PROVIDER=liangjie` 會停止啟動，不會默默改用別家；歷史紀錄仍可讀取。
- 模型清單與資料說明以 `backend/src/config/providerPolicies.ts` 為準。新增模型前先查官方文件並補測試。

### 共用規則

- 主機固定寫在程式內，不接受自訂網址，也不跟隨轉址：`api.openai.com`、`api.anthropic.com`、`generativelanguage.googleapis.com`、`api.grok.com`（xAI 官方文件的現行主機）。
- 四家共用提示詞、範圍過濾、輸出 schema 與繁體中文檢查，差別只有連線方式。送出前轉成各家都支援的 schema，回來再用原本的 Zod 規則嚴格驗證。
- 單次操作共用總時限（預設 12 秒），最多兩次嘗試，429 與格式修復都算在內。
- 不記錄提示詞、原文、金鑰或供應商回應。
- 教育功能只選擇教材編號，正文來自受控教材。

### 自備金鑰

- 限已聲明 18 歲以上且符合服務資格的帳號，執行時會再次檢查。
- 儲存前先向供應商驗證金鑰與模型，再以 AES-256-GCM 加密；加密時綁定帳號與供應商，搬到別的帳號無法解開。
- 回應、日誌、錯誤與資料匯出都不含金鑰，只顯示末四碼。刪除帳號時一併刪除。
- 金鑰失效或額度不足時直接告知使用者，不改用系統金鑰。
- `AI_BYOK_PROVIDERS` 可個別停用供應商；沒有設定加密金鑰時整個功能停用。

### 各家資料處理（公開說明的依據）

| 供應商 | 官方說法摘要 | 來源 |
|---|---|---|
| OpenAI | API 資料預設不訓練；濫用監測紀錄最多 30 天 | [Your data](https://developers.openai.com/api/docs/guides/your-data) |
| Anthropic | 商用 API 預設不訓練；一般 30 天內刪除，另有例外 | [保存](https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data)、[訓練](https://privacy.claude.com/en/articles/7996868-is-my-data-used-for-model-training) |
| Google | 免費方案內容可能用於改善產品並由人工審閱；付費方案不用於改善產品；使用者須滿 18 歲，且不得用於可能由未滿 18 歲者使用的 App | [Terms](https://aistudio.google.com/docs/terms) |
| xAI | 未經明確許可不訓練；請求與回覆保存 30 天後刪除 | [Security FAQ](https://docs.grok.com/developers/faq/security) |

這是供應商公開說法，不是本專案的保證。Gemini 的條款限制需在上線前處理，見 [部署說明](deployment.md#3-ai-供應商)。

## Deterministic demo provider

`AI_PROVIDER=demo` 用於：

- 本機無網路展示。
- 可重現 unit／integration tests。
- 30-case 合成繁中 regression evaluation。

它不是真實模型，也不是登入模式的自動備援。30/30 的結果不能當成模型準確率。

## PostgreSQL

API 只透過 parameterized SQL 存取 PostgreSQL。`DATABASE_URL` 只放 API runtime secret，資料庫不開公網連線，也不把連線字串貼到群組或文件。

## 市場資料與模擬交易

- [臺灣證券交易所 OpenAPI](https://openapi.twse.com.tw/) 的 `/v1/exchangeReport/STOCK_DAY_ALL` 提供每日成交統計，不需在 Client 或 API 設定市場資料金鑰。本專案只取內建五個跨產業教學標的，保留來源日期，並在 API 記憶體快取 15 分鐘。
- 2026-10-03 核對政府資料開放平臺[資料集 11549](https://data.gov.tw/dataset/11549)：同一個股日成交資料採[政府資料開放授權條款第 1 版](https://data.gov.tw/license)，可用於產品但需顯名。Client 行情來源區的「行情資料授權」提供機關、資料集、年份、條款網址及非背書說明；不將此授權擴大到即時行情或其他來源。
- 來源逾時、HTTP 失敗或 schema 改變時，API 回傳明確標示 `educational-snapshot` 的版本化快照；Client 同時顯示來源與「降級資料」，不把舊值當成即時行情。
- 虛擬訂單只更新 FutureMint 自己的 PostgreSQL／記憶體資料，不送往證交所、券商或任何 paper-trading account。程式驗證現金、持有數量與 idempotency，骰子只從版本化事件牌組選出學習題目。

其他研究：

- [Alpaca Paper Trading](https://docs.alpaca.markets/us/docs/paper-trading) 可提供模擬帳戶與交易 API，但仍需帳號與 API credentials；paper execution 也不等同真實成交。
- [Alpaca Market Data](https://docs.alpaca.markets/us/docs/about-market-data-api) 的 Basic 計畫主要提供 IEX 資料，資料範圍與正式市場完整行情不同。
- [Alpha Vantage](https://www.alphavantage.co/documentation/) 提供長期日線與多種技術資料，但需要 API key，部分即時／完整資料受 entitlement 或付費方案限制。
- Flutter 圖表使用 [fl_chart](https://pub.dev/packages/fl_chart)（MIT）在 Client 呈現本專案自行計算的資料，不由套件提供市場或金融邏輯。

目前需求不要求即時走時或真實下單，因此不接 Alpaca 或 Alpha Vantage。FutureSeed 繼續使用 `education-scenarios-2026-07-v1` 合成報酬路徑；投資練習場才使用 TWSE 延遲日資料。若未來增加歷史 K 線或海外市場，仍須由 server-side adapter 處理 cache、授權／歸因、延遲標示與 deterministic fixture，不可讓 Client 持有 key。

## Private GitHub 自動部署

Railway 與 Coolify 都透過各自的 GitHub App 讀取 `FutureMint_AI`，只授權這一個 repository。推送 `main` 會觸發已連線且開啟自動部署的服務；資料庫不從 GitHub 建置。設定步驟見 [部署說明](deployment.md#11-github-來源)。

## 明確不整合

不整合支付、銀行、電子發票、證券下單、Apple Pay、LINE Pay、SMS、圖片上傳／OCR 或真實未成年人金融服務。TWSE OpenAPI 只提供公開延遲行情，不會建立真實證券帳戶或交易。主辦方 Azure 關閉後，runtime 也不再依賴任何 Azure service。

## SMTP 與教育選題更新

SMTP adapter 已實作 TLS、一次性驗證／密碼重設信與 sanitized error；只以 fake mailer 測試，沒有寄出真實信件。正式 mail host／sender、DNS SPF／DKIM／DMARC、送達率、帳號權限及費用仍待確認。

AI 整理的金額需使用者確認。公開 `/privacy` 列出系統預設與四家供應商的資料說明，未確認不得發布。

## 共用請求門檻

系統 AI 經共用門檻：台北每日每人 30 次、全站 300 次，同時最多 5 個。自備金鑰不計入全站額度，每人每日上限 200 次，仍受並行限制。PostgreSQL 原子計數跨 API instance 共用，額度確認失敗時阻擋請求。Client AI 逾時 20 秒，其餘 12 秒。

拒絕／撤回 AI 授權或目前唯讀時，學習頁可經 `/api/education/catalog` 讀取固定受控教材；不產生外部 AI 請求。Catalog 不含個人摘要，完成標記僅在當前 Client 記憶體，不保存於帳戶；AI 個人化選題仍需當前資格及授權。

## 簡化部署的整合開關

SMTP 為部署可選項；未填／disabled 時開放註冊與登入、不要求 Email 驗證，Email 只作未驗證登入識別，不寫入 emailVerifiedAt。新的驗證／寄信重設／舊式監護人寄信回 mail_disabled；現行 15–17 歲可由家長或法定代理人在 App 內勾選聲明，不依賴 SMTP。此聲明不驗證身分；家庭摘要與 AI 授權仍分開，未完成監護人同意者不能寫入受限資料，可使用訪客。SMTP 啟用後仍需驗證信箱，密碼重設只寄給已驗證信箱。

供應商說明缺少或未確認時不阻擋 API 啟動，但阻擋外部 AI 授權與呼叫，保留手動功能與固定教材。
