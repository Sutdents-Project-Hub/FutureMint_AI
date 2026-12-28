import type { FutureMintService } from "../application/futureMintService";
import { FutureMintService as Service } from "../application/futureMintService";
import { demoCatalog } from "../adapters/demoCatalog";
import { DemoAiProvider } from "../adapters/demoAiProvider";
import { InMemoryRepository } from "../adapters/inMemoryRepository";
import { AiSettings } from "../application/aiSettings";
import { DomainError } from "../contracts/errors";
import { parseAiConfig, type AiPolicyMetadata } from "../config/aiConfig";
import { parseRuntimeConfig } from "../config/runtimeConfig";
import { validateStartupConfig } from "../config/startupConfig";
import { AiRequestGate, readAiLimits } from "../application/aiRequestGate";
import { InMemoryEligibilityStore, PostgresEligibilityStore } from "../adapters/eligibilityStore";
export { parseRuntimeConfig } from "../config/runtimeConfig";
import { createPostgresRepositoryFromEnvironment } from "../adapters/postgresRepository";
import { TwseMarketDataProvider } from "../adapters/twseMarketDataProvider";
import type { RateLimitStore } from "../application/ports";
import { createAccountMailer } from "../auth/accountMailer";
import { readPublicConfig, type PublicConfig } from "../config/publicConfig";
import { AuthService } from "../auth/authService";

export interface Runtime {
  mode: "demo" | "hosted";
  aiProvider: "demo" | "openai";
  aiSettings?: AiSettings;
  aiPolicy?: AiPolicyMetadata;
  aiGate?: AiRequestGate;
  eligibilityRequired?: boolean;
  mailEnabled?: boolean;
  registrationEnabled?: boolean;
  emailVerificationRequired?: boolean;
  dataProvider: "memory" | "postgres";
  service: FutureMintService;
  authService: AuthService;
  publicConfig?: PublicConfig;
  rateLimitStore?: RateLimitStore;
  maintenance?: () => Promise<void>;
  healthCheck: () => Promise<void>;
  close: () => Promise<void>;
}

let runtime: Runtime | undefined;

export const createRuntime = (now: () => number = Date.now): Runtime => {
  validateStartupConfig();
  const config = parseRuntimeConfig(process.env);
  const aiConfig = parseAiConfig(process.env);
  const publicConfig = readPublicConfig();
  const mailer = createAccountMailer();
  const postgresRepository =
    config.dataProvider === "postgres"
      ? createPostgresRepositoryFromEnvironment()
      : undefined;
  const repository = postgresRepository ?? new InMemoryRepository();
  if (config.aiProvider === "openai" && !aiConfig.apiKey) {
    console.warn("OPENAI_API_KEY missing. System AI disabled.");
  }
  // External providers are bound only to a single authorized request.
  const unbound = async (): Promise<never> => { throw new DomainError("ai_not_configured", "系統 AI 尚未設定。", 503); };
  const aiProvider = config.aiProvider === "demo" ? new DemoAiProvider() :
    { parseCapture: unbound, generateLesson: unbound, generateLearningPlan: unbound, coach: unbound };
  const eligibilityStore = postgresRepository ? new PostgresEligibilityStore(postgresRepository.getPool())
    : new InMemoryEligibilityStore(async id => (await repository.findAccountById(id))?.createdAt);
  const limits = readAiLimits();
  const aiSettings = new AiSettings(aiConfig, eligibilityStore, undefined, now, limits.dailyUser);
  const aiGate = new AiRequestGate(limits, postgresRepository?.getPool());
  const marketDataProvider = new TwseMarketDataProvider();
  let pendingMaintenance: Promise<void> | undefined;
  const maintenance = (): Promise<void> => {
    if (pendingMaintenance) return pendingMaintenance;
    pendingMaintenance = (async () => {
      const cutoff = new Date().toISOString();
      await repository.deleteExpiredOrRevokedSessions(cutoff, 1000);
      await repository.deleteExpiredAccountActionTokens(cutoff, 1000);
      await eligibilityStore.deleteExpiredTokens(cutoff);
      await repository.deleteExpiredRateLimits(cutoff, 1000);
      await aiGate.maintain();
      await aiSettings.chatgpt.cleanup();
    })().finally(() => { pendingMaintenance = undefined; });
    return pendingMaintenance;
  };
  return {
    ...config,
    publicConfig,
    aiPolicy: aiConfig.policy,
    aiGate,
    aiSettings,
    eligibilityRequired: process.env.NODE_ENV === "production",
    mailEnabled: Boolean(mailer),
    registrationEnabled: true,
    emailVerificationRequired: Boolean(mailer),
    rateLimitStore: repository,
    maintenance,
    service: new Service(
      repository,
      aiProvider,
      demoCatalog,
      marketDataProvider,
    ),
    authService: new AuthService(repository, undefined, { mailer, requireEmailVerification: Boolean(mailer),
      beforeAccountDeletion: aiConfig.chatgpt ? id => aiSettings.chatgpt.disconnect(id) : undefined,
      registrationEnabled: true, resolveAiPolicy: id => aiSettings.policy(id),
      eligibilityStore, requireEligibility: process.env.NODE_ENV === "production", aiPolicyVersion: aiConfig.policy.policyVersion }),
    healthCheck: postgresRepository
      ? () => postgresRepository.ping()
      : async () => undefined,
    close: async () => {
      await pendingMaintenance?.catch(() => undefined);
      mailer?.close?.();
      await postgresRepository?.close();
    },
  };
};

export const getRuntime = (): Runtime => {
  runtime ??= createRuntime();
  return runtime;
};

export const setRuntimeForTests = (value: Runtime): void => {
  runtime = value;
};
