-- CivicLedger – PostgreSQL 16 schema (Phase 1 DRAFT, design baseline)
-- Status: DESIGNED. Loaded successfully on PostgreSQL 16 (see testing-record.md).
-- Will be split into ordered migrations in Phase 2.
-- Money is NUMERIC(14,2) in INR. UUID primary keys use gen_random_uuid() (built in since PG13).

BEGIN;

-- ---------- Enumerations ----------
CREATE TYPE construction_type AS ENUM ('RCC', 'TILED_SEMI_PUCCA', 'TEMPORARY');
CREATE TYPE usage_type        AS ENUM ('RESIDENTIAL', 'INDUSTRIAL', 'COMMERCIAL');
CREATE TYPE rate_param_type   AS ENUM ('UAV', 'F_STRUCT', 'F_USE', 'R_TAX', 'DEPR_PER_YEAR', 'DEPR_CAP');
CREATE TYPE assessment_status AS ENUM ('CURRENT', 'SUPERSEDED');
CREATE TYPE payment_channel   AS ENUM ('UPI_SIM', 'NETBANKING_SIM', 'FIELD_CASH', 'FIELD_UPI_SIM');
CREATE TYPE txn_status        AS ENUM ('INITIATED', 'COMPLETED', 'FAILED', 'REVERSED');
CREATE TYPE receipt_kind      AS ENUM ('DEVICE_PROVISIONAL', 'SERVER_FINAL');
CREATE TYPE key_owner_type    AS ENUM ('SERVER', 'COLLECTOR_DEVICE');
CREATE TYPE key_status        AS ENUM ('ACTIVE', 'RETIRED', 'REVOKED');
CREATE TYPE sync_status       AS ENUM ('RECEIVED', 'ACCEPTED', 'DUPLICATE', 'CONFLICT', 'REJECTED', 'RESOLVED');
CREATE TYPE conflict_type     AS ENUM ('ALREADY_PAID', 'AMOUNT_MISMATCH', 'STALE_ASSESSMENT', 'BAD_SIGNATURE', 'UNKNOWN_PROPERTY', 'OTHER');

-- ---------- Identity & access ----------
CREATE TABLE roles (
  id          SMALLINT PRIMARY KEY,
  code        TEXT NOT NULL UNIQUE CHECK (code IN ('CITIZEN', 'COLLECTOR', 'ADMIN')),
  description TEXT NOT NULL
);
INSERT INTO roles (id, code, description) VALUES
  (1, 'CITIZEN',   'Property owner using the citizen portal'),
  (2, 'COLLECTOR', 'Field collector using the offline-capable PWA'),
  (3, 'ADMIN',     'Municipal administrator');

