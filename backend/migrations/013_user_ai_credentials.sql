ALTER TABLE money_events DROP CONSTRAINT IF EXISTS money_events_source_check;
ALTER TABLE money_events ADD CONSTRAINT money_events_source_check CHECK (
  source IN ('manual','liangjie-ai','openai-ai','anthropic-ai','gemini-ai','xai-ai','deterministic-demo')
);
ALTER TABLE lessons DROP CONSTRAINT IF EXISTS lessons_source_check;
ALTER TABLE lessons ADD CONSTRAINT lessons_source_check CHECK (
  source IN ('manual','liangjie-ai','openai-ai','anthropic-ai','gemini-ai','xai-ai','deterministic-demo')
);

CREATE TABLE IF NOT EXISTS user_ai_credentials (
  user_id text NOT NULL REFERENCES accounts(user_id) ON DELETE CASCADE,
  provider text NOT NULL CHECK (provider IN ('openai','anthropic','gemini','xai')),
  model text NOT NULL,
  key_version text NOT NULL,
  iv bytea NOT NULL CHECK (octet_length(iv) = 12),
  ciphertext bytea NOT NULL CHECK (octet_length(ciphertext) BETWEEN 16 AND 512),
  auth_tag bytea NOT NULL CHECK (octet_length(auth_tag) = 16),
  verified_at timestamptz NOT NULL,
  updated_at timestamptz NOT NULL,
  PRIMARY KEY (user_id, provider)
);

-- No preference row means system. Removing the active credential resets the preference.
CREATE TABLE IF NOT EXISTS user_ai_preferences (
  user_id text PRIMARY KEY REFERENCES accounts(user_id) ON DELETE CASCADE,
  provider text NOT NULL,
  FOREIGN KEY (user_id, provider) REFERENCES user_ai_credentials(user_id, provider) ON DELETE CASCADE
);
