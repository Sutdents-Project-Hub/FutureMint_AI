ALTER TABLE user_ai_credentials DROP CONSTRAINT user_ai_credentials_provider_check,
  DROP CONSTRAINT user_ai_credentials_ciphertext_check,
  ADD CONSTRAINT user_ai_credentials_provider_check
    CHECK (provider IN ('openai','anthropic','gemini','xai','chatgpt')),
  ADD CONSTRAINT user_ai_credentials_ciphertext_check CHECK (
    octet_length(ciphertext) BETWEEN 16 AND (CASE WHEN provider='chatgpt' THEN 65536 ELSE 512 END)
  );

-- One active transaction per account. Only hashes of values carried in URLs are indexed.
CREATE TABLE chatgpt_link_attempts (
  user_id text PRIMARY KEY REFERENCES accounts(user_id) ON DELETE CASCADE,
  phase text NOT NULL CHECK (phase IN ('authorize','exchange','complete')),
  lookup_hash text NOT NULL UNIQUE,
  session_hash text NOT NULL,
  expires_at timestamptz NOT NULL,
  key_version text NOT NULL,
  iv bytea NOT NULL CHECK (octet_length(iv)=12),
  auth_tag bytea NOT NULL CHECK (octet_length(auth_tag)=16),
  ciphertext bytea NOT NULL CHECK (octet_length(ciphertext) BETWEEN 1 AND 65536)
);
CREATE INDEX chatgpt_link_expiry ON chatgpt_link_attempts (expires_at);
