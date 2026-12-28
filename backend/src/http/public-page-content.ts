import { providerDeclarations, providers, providerTermsEnglish, type ProviderId } from "../config/providerPolicies";
import type { PublicConfig } from "../config/publicConfig";
import { publicPolicyDefaults } from "../config/publicConfig";

export type PublicLanguage = "zh-Hant" | "en";
export const escapeHtml = (value: string): string => value.replace(/[&<>"']/g,
  (character) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[character]!);
export const publicLanguage = (query: URLSearchParams, accepted = ""): PublicLanguage => {
  const explicit = query.get("lang");
  if (explicit === "en" || explicit === "zh-Hant") return explicit;
  const languages = accepted.split(",").map((entry, index) => {
    const [tag, ...parameters] = entry.trim().split(";");
    const qualityText = parameters.find((parameter) => parameter.trim().startsWith("q="))?.trim().slice(2);
    const quality = qualityText === undefined ? 1 : Number(qualityText);
    return { tag: tag.toLowerCase(), quality, index };
  }).filter(({ tag, quality }) => /^(en|zh)(-|$)/.test(tag) && Number.isFinite(quality) && quality > 0 && quality <= 1)
    .sort((a, b) => b.quality - a.quality || a.index - b.index);
  return languages[0]?.tag.startsWith("en") ? "en" : "zh-Hant";
};
export interface PageServicePolicy {
  servicePolicyVersion: string; mailEnabled?: boolean; registrationEnabled?: boolean;
  ai: { displayName: string; dataRecipients: string[]; dataTerms: string; };
}
export const policyContent = (kind: "privacy" | "support", language: PublicLanguage, config: PublicConfig, policy?: PageServicePolicy, ownProviders: ProviderId[] = [],
  options?: { giftDays: number; chatgpt: boolean }): string => {
  const en = language === "en";
  const e = escapeHtml;
  type Copy = [zh: string, english: string];
  const t = (zh: string, english: string) => en ? english : zh;
  const p = (zh: string, english: string) => `<p>${t(zh, english)}</p>`;
  const list = (...items: Copy[]) => `<ul>${items.map((item) => `<li>${t(...item)}</li>`).join("")}</ul>`;
  const section = (title: Copy, body: string, id = "") => `<section${id && ` id="${id}"`}><h2>${t(...title)}</h2>${body}</section>`;
  // 內建說明已寫在頁面內；只有營運者另外設定文字時才加上原文。
  const extra = (value: string, key: string) => value === publicPolicyDefaults[key] ? "" : `<p>${e(value)}</p>`;
  const terms = (value: string) => e(en && Object.hasOwn(providerTermsEnglish, value) ? providerTermsEnglish[value] : value);
  const mail = policy?.mailEnabled === true;
  const contact = `<a href="mailto:${e(config.supportEmail)}">${e(config.supportEmail)}</a>`;
  const metadata = `<dl class="metadata"><div><dt>${t("營運者", "Operator")}</dt><dd>${e(config.operator)}</dd></div><div><dt>${t("聯絡方式", "Contact")}</dt><dd>${contact}</dd></div>${kind === "privacy" ? `<div><dt>${t("政策版本", "Policy version")}</dt><dd>${e(config.policyVersion)}</dd></div>` : ""}</dl>`;
  const giftDays = options?.giftDays;
  const gift = !giftDays ? "" : section(["免費 AI 體驗", "Free AI trial"],
    p(`從建立帳號起，可免費使用系統 AI ${giftDays} 天。體驗結束後，系統 AI 會停用，你仍可手動記帳與閱讀教材。系統不會自動改用你的 AI 帳戶。`,
      `You can use the default AI for free for ${giftDays} ${giftDays === 1 ? "day" : "days"} from the time you create your account. When the trial ends, the default AI stops working. You can still record transactions manually and read lessons. We won’t switch to your own AI account automatically.`));
  const chatgpt = !options?.chatgpt ? "" : section(["連結 ChatGPT 方案", "Connect your ChatGPT plan"],
    p("年滿 18 歲並完成服務聲明後，可在 App 的 AI 設定選擇連結 ChatGPT。請在瀏覽器登入並授權使用方案，再回到 App 確認 AI 資料處理說明。",
      "If you are 18 or older and have completed the service declaration, choose ChatGPT in the app’s AI settings. Sign in through your browser, allow plan usage and return to the app to review the AI data notice.")
    + p("我們會加密保存存取憑證，並記錄連結時間及使用的模型。連結時不保存你的 ChatGPT 信箱、姓名或對話。",
      "We store encrypted access credentials, the connection time and the model used. Linking does not save your ChatGPT email address, name or conversations.")
    + `<p>${terms(providerDeclarations.chatgpt.dataTerms)}</p>`
    + p("你可以在 App 的 AI 設定中斷連結。也可以在 ChatGPT 設定的「安全性與登入」找到登入連線，選擇 FutureMint AI 並中斷連結。",
      "Disconnect in the app’s AI settings. You can also go to Security and login in ChatGPT settings, find FutureMint AI under Login connections and choose Disconnect."));
  const ownKeys = !ownProviders.length ? "" : section(["使用自己的 API 金鑰", "Using your own API key"],
    p("年滿 18 歲並完成服務聲明的使用者，可以改用自己的 AI 帳戶，費用由該帳戶支付。", "Users aged 18 or older who have completed the service declaration can use their own AI account and pay for usage through it.")
    + list(
      ["驗證與使用時，金鑰會送到你選擇的供應商。驗證金鑰不會送出你的理財內容，也不需要先同意使用 AI。", "The key is sent to the provider you choose when it is verified and used. Verification sends none of your financial content and does not need AI consent first."],
      ["金鑰加密保存，設定頁只顯示末四碼，也不會出現在匯出資料中。", "The key is encrypted at rest. Settings show only its last four characters, and exports leave it out."],
      ["你可以隨時在設定刪除金鑰。", "You can delete the key in settings at any time."])
    + ownProviders.map((id) => `<h3>${e(providers[id].name)} · ${e(providers[id].product)}</h3><p>${terms(providerDeclarations[id].dataTerms)}</p>`).join(""));
  const age = section(["年齡與監護人", "Age and guardian approval"],
    list(
      ["未滿 15 歲：只能使用訪客體驗，內容是示範資料。", "Under 15: guest mode only, with sample data."],
      ["15–17 歲：需由監護人在孩子的裝置上閱讀說明，並勾選自己是年滿 18 歲的家長或法定代理人，且同意孩子使用。", "Ages 15–17: a guardian reads the notice on the child’s device and declares that they are a parent or legal guardian aged 18 or older and consent to use."],
      ["18 歲以上：由本人完成服務聲明。", "18 and older: you complete the service declaration yourself."])
    + p("監護人的勾選是聲明，我們沒有查驗身分。在 App 內完成時，不需要監護人的 Email。監護人可以在孩子的裝置撤回，或聯絡客服；客服會先確認身分。", "The guardian’s answer is a declaration. We do not verify identity. No guardian email is needed when this is done in the app. A guardian can withdraw on the child’s device or contact support, who will check identity first.")
    + p("尚未同意或撤回後，仍可查看、匯出與刪除既有資料，但不能新增或修改紀錄、下虛擬訂單或使用第三方 AI。監護人同意不會自動加入家庭或啟用 AI。", "Without approval, or after withdrawal, existing data can still be viewed, exported and deleted, but adding or editing records, virtual orders and third-party AI are blocked. Guardian approval does not join a family or turn on AI.")
    + (kind === "privacy" ? extra(config.minorConsent, "MINOR_CONSENT_DISCLOSURE") : ""));

  if (kind === "support") return `<p class="lead">${t("帳號、資料或使用上的問題，都可以從這裡找到下一步。", "Find the next step for account, data or app questions.")}</p>${metadata}`
    + section(["登入與帳號", "Sign in and accounts"], mail
      ? p("使用 Email 與密碼註冊或登入，並完成信箱驗證。忘記密碼時，重設信只會寄到已驗證的信箱。", "Register or sign in with an email address and password, then verify the address. Password reset emails are sent only to verified addresses.")
        + p("驗證與重設連結有效 30 分鐘。重新申請後，請使用最新一封信。", "Verification and reset links last 30 minutes. After requesting another, use the latest email.")
      : p("使用 Email 與密碼註冊或登入。目前不寄送任何 Email，也不要求驗證信箱，請確認地址正確並妥善保存密碼。", "Register or sign in with an email address and password. We do not currently send any email or require address verification, so check the address and keep your password safe.")
        + p("忘記密碼時無法寄送重設信。你可以聯絡客服，但不保證能恢復帳號。", "Password reset emails are not available. You can contact support, but account recovery is not guaranteed."))
    + section(["匯出與刪除帳號", "Export and delete your account"],
      list(
        ["匯出：在 App 設定匯出自己的資料，格式為 JSON。", "Export: download your own data as JSON in app settings."],
        ["刪除：在 App 設定選擇刪除帳號，輸入目前密碼並再次確認。", "Delete: choose account deletion in app settings, enter your current password and confirm again."])
      + p("刪除後，帳號與個人資料會從資料庫移除，並離開家庭；家長刪除帳號時，家庭會一併解散。", "Deletion removes your account and personal data from the database and ends family membership. Deleting a parent account also dissolves the family.")
      + p("無法登入時，請寄信到上方客服信箱提出請求。我們會先確認身分，只提供 Email 不一定足夠。刪除後保留的紀錄請見<a href=\"/privacy\">隱私權政策</a>。", "If you cannot sign in, email the support address above. We check identity first, and an email address alone may not be enough. See the <a href=\"/privacy\">privacy policy</a> for the record kept after deletion."), "delete-account")
    + age
    + gift + chatgpt + ownKeys
    + section(["回報問題", "Report a problem"],
      list(
        ["請提供 App 版本、手機型號與系統版本，以及發生問題的步驟。", "Include the app version, device model, OS version and the steps that led to the problem."],
        ["附上錯誤畫面前，請先遮住個人資料。", "Hide personal information before attaching a screenshot."],
        ["請勿寄送密碼、API 金鑰、驗證連結、完整帳務或他人資料。", "Do not send passwords, API keys, verification links, complete financial records or other people’s data."])
      + p("沒有啟用 AI 時，仍可手動記帳與閱讀固定教材。", "Manual records and fixed learning materials work without AI."));

  const operator = e(config.operator);
  const region = e(config.dataRegion);
  const days = config.backupRetentionDays;
  const backup: Copy = days > 0
    ? [`資料庫備份：最多保存 ${days} 天。刪除帳號後，舊備份中的資料也會在這段時間內到期。`, `Database backups: kept for up to ${days} days. After account deletion, data in older backups expires within that period.`]
    : ["資料庫備份：目前不建立定期備份。", "Database backups: no scheduled backups are currently made."];
  const optional = (condition: boolean, ...items: Copy[]) => condition ? items : [];
  return `<p class="lead">${t("了解 FutureMint AI 使用哪些資料，以及你可以做的選擇。", "Understand the data FutureMint AI uses and the choices you have.")}</p>${metadata}`
    + `<div class="notice"><h2>${t("重點", "At a glance")}</h2>${list(
      ["理財資料來自你主動輸入的內容，App 不連接銀行、支付或電子發票。", "Financial data comes from what you enter. The app does not connect to banks, payments or e-invoices."],
      ["第三方 AI 要另外同意才會使用。不啟用也能手動記帳與閱讀固定教材。", "Third-party AI needs separate consent. Manual records and fixed learning materials work without it."],
      ["加入家庭後，家長只看得到彙總，看不到每一筆交易。", "If you join a family, the parent sees summaries, not individual transactions."],
      ["未滿 15 歲只能使用訪客體驗；15–17 歲需要監護人同意。", "Under 15s can use guest mode only. Ages 15–17 need guardian approval."],
      ["沒有廣告追蹤。你可以在 App 匯出資料或刪除帳號。", "There is no advertising tracking. You can export your data or delete your account in the app."])}</div>`
    + section(["蒐集的資料與用途", "Data we collect and why"], list(
      ["<strong>帳號：</strong>Email、加鹽雜湊後的密碼、角色（孩子或家長）、信箱驗證狀態與登入狀態，用來登入及保護帳號。", "<strong>Account:</strong> email address, salted password hash, role (child or parent), email verification status and sign-in sessions, used to sign you in and protect the account."],
      ["<strong>年齡與同意：</strong>年齡分組、服務與 AI 的同意狀態、監護人同意的方式與狀態，用來確認使用資格。以 Email 辦理監護人同意的帳號，另存監護人 Email。", "<strong>Age and consent:</strong> age band, service and AI consent, and the method and status of guardian approval, used to confirm eligibility. Accounts that use the email process for guardian approval also hold the guardian’s email."],
      ["<strong>理財紀錄：</strong>你輸入的預算、目標、收入、支出、消費理由與訂閱，以及虛擬投資帳戶與訂單，用來記帳、提供回饋與練習。訂閱紀錄不代表實際扣款。", "<strong>Money records:</strong> budgets, goals, income, spending, spending reasons and subscriptions that you enter, plus the virtual investment account and orders, used for record keeping, feedback and practice. A subscription record is not an actual payment."],
      ["<strong>學習與家庭：</strong>微課內容、作答、選題依據的紀錄、回饋語氣與家庭關聯，用來延續課程及分享彙總。", "<strong>Learning and family:</strong> lessons, answers, the records a lesson was based on, feedback tone and family links, used to continue lessons and share summaries."],
      ...optional(ownProviders.length > 0, ["<strong>自備的 AI 金鑰（選用）：</strong>加密後保存，並記錄供應商、模型與驗證時間，用來連線到你選擇的供應商。", "<strong>Your own AI key (optional):</strong> encrypted at rest and stored with the provider, model and verification time, used to connect to the provider you choose."]),
      ...optional(Boolean(options?.chatgpt), ["<strong>ChatGPT 連結（選用）：</strong>加密後保存存取憑證，並記錄模型、連結時間與憑證到期時間，用來透過你的方案處理請求。連結過程的驗證資料最多有效 10 分鐘，之後定期清除。", "<strong>ChatGPT connection (optional):</strong> encrypted access credentials, stored with the model, connection time and credential expiry, used to process requests through your plan. Verification data used while connecting is valid for up to 10 minutes and is then cleared regularly."]),
      ["<strong>連線與用量：</strong>IP 位址、路徑、時間、請求結果、AI 用量與每日使用次數，用來維護安全及限制過量請求。", "<strong>Connections and usage:</strong> IP address, path, time, request result, AI usage and daily request count, used for security and to limit excessive requests."]))
    + section(["誰會處理資料", "Who handles the data"], list(
      [`<strong>營運者：</strong>${operator}，負責提供服務與客服。`, `<strong>Operator:</strong> ${operator}, who provides the service and support.`],
      [`<strong>雲端代管平台：</strong>執行 API 與資料庫。資料存放地區：${region}。`, `<strong>Cloud hosting platform:</strong> runs the API and database. Data region: ${region}.`],
      ["<strong>AI 供應商：</strong>只在你同意後收到下方四項功能的內容，可能在其他國家或地區處理。", "<strong>AI provider:</strong> receives the content of the four features listed below only after you consent, and may process it in other countries or regions."],
      ...optional(mail, ["<strong>寄信服務：</strong>處理收件地址及信件內容，用來寄送驗證、密碼重設與監護人確認信。", "<strong>Email service:</strong> processes recipient addresses and message content to deliver verification, password reset and guardian confirmation emails."]),
      ["<strong>家庭成員：</strong>加入家庭後，成員看得到彼此的角色與代稱，家長另外看得到孩子的彙總。成員的裝置也會收到彼此的系統編號，用來區分帳號。", "<strong>Family members:</strong> after you join a family, members see each other’s role and label, and the parent also sees each child’s summary. Members’ devices also receive each other’s system ID, used to tell accounts apart."])
      + p("App 沒有把個人資料提供給其他第三方的功能。", "The app has no feature that provides personal data to other third parties."))
    + section(["Email 的使用", "How we use email"], mail
      ? p("Email 用來識別帳號、驗證信箱與重設密碼。重設信只會寄到已驗證的信箱。", "Email is used to identify your account, verify the address and reset passwords. Reset emails go only to verified addresses.")
        + p("若以 Email 辦理監護人同意，信會寄到你填寫的監護人信箱，並顯示申請帳號的 Email。", "If guardian approval is requested by email, the message goes to the guardian address you enter and shows the email of the requesting account.")
      : p("目前 Email 只用來識別帳號。我們不寄送驗證、密碼重設或監護人確認信，也不要求驗證信箱。", "Email is currently used only to identify your account. We do not send verification, password reset or guardian confirmation emails, or require you to verify the address."))
    + section(["選擇使用第三方 AI", "Optional third-party AI"],
      p("使用前會先請你同意目前的供應商、模型與資料條款。請求失敗時，不會改送其他供應商。各功能只傳送以下內容：", "We ask for your consent to the current provider, model and terms first. A failed request is never sent to another provider. Each feature sends only the following:")
      + list(
        ["記帳文字解析：這次輸入的文字、語系與參考時間。", "Reading a money note: the text you entered, language and reference time."],
        ["選擇微課主題：最近 5 筆紀錄的分類，以及是否設定目標。", "Choosing a lesson: the categories of your last 5 records and whether you have a goal."],
        ["學習規劃：帳號角色、最近 5 筆紀錄的分類、是否設定目標，以及本月有沒有訂閱付款、未標示或不確定是否需要的消費。", "Learning plan: account role, the categories of your last 5 records, whether you have a goal, and whether this month has subscription payments or spending that is unmarked or marked as uncertain."],
        ["學習問答：你的問題與主題。", "Learning questions: your question and its topic."])
      + p("請勿輸入姓名、聯絡方式或他人資料。記帳原文不會存進資料庫或一般應用紀錄。AI 可能出錯，金額與試算由程式計算。", "Do not enter names, contact details or other people’s data. The original text of a money note is not saved to the database or ordinary application logs. AI can make mistakes; amounts and projections are calculated by the program.")
      + `<div class="notice"><h3>${t("系統預設的 AI", "Default AI")}</h3><p>${t("供應商：", "Provider: ")}${e(policy?.ai.displayName ?? t("未提供", "Not provided"))}</p><p>${t("資料接收者：", "Data recipients: ")}${e(policy?.ai.dataRecipients.join(t("、", ", ")) || t("沒有第三方接收者", "No third-party recipients"))}</p><p class="declaration">${policy?.ai.dataTerms ? terms(policy.ai.dataTerms) : t("資料說明尚未完成，因此無法啟用第三方 AI。", "The data notice is incomplete, so third-party AI cannot be enabled.")}</p>${extra(config.aiDataTerms, "AI_DATA_TERMS_DISCLOSURE")}</div>`)
    + gift + chatgpt + ownKeys
    + age
    + section(["家庭摘要分享", "Family summary sharing"],
      p("孩子加入家庭後，家長可以取得這些彙總：本月預算、收入、支出與訂閱總額、每月固定訂閱費、可用金額、目標進度、提醒數量，以及本月已分類支出中「想要」的占比。", "After a child joins a family, the parent can receive these summaries: monthly budget, total income, spending and subscriptions, recurring monthly subscription cost, available money, goal progress, the number of reminders and the share marked as wants within this month’s classified spending.")
      + p("成員之間只以角色與代稱顯示，例如「孩子帳號 1」。家長看不到逐筆交易、輸入原文、Email 或投資訂單。孩子離開家庭後就停止分享。邀請碼有效 24 小時，家長可以更新或停用。", "Members appear to each other only by role and label, such as “Child 1”. The parent cannot see individual transactions, original text, email addresses or investment orders. Sharing stops when the child leaves. Invitation codes last 24 hours, and the parent can renew or disable them."))
    + section(["保存多久", "How long we keep data"], list(
      ["帳號、理財與學習資料：保存到你刪除帳號為止。", "Account, money and learning data: until you delete your account."],
      ["登入狀態：7 天後到期。登出時會通知伺服器撤銷；通知不到時（例如離線），最晚到期失效。", "Sign-in sessions: expire after 7 days. Signing out asks the server to revoke the session; if the server cannot be reached, for example offline, the session ends when it expires."],
      ["過期的登入狀態、一次性連結與流量限制紀錄：到期就不能使用，並定期清除。", "Expired sessions, one-time links and rate-limit records: unusable once expired and cleared regularly."],
      ["每日 AI 使用次數：約保存 7 天。", "Daily AI request counts: kept for about 7 days."],
      backup,
      ["雲端平台的連線紀錄：保存時間依平台設定。", "Connection logs on the hosting platform: kept according to that platform’s settings."]))
    + section(["刪除帳號", "Deleting your account"],
      p("在 App 設定輸入目前密碼並再次確認，即可刪除帳號。帳號、個人資料、家庭關聯與登入狀態會從資料庫移除。", "Enter your current password in app settings and confirm again. Your account, personal data, family links and sessions are removed from the database.")
      + p("刪除後長期保留的只有一筆紀錄，內容是雜湊後的帳號編號與刪除時間，沒有 Email、帳務或密碼。這是為了在還原舊備份時，再次移除已刪除的帳號。這筆紀錄目前不會自動清除。流量限制計數與雲端平台的連線紀錄則依各自期限清除。", "Only one record is kept long term: a hash of the account ID and the deletion time, with no email, financial data or password. It lets us remove deleted accounts again if an older backup is restored. This record is not currently cleared automatically. Rate-limit counters and hosting platform connection logs are cleared on their own schedules."))
    + section(["裝置與訪客資料", "Device and guest data"], list(
      ["手機 App：登入憑證與待確認的操作存放在系統安全儲存空間。網頁版使用瀏覽器儲存空間。", "Mobile app: sign-in credentials and pending actions are kept in the system’s secure storage. The web version uses browser storage."],
      ["登出後：這台裝置會清除登入憑證。尚未確認結果的紀錄、訂閱、虛擬訂單或撤回 AI 同意會留在裝置，直到同一帳號再次登入並確認結果；在這台裝置的 App 刪除帳號時也會清除。", "After signing out: credentials are cleared from this device. Records, subscriptions, virtual orders or an AI consent withdrawal with an unconfirmed result stay on the device until the same account signs in again and the result is confirmed. Deleting the account in the app on this device clears them too."],
      ["訪客體驗：理財資料只在記憶體中，關閉 App、重新載入網頁或離開訪客體驗後清除。", "Guest mode: financial data stays in memory and is cleared when you close the app, reload the web page or leave guest mode."],
      ["訂閱提醒：經你允許後由手機在本機發出，通知不含金額或訂閱名稱。登出、刪除或切換帳號時清除已排定的提醒；開關的選擇會留在裝置，直到刪除帳號。", "Subscription reminders: scheduled on your phone with your permission, without amounts or subscription names. Scheduled reminders are cleared when you sign out, delete or switch accounts; your on/off choice stays on the device until you delete the account."],
      ["本頁與支援頁：不設定 cookies、不使用追蹤程式，也不載入第三方資源。", "This page and the support page: no cookies, trackers or third-party resources."])
      + p("如果裝置無法清除登入憑證、待確認的操作或提醒，App 會顯示提示。", "The app tells you if the device cannot clear credentials, pending actions or reminders."))
    + section(["安全", "Security"],
      p("正式服務使用 HTTPS 連線。密碼加鹽雜湊後才保存，伺服器只保存登入憑證與一次性連結的雜湊值，每次存取都會檢查帳號權限。", "The live service uses HTTPS. Passwords are salted and hashed before storage, the server keeps only hashes of sign-in credentials and one-time links, and every access is checked against account permissions.")
      + p("沒有任何系統能保證絕對安全。請使用專屬密碼，也不要把個人資料放進網址。", "No system can guarantee absolute security. Use a unique password and do not put personal information in web addresses."))
    + section(["不提供資料的影響", "If you choose not to provide data"],
      p("正式帳號需要 Email、密碼與年齡分組；不提供就無法使用正式帳號，但仍可使用訪客體驗。開始使用前要設定預算與儲蓄目標；收支、訂閱、家庭與 AI 都由你決定，不提供只會無法使用對應的功能。", "A formal account needs an email address, password and age band. Without them you can still use guest mode. A budget and savings goal are set up before you start. Income, spending, subscriptions, family and AI are your choice; leaving them out affects only the related features."))
    + section(["你的權利", "Your rights"],
      p("依臺灣《個人資料保護法》第 3 條，你可以對自己的個人資料：", "Under Article 3 of Taiwan’s Personal Data Protection Act, you can ask to:")
      + list(
        ["查詢或請求閱覽", "access and review your personal data"],
        ["請求製給複製本", "receive a copy"],
        ["請求補充或更正", "add to or correct it"],
        ["請求停止蒐集、處理或利用", "stop its collection, processing or use"],
        ["請求刪除", "delete it"])
      + p(`你可以在 App 查看、修改、匯出資料及刪除帳號；其他請求請寄到 ${contact}，我們會先確認身分。匯出資料不含密碼、登入憑證或其他家庭成員的明細。`, `You can view, edit and export your data and delete your account in the app. For other requests, email ${contact}; we check identity first. Exports leave out passwords, sign-in credentials and other family members’ details.`)
      + p("你可以隨時撤回 AI 同意，監護人也可以撤回同意。撤回後不再受理新的 AI 內容請求，已受理的請求可能仍會完成。", "You can withdraw AI consent at any time, and a guardian can withdraw approval. No new AI content requests are accepted after withdrawal; requests already accepted may still complete."))
    + section(["服務範圍與政策更新", "Service scope and policy updates"],
      p("FutureMint AI 是教育工具，不串接銀行、支付、電子發票或真實證券交易。試算與虛擬訂單不是投資建議，也不保證報酬。", "FutureMint AI is an educational tool with no connection to banks, payments, e-invoices or live securities trading. Projections and virtual orders are not investment advice and do not guarantee returns.")
      + p("本頁會標示目前的政策版本。AI 供應商、模型或資料條款改變時，會重新請你同意。", "This page shows the current policy version. If the AI provider, model or data terms change, we ask for your consent again."));
};
