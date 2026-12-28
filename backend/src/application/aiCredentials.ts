import { createCipheriv, createDecipheriv, createHash, randomBytes } from "node:crypto";
import type { Encrypted } from "../adapters/aiCredentialStore";
import type { AiConfig } from "../config/aiConfig";
import type { CredentialProvider } from "../config/providerPolicies";

const version = (key: Buffer) => createHash("sha256").update(key).digest("hex").slice(0, 24);
const aad = (userId: string, provider: CredentialProvider | "chatgpt-attempt", keyVersion: string) =>
  Buffer.from(JSON.stringify([userId, provider, keyVersion]));

export function seal(key: Buffer, userId: string, provider: CredentialProvider | "chatgpt-attempt", value: string) {
  const iv = randomBytes(12);
  const keyVersion = version(key);
  const cipher = createCipheriv("aes-256-gcm", key, iv);
  cipher.setAAD(aad(userId, provider, keyVersion));
  const ciphertext = Buffer.concat([cipher.update(value, "utf8"), cipher.final()]);
  return { ciphertext, iv, keyVersion, authTag: cipher.getAuthTag() };
}

export function unseal(config: AiConfig, userId: string, row: Encrypted & { provider: CredentialProvider | "chatgpt-attempt" }) {
  if (!config.encryptionKey) return null;
  const key = [config.encryptionKey, config.previousKey].find(k => k && version(k) === row.keyVersion);
  if (!key) return null;
  try {
    const decipher = createDecipheriv("aes-256-gcm", key, row.iv, { authTagLength: 16 });
    decipher.setAAD(aad(userId, row.provider, row.keyVersion));
    decipher.setAuthTag(row.authTag);
    const value = Buffer.concat([decipher.update(row.ciphertext), decipher.final()]).toString("utf8");
    return { value, rotate: key !== config.encryptionKey };
  } catch {
    return null;
  }
}