CREATE TABLE users (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  role_id       SMALLINT NOT NULL REFERENCES roles(id),
  full_name     TEXT NOT NULL CHECK (length(btrim(full_name)) > 0),
  email         TEXT NOT NULL,
  phone         TEXT,
  password_hash TEXT NOT NULL,                 -- Argon2id encoded string
  is_active     BOOLEAN NOT NULL DEFAULT TRUE,
  failed_logins INTEGER NOT NULL DEFAULT 0 CHECK (failed_logins >= 0),
  locked_until  TIMESTAMPTZ,
  last_login_at TIMESTAMPTZ,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX users_email_uq ON users (lower(email));
CREATE INDEX users_role_idx ON users (role_id);

CREATE TABLE refresh_tokens (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  token_hash  TEXT NOT NULL UNIQUE,            -- SHA-256 of opaque token; raw token never stored
  expires_at  TIMESTAMPTZ NOT NULL,
  revoked_at  TIMESTAMPTZ,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX refresh_tokens_user_idx ON refresh_tokens (user_id);

-- ---------- Geography ----------
CREATE TABLE wards (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  ward_no    INTEGER NOT NULL UNIQUE CHECK (ward_no > 0),
  name       TEXT NOT NULL,
  zone       TEXT,
  is_active  BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE collectors (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id       UUID NOT NULL UNIQUE REFERENCES users(id),
  employee_code TEXT NOT NULL UNIQUE,
  is_active     BOOLEAN NOT NULL DEFAULT TRUE,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE collector_wards (
  collector_id UUID NOT NULL REFERENCES collectors(id) ON DELETE CASCADE,
  ward_id      UUID NOT NULL REFERENCES wards(id),
  assigned_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  unassigned_at TIMESTAMPTZ,
  PRIMARY KEY (collector_id, ward_id)
);
CREATE INDEX collector_wards_ward_idx ON collector_wards (ward_id);

-- ---------- Properties ----------
CREATE TABLE properties (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  property_code   TEXT NOT NULL UNIQUE,         -- municipal property identification number
  ward_id         UUID NOT NULL REFERENCES wards(id),
  owner_id        UUID REFERENCES users(id),     -- citizen account; NULL until claimed
  owner_name      TEXT NOT NULL,
  address         TEXT NOT NULL,
  plinth_area_sqm NUMERIC(10,2) NOT NULL CHECK (plinth_area_sqm > 0),
  construction    construction_type NOT NULL,
  usage           usage_type NOT NULL,
  year_built      INTEGER NOT NULL CHECK (year_built BETWEEN 1800 AND 2200),
  is_active       BOOLEAN NOT NULL DEFAULT TRUE,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX properties_ward_idx  ON properties (ward_id);
CREATE INDEX properties_owner_idx ON properties (owner_id);
CREATE INDEX properties_search_idx ON properties (lower(owner_name), lower(address));

-- ---------- Configurable rates ----------
-- One row per configurable parameter value. UAV may be ward-specific (ward_id) or global (NULL).
-- is_official = FALSE marks PROTOTYPE values; only an admin may flip it, with source_reference.
CREATE TABLE tax_rate_configs (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  financial_year   TEXT NOT NULL CHECK (financial_year ~ '^[0-9]{4}-[0-9]{2}$'),
  param_type       rate_param_type NOT NULL,
  param_key        TEXT NOT NULL DEFAULT '*',   -- e.g. 'RCC', 'COMMERCIAL', or '*' for scalar parameters
  ward_id          UUID REFERENCES wards(id),   -- only meaningful for UAV
  value            NUMERIC(14,6) NOT NULL CHECK (value >= 0),
  is_official      BOOLEAN NOT NULL DEFAULT FALSE,
  source_reference TEXT,
  effective_from   DATE NOT NULL,
  effective_to     DATE,
  created_by       UUID NOT NULL REFERENCES users(id),
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (effective_to IS NULL OR effective_to >= effective_from),
  CHECK (ward_id IS NULL OR param_type = 'UAV'),
  CHECK (NOT is_official OR source_reference IS NOT NULL)
);
CREATE UNIQUE INDEX tax_rate_configs_active_uq
  ON tax_rate_configs (financial_year, param_type, param_key,
                       COALESCE(ward_id, '00000000-0000-0000-0000-000000000000'::uuid))
  WHERE effective_to IS NULL;

-- ---------- Assessments ----------
CREATE TABLE tax_assessments (
  id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  property_id        UUID NOT NULL REFERENCES properties(id),
  financial_year     TEXT NOT NULL CHECK (financial_year ~ '^[0-9]{4}-[0-9]{2}$'),
  assessed_on        DATE NOT NULL,
  -- inputs snapshot (so an old assessment can always be re-explained)
  plinth_area_sqm    NUMERIC(10,2) NOT NULL CHECK (plinth_area_sqm > 0),
  age_years          INTEGER NOT NULL CHECK (age_years >= 0),
  uav                NUMERIC(14,6) NOT NULL,
  f_struct           NUMERIC(8,4)  NOT NULL,
  f_use              NUMERIC(8,4)  NOT NULL,
  r_tax              NUMERIC(8,6)  NOT NULL CHECK (r_tax >= 0),
  -- outputs
  gross_base_value   NUMERIC(16,2) NOT NULL CHECK (gross_base_value >= 0),
  depreciation_rate  NUMERIC(6,4)  NOT NULL CHECK (depreciation_rate BETWEEN 0 AND 1),
  depreciation       NUMERIC(16,2) NOT NULL CHECK (depreciation >= 0),
  tax_payable        NUMERIC(14,2) NOT NULL CHECK (tax_payable >= 0),
  uses_prototype_rates BOOLEAN NOT NULL,         -- TRUE if any input config is_official = FALSE
  rate_config_ids    UUID[] NOT NULL,            -- tax_rate_configs rows used
  status             assessment_status NOT NULL DEFAULT 'CURRENT',
  created_by         UUID REFERENCES users(id),
  created_at         TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX tax_assessments_current_uq
  ON tax_assessments (property_id, financial_year) WHERE status = 'CURRENT';
CREATE INDEX tax_assessments_property_idx ON tax_assessments (property_id);

-- ---------- Collector devices & signing keys ----------
CREATE TABLE collector_devices (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  collector_id UUID NOT NULL REFERENCES collectors(id),
  label        TEXT NOT NULL,
  registered_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  revoked_at   TIMESTAMPTZ
);
CREATE INDEX collector_devices_collector_idx ON collector_devices (collector_id);

-- Only PUBLIC keys live here. Server private key is held outside the DB (env/secret store).
-- Device private keys are generated on the collector device and never leave it.
CREATE TABLE signing_keys (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  key_id       TEXT NOT NULL UNIQUE,            -- short id embedded in receipts (kid)
  owner_type   key_owner_type NOT NULL,
  device_id    UUID REFERENCES collector_devices(id),
  public_key   BYTEA NOT NULL CHECK (octet_length(public_key) = 32),  -- Ed25519 raw public key
  status       key_status NOT NULL DEFAULT 'ACTIVE',
  valid_from   TIMESTAMPTZ NOT NULL DEFAULT now(),
  revoked_at   TIMESTAMPTZ,
  CHECK ((owner_type = 'COLLECTOR_DEVICE') = (device_id IS NOT NULL))
);

-- ---------- Transactions ----------
CREATE TABLE transactions (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  idempotency_key  UUID NOT NULL UNIQUE,         -- generated by the client before first attempt
  assessment_id    UUID NOT NULL REFERENCES tax_assessments(id),
  property_id      UUID NOT NULL REFERENCES properties(id),
  payer_user_id    UUID REFERENCES users(id),    -- citizen self-payment
  collector_id     UUID REFERENCES collectors(id),-- field collection
  device_id        UUID REFERENCES collector_devices(id),
  channel          payment_channel NOT NULL,
  amount           NUMERIC(14,2) NOT NULL CHECK (amount > 0),
  status           txn_status NOT NULL,
  gateway_ref      TEXT,                         -- simulated gateway reference
  client_created_at TIMESTAMPTZ,                 -- device clock; informational only
  recorded_at      TIMESTAMPTZ NOT NULL DEFAULT now(),  -- server clock; authoritative
  CHECK ((payer_user_id IS NOT NULL) <> (collector_id IS NOT NULL))
);
-- Core double-payment guard: at most one COMPLETED payment per assessment.
CREATE UNIQUE INDEX transactions_one_completed_per_assessment_uq
  ON transactions (assessment_id) WHERE status = 'COMPLETED';
CREATE INDEX transactions_property_idx  ON transactions (property_id);
CREATE INDEX transactions_payer_idx     ON transactions (payer_user_id);
CREATE INDEX transactions_collector_idx ON transactions (collector_id);
CREATE INDEX transactions_recorded_idx  ON transactions (recorded_at);

CREATE TABLE digital_receipts (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  receipt_no     TEXT NOT NULL UNIQUE,
  transaction_id UUID NOT NULL REFERENCES transactions(id),
  kind           receipt_kind NOT NULL,
  payload        TEXT NOT NULL,                  -- canonical JSON string that was signed (byte-exact)
  signature      BYTEA NOT NULL CHECK (octet_length(signature) = 64),  -- Ed25519
  signing_key_id UUID NOT NULL REFERENCES signing_keys(id),
  issued_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (transaction_id, kind)
);

-- ---------- Synchronisation ----------
CREATE TABLE sync_records (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  idempotency_key UUID NOT NULL UNIQUE,          -- same key as the offline transaction
  collector_id    UUID NOT NULL REFERENCES collectors(id),
  device_id       UUID NOT NULL REFERENCES collector_devices(id),
  batch_id        UUID NOT NULL,
  payload         JSONB NOT NULL,                -- original offline item, preserved verbatim
  status          sync_status NOT NULL DEFAULT 'RECEIVED',
  conflict        conflict_type,
  conflict_detail TEXT,
  transaction_id  UUID REFERENCES transactions(id),
  received_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  processed_at    TIMESTAMPTZ,
  resolved_by     UUID REFERENCES users(id),
  resolved_at     TIMESTAMPTZ,
  resolution_note TEXT,
  CHECK ((status = 'CONFLICT') = (conflict IS NOT NULL) OR status = 'RESOLVED')
);
CREATE INDEX sync_records_status_idx    ON sync_records (status);
CREATE INDEX sync_records_collector_idx ON sync_records (collector_id, received_at);

-- ---------- Append-only audit log with hash chain ----------
CREATE TABLE audit_logs (
  id          BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  occurred_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  actor_id    UUID,                              -- no FK: log must outlive any user row
  actor_role  TEXT,
  action      TEXT NOT NULL,                     -- e.g. 'PAYMENT_COMPLETED', 'RATE_CHANGED'
  entity_type TEXT NOT NULL,
  entity_id   TEXT,
  detail      JSONB NOT NULL DEFAULT '{}'::jsonb,
  ip_address  INET,
  prev_hash   BYTEA,
  row_hash    BYTEA NOT NULL
);
CREATE INDEX audit_logs_entity_idx ON audit_logs (entity_type, entity_id);
CREATE INDEX audit_logs_actor_idx  ON audit_logs (actor_id, occurred_at);
CREATE INDEX audit_logs_time_idx   ON audit_logs (occurred_at);

CREATE FUNCTION audit_logs_chain() RETURNS trigger AS $$
DECLARE last_hash BYTEA;
BEGIN
  PERFORM pg_advisory_xact_lock(727001);          -- serialise chain writers
  SELECT row_hash INTO last_hash FROM audit_logs ORDER BY id DESC LIMIT 1;
  NEW.prev_hash := last_hash;
  NEW.row_hash  := sha256(convert_to(
      coalesce(encode(last_hash,'hex'),'') || '|' || NEW.occurred_at::text || '|' ||
      coalesce(NEW.actor_id::text,'') || '|' || NEW.action || '|' || NEW.entity_type || '|' ||
      coalesce(NEW.entity_id,'') || '|' || NEW.detail::text, 'UTF8'));
  RETURN NEW;
END $$ LANGUAGE plpgsql;
CREATE TRIGGER audit_logs_chain_trg BEFORE INSERT ON audit_logs
  FOR EACH ROW EXECUTE FUNCTION audit_logs_chain();

CREATE FUNCTION forbid_mutation() RETURNS trigger AS $$
BEGIN
  RAISE EXCEPTION '% on % is not permitted (append-only table)', TG_OP, TG_TABLE_NAME;
END $$ LANGUAGE plpgsql;
CREATE TRIGGER audit_logs_no_update BEFORE UPDATE OR DELETE ON audit_logs
  FOR EACH ROW EXECUTE FUNCTION forbid_mutation();
CREATE TRIGGER audit_logs_no_truncate BEFORE TRUNCATE ON audit_logs
  FOR EACH STATEMENT EXECUTE FUNCTION forbid_mutation();

-- Receipts and completed financial rows must not be rewritten either.
CREATE TRIGGER digital_receipts_no_update BEFORE UPDATE OR DELETE ON digital_receipts
  FOR EACH ROW EXECUTE FUNCTION forbid_mutation();

COMMIT;
