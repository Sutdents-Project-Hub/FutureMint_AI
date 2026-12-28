import type { ProviderId } from "../config/providerPolicies";
import type { SqlClient } from "./postgresRepository";

export interface Credential {
  provider: ProviderId;
  model: string;
  keyVersion: string;
  iv: Buffer;
  ciphertext: Buffer;
  authTag: Buffer;
  verifiedAt: string;
  updatedAt: string;
}

export interface AiState {
  selected: ProviderId | null;
  credentials: Map<ProviderId, Credential>;
}
export interface AiCredentialStore {
  read(userId: string): Promise<AiState>;
  save(userId: string, before: AiState, after: AiState): Promise<void>;
}

export class MemoryCredentials implements AiCredentialStore {
  private states = new Map<string, AiState>();
  async read(id: string) {
    const state = this.states.get(id);
    return { selected: state?.selected ?? null, credentials: new Map(state?.credentials) };
  }
  async save(id: string, _before: AiState, after: AiState) { this.states.set(id, after); }
  delete(id: string) { this.states.delete(id); }
}

// Used exclusively on the account-locked transaction's own connection.
export class PostgresCredentials implements AiCredentialStore {
  constructor(private readonly db: SqlClient) {}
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
