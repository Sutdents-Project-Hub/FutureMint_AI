import { DomainError } from "./errors";

export const invalidKey = () => new DomainError("ai_key_invalid", "請檢查 API 金鑰。", 422, false, { apiKey: "金鑰無效或權限不足。" });
export const invalidModel = () => new DomainError("ai_model_unavailable", "目前無法使用此模型。", 422, false, { model: "請選擇此帳戶可以使用的模型。" });
export const missingKey = () => new DomainError("ai_key_missing", "請重新輸入 API 金鑰。", 409);
export const unreachable = () => new DomainError("ai_provider_unreachable", "暫時無法連線至 AI 供應商。", 503, true);
export const invalidOutput = () => new DomainError("ai_invalid_output", "AI 回覆格式無法驗證。", 503, true);
export const scopeError = () => new DomainError("ai_scope_rejected", "這個問題超出金融教育範圍。請改問預算、訂閱或儲蓄觀念；涉及人身安全時，請立即向可信任的成年人或當地緊急服務求助。", 422);
export const quotaError = () => new DomainError("ai_key_quota", "供應商帳戶額度不足，請確認用量與餘額。", 402);
