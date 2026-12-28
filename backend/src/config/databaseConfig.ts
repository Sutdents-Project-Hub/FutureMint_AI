import { createSecureContext } from "node:tls";

export function databaseOptions(env: NodeJS.ProcessEnv = process.env) {
  const connectionString = env.DATABASE_URL;
  if (!connectionString) throw new Error("Missing DATABASE_URL");
  let url: URL;
  try { url = new URL(connectionString); } catch { throw new Error("Invalid DATABASE_URL"); }
  // pg merges query parameters after explicit options. Forbid SSL and file overrides.
  if (!["postgres:", "postgresql:"].includes(url.protocol) || !url.hostname || !url.pathname.slice(1) ||
      [...url.searchParams.keys()].some(k => /^(ssl|uselibpqcompat|connectionstring|host|service|passfile)/i.test(k))) {
    throw new Error("Invalid DATABASE_URL");
  }
  if (env.DATABASE_SSL && !["true", "false"].includes(env.DATABASE_SSL)) throw new Error("Invalid DATABASE_SSL");
  const max = Number(env.DATABASE_POOL_MAX || 10);
  if (!Number.isInteger(max) || max < 1 || max > 100) throw new Error("Invalid DATABASE_POOL_MAX");
  const ca = env.DATABASE_SSL_CA?.trim().replaceAll("\\n", "\n");
  if (ca) {
    if (env.DATABASE_SSL !== "true" || !ca.includes("-----BEGIN CERTIFICATE-----")) throw new Error("Invalid DATABASE_SSL_CA");
    try { createSecureContext({ ca }); } catch { throw new Error("Invalid DATABASE_SSL_CA"); }
  }
  return { connectionString, max, idleTimeoutMillis: 30_000, connectionTimeoutMillis: 5_000,
    ssl: env.DATABASE_SSL === "true" ? { rejectUnauthorized: true, ...(ca ? { ca } : {}) } : false };
}
