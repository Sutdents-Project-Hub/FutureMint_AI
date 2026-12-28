import { DomainError } from "./errors";

export const invalidKey = () => new DomainError("ai_key_invalid", "請檢查 API 金鑰。", 422, false, { apiKey: "金鑰無效或權限不足。" });
export const invalidModel = () => new DomainError("ai_model_unavailable", "目前無法使用此模型。", 422, false, { model: "請選擇此帳戶可以使用的模型。" });
export const missingKey = () => new DomainError("ai_key_missing", "請重新輸入 API 金鑰。", 409);
export const unreachable = () => new DomainError("ai_provider_unreachable", "暫時無法連線至 AI 供應商。", 503, true);
export const invalidOutput = () => new DomainError("ai_invalid_output", "AI 回覆格式無法驗證。", 503, true);
export const scopeError = () => new DomainError("ai_scope_rejected", "這個問題超出金融教育範圍。請改問預算、訂閱或儲蓄觀念；涉及人身安全時，請立即向可信任的成年人或當地緊急服務求助。", 422);
export const quotaError = () => new DomainError("ai_key_quota", "供應商帳戶額度不足，請確認用量與餘額。", 402);

export const giftEnded = () => new DomainError("ai_gift_ended", "免費 AI 體驗已結束，仍可手動記帳與閱讀教材。", 403);
export const ownNotAllowed = () => new DomainError("ai_own_key_not_allowed", "僅完成服務聲明的成年人可使用自己的 AI 帳戶。", 403);
export const chatUnavailable = () => new DomainError("ai_chatgpt_unavailable", "目前無法連結 ChatGPT。", 503);
export const connectFailed = () => new DomainError("ai_chatgpt_connect_failed", "無法連結 ChatGPT，請再試一次。", 422);
export const connectExpired = () => new DomainError("ai_chatgpt_connect_expired", "連結已失效，請重新連結 ChatGPT。", 409);
export const notEligible = () => new DomainError("ai_chatgpt_not_eligible", "目前無法使用這個 ChatGPT 方案。", 403);
export const chatLimit = () => new DomainError("ai_chatgpt_limit", "ChatGPT 方案已達用量上限，請查看 ChatGPT 用量設定。", 429, false);
export const reconnect = () => new DomainError("ai_chatgpt_reconnect", "請重新連結 ChatGPT。", 409);
