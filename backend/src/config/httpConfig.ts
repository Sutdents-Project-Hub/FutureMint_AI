import { isIP } from "node:net";
import type { FastifyRequest } from "fastify";
import { publicOrigin } from "./publicConfig";
export const readAllowedOrigins = (env: NodeJS.ProcessEnv = process.env): string[] =>
  parseAllowedOrigins(env.ALLOWED_ORIGINS?.trim() || publicOrigin(env), env.NODE_ENV === "production");

export const parseAllowedOrigins = (value: string | undefined, requireSecure = process.env.NODE_ENV === "production"): string[] => {
  const origins = (value ?? "").split(",").map((origin) => origin.trim()).filter(Boolean);
  if (requireSecure && !origins.length) throw new Error("ALLOWED_ORIGINS is required in production");
  return origins.map((origin) => {
    let url: URL;
    try { url = new URL(origin); } catch { throw new Error(requireSecure ? "ALLOWED_ORIGINS must contain valid HTTPS origin values" : "ALLOWED_ORIGINS must contain valid HTTP(S) origin values"); }
    if ((requireSecure ? url.protocol !== "https:" : !["https:", "http:"].includes(url.protocol)) || url.origin !== origin) {
      throw new Error(requireSecure ? "ALLOWED_ORIGINS must contain valid HTTPS origin values" : "ALLOWED_ORIGINS must contain valid HTTP(S) origin values");
    }
    return origin;
  });
};

// Enable only when the platform proxy is the container's sole ingress and
// overwrites X-Real-IP. Coolify should instead use TRUSTED_PROXY_CIDRS.
export function readClientIp(env: NodeJS.ProcessEnv = process.env): (request: FastifyRequest) => string {
  const header = env.CLIENT_IP_HEADER?.trim();
  if (!header) return request => request.ip;
  if (header !== "x-real-ip") throw new Error("Invalid CLIENT_IP_HEADER");
  if (env.TRUSTED_PROXY_CIDRS?.trim()) throw new Error("Conflicting CLIENT_IP_HEADER and TRUSTED_PROXY_CIDRS");
  return request => {
    const ip = request.headers[header];
    if (typeof ip !== "string" || ip.includes("%") || !isIP(ip)) return request.socket.remoteAddress ?? request.ip;
    return isIP(ip) === 6 ? new URL("http://[" + ip + "]").hostname.slice(1, -1) : ip;
  };
}
