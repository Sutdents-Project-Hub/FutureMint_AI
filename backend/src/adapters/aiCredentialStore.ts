import type { CredentialProvider } from "../config/providerPolicies";
import type { SqlClient } from "./postgresRepository";

export interface Encrypted {
  keyVersion: string;
  iv: Buffer;
  ciphertext: Buffer;
  authTag: Buffer;
}

export interface LinkAttempt extends Encrypted {
  phase: "authorize" | "exchange" | "complete";
  lookupHash: string;
  sessionHash: string;
  expiresAt: string;
}

export interface Credential extends Encrypted {
  provider: CredentialProvider;
  model: string;
  verifiedAt: string;
  updatedAt: string;
}

export interface AiState {
  selected: CredentialProvider | null;
  credentials: Map<CredentialProvider, Credential>;
}
export interface AiCredentialStore {
  findOwner(hash: string): Promise<string | undefined>;
  expiredOwners(now: string): Promise<string[]>;
  attempt(id: string): Promise<LinkAttempt | undefined>;
  setAttempt(id: string, attempt?: LinkAttempt): Promise<void>;
  read(userId: string): Promise<AiState>;
  save(userId: string, before: AiState, after: AiState): Promise<void>;
}

export class MemoryCredentials implements AiCredentialStore {
  private attempts = new Map<string, LinkAttempt>();
  async findOwner(hash: string) {
    for (const [id, a] of this.attempts) if (a.phase === "authorize" && a.lookupHash === hash) return id;
  }
  async expiredOwners(now: string) {
    return [...this.attempts].filter(([, a]) => a.expiresAt <= now).slice(0, 100).map(([id]) => id);
  }
  async attempt(id: string) { return this.attempts.get(id); }
  async setAttempt(id: string, attempt?: LinkAttempt) {
    if (attempt) this.attempts.set(id, attempt); else this.attempts.delete(id);
  }
  checkpoint(id: string) {
    const state = this.states.get(id), attempt = this.attempts.get(id);
    return () => {
      if (state) this.states.set(id, state); else this.states.delete(id);
      if (attempt) this.attempts.set(id, attempt); else this.attempts.delete(id);
    };
  }
  private states = new Map<string, AiState>();
  async read(id: string) {
    const state = this.states.get(id);
    return { selected: state?.selected ?? null, credentials: new Map(state?.credentials) };
  }
  async save(id: string, _before: AiState, after: AiState) { this.states.set(id, after); }
  delete(id: string) { this.states.delete(id); this.attempts.delete(id); }
}

// Used exclusively on the account-locked transaction's own connection.
export class PostgresCredentials implements AiCredentialStore {
  constructor(private readonly db: SqlClient) {}
  async findOwner(hash: string) {
    const result = await this.db.query<{ user_id: string }>(
      "SELECT user_id FROM chatgpt_link_attempts WHERE phase='authorize' AND lookup_hash=$1", [hash]);
    return result.rows[0]?.user_id;
  }
  async expiredOwners(now: string) {
    const result = await this.db.query<{ user_id: string }>(
      "SELECT user_id FROM chatgpt_link_attempts WHERE expires_at <= $1 ORDER BY expires_at LIMIT 100", [now]);
    return result.rows.map(row => row.user_id);
  }
  async attempt(id: string) {
    const result = await this.db.query<LinkAttempt & Record<string, unknown>>(`
      SELECT phase,lookup_hash AS "lookupHash",session_hash AS "sessionHash",expires_at AS "expiresAt",
             key_version AS "keyVersion",iv,ciphertext,auth_tag AS "authTag" FROM chatgpt_link_attempts WHERE user_id=$1`, [id]);
    const row = result.rows[0];
    return row && { ...row, expiresAt: new Date(row.expiresAt).toISOString() };
  }
  async setAttempt(id: string, a?: LinkAttempt) {
    if (!a) {
      await this.db.query("DELETE FROM chatgpt_link_attempts WHERE user_id=$1", [id]);
      return;
    }
    await this.db.query(`INSERT INTO chatgpt_link_attempts
      (user_id,phase,lookup_hash,session_hash,expires_at,key_version,iv,ciphertext,auth_tag)
      VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9)
      ON CONFLICT (user_id) DO UPDATE SET phase=EXCLUDED.phase,lookup_hash=EXCLUDED.lookup_hash,
      session_hash=EXCLUDED.session_hash,expires_at=EXCLUDED.expires_at,key_version=EXCLUDED.key_version,
      iv=EXCLUDED.iv,ciphertext=EXCLUDED.ciphertext,auth_tag=EXCLUDED.auth_tag`,
      [id,a.phase,a.lookupHash,a.sessionHash,a.expiresAt,a.keyVersion,a.iv,a.ciphertext,a.authTag]);
  }
  async read(id: string): Promise<AiState> {
    const result = await this.db.query<Credential & Record<string, unknown> & { active: boolean }>(`
      SELECT c.provider, c.model, c.key_version AS "keyVersion", c.iv, c.ciphertext,
             c.auth_tag AS "authTag", c.verified_at AS "verifiedAt", c.updated_at AS "updatedAt",
             p.user_id IS NOT NULL AS active
      FROM user_ai_credentials c LEFT JOIN user_ai_preferences p USING (user_id,provider)
      WHERE c.user_id = $1`, [id]);
    return {
      selected: result.rows.find(row => row.active)?.provider ?? null,
      credentials: new Map(result.rows.map(row => [row.provider, { ...row,
        verifiedAt: new Date(row.verifiedAt).toISOString(), updatedAt: new Date(row.updatedAt).toISOString() }])),
    };
  }
  async save(id: string, before: AiState, after: AiState) {
    for (const provider of before.credentials.keys()) {
      if (!after.credentials.has(provider)) {
        await this.db.query("DELETE FROM user_ai_credentials WHERE user_id=$1 AND provider=$2", [id, provider]);
      }
    }
    for (const [provider, c] of after.credentials) {
      if (c === before.credentials.get(provider)) continue;
      await this.db.query(`INSERT INTO user_ai_credentials
        (user_id,provider,model,key_version,iv,ciphertext,auth_tag,verified_at,updated_at)
        VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9)
        ON CONFLICT (user_id,provider) DO UPDATE SET model=EXCLUDED.model,
        key_version=EXCLUDED.key_version, iv=EXCLUDED.iv, ciphertext=EXCLUDED.ciphertext,
        auth_tag=EXCLUDED.auth_tag, verified_at=EXCLUDED.verified_at, updated_at=EXCLUDED.updated_at`,
        [id,provider,c.model,c.keyVersion,c.iv,c.ciphertext,c.authTag,c.verifiedAt,c.updatedAt]);
    }
    if (before.selected === after.selected) return;
    if (!after.selected) await this.db.query("DELETE FROM user_ai_preferences WHERE user_id=$1", [id]);
    else await this.db.query(`INSERT INTO user_ai_preferences (user_id,provider) VALUES ($1,$2)
      ON CONFLICT (user_id) DO UPDATE SET provider=EXCLUDED.provider`, [id, after.selected]);
  }
}
