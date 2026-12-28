import "dotenv/config";

import { buildServer } from "./http/server";
import { summarizeStartupError } from "./config/startupConfig";

const main = async (): Promise<void> => {
  const app = await buildServer();
  const host = process.env.HOST || "0.0.0.0";
  const port = Number(process.env.PORT || "3000");
  if (!Number.isInteger(port) || port < 1 || port > 65_535) {
    throw new Error("PORT must be an integer between 1 and 65535");
  }

  const shutdown = async (signal: string): Promise<void> => {
    app.log.info({ signal }, "FutureMint API shutting down");
    try { await app.close(); }
    catch { app.log.error("FutureMint shutdown failed"); process.exitCode = 1; }
  };
  process.once("SIGTERM", () => void shutdown("SIGTERM"));
  process.once("SIGINT", () => void shutdown("SIGINT"));

  await app.listen({ host, port });
};

void main().catch((error: unknown) => {
  console.error("futuremint_api_start_failed", summarizeStartupError(error));
  process.exitCode = 1;
});
