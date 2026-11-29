-- Agent Knowledge Warehouse / core registry (design draft, NOT verified against live PostgreSQL)
-- Target: PostgreSQL 18 + pgvector. Run only in an isolated development database.
-- No auth/RLS, approval triggers or blob storage are provisioned here: DO NOT use as production schema.
BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS btree_gist;
CREATE EXTENSION IF NOT EXISTS vector;

CREATE TABLE projects (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text NOT NULL UNIQUE,
  name text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT project_slug_not_blank CHECK (length(trim(slug)) > 0)
);

CREATE TABLE tasks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id uuid NOT NULL REFERENCES projects(id),
  request_text text NOT NULL,
  request_sha256 text NOT NULL CHECK (request_sha256 ~ '^[0-9a-f]{64}$'),
  status text NOT NULL DEFAULT 'open' CHECK (status IN ('open','running','completed','cancelled','unknown')),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX tasks_by_project ON tasks(project_id, created_at DESC);

CREATE TABLE task_opportunities (
  task_id uuid PRIMARY KEY REFERENCES tasks(id),
  eligible boolean,
  selected boolean,
  attempted boolean,
  completed boolean,
  verified boolean,
  outcome text NOT NULL DEFAULT 'unknown' CHECK (outcome IN ('success','failure','unknown')),
  missing_reason text,
  recorded_at timestamptz NOT NULL DEFAULT now(),
  CHECK (NOT (verified IS TRUE AND attempted IS NOT TRUE)),
  CHECK (NOT (completed IS TRUE AND attempted IS NOT TRUE))
);

CREATE TABLE evidence (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id uuid NOT NULL REFERENCES projects(id),
  source_kind text NOT NULL,
  artifact_uri text NOT NULL,
  sha256 text NOT NULL CHECK (sha256 ~ '^[0-9a-f]{64}$'),
  collected_at timestamptz NOT NULL DEFAULT now(),
  occurred_at timestamptz,
  visibility text NOT NULL DEFAULT 'project' CHECK (visibility IN ('project','restricted')),
  retention_policy text NOT NULL DEFAULT 'review_required',
  UNIQUE(project_id, sha256, artifact_uri)
);
CREATE INDEX evidence_by_project ON evidence(project_id, collected_at DESC);

CREATE TABLE observations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  task_id uuid NOT NULL REFERENCES tasks(id),
  evidence_id uuid REFERENCES evidence(id),
  observed_kind text NOT NULL,
  observed_statement text NOT NULL,
  observed_at timestamptz,
  recorded_at timestamptz NOT NULL DEFAULT now(),
  observation_status text NOT NULL CHECK (observation_status IN ('observed','not_observed','uncertain'))
);

CREATE TABLE context_snapshots (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  task_id uuid NOT NULL REFERENCES tasks(id),
  captured_at timestamptz NOT NULL DEFAULT now(),
  known_at timestamptz NOT NULL DEFAULT now(),
  features_json jsonb NOT NULL DEFAULT '{}'::jsonb,
  source_hash text NOT NULL CHECK (source_hash ~ '^[0-9a-f]{64}$')
);
CREATE INDEX context_by_task ON context_snapshots(task_id, captured_at DESC);

CREATE TABLE feature_vocabulary (
  feature_key text NOT NULL,
  vocabulary_version integer NOT NULL CHECK (vocabulary_version > 0),
  description text NOT NULL,
  value_type text NOT NULL CHECK (value_type IN ('boolean','integer','number','string','object')),
  unit text,
  PRIMARY KEY (feature_key, vocabulary_version)
);

CREATE TABLE context_features (
  context_snapshot_id uuid NOT NULL REFERENCES context_snapshots(id),
  feature_key text NOT NULL,
  vocabulary_version integer NOT NULL,
  value_json jsonb,
  epistemic text NOT NULL CHECK (epistemic IN ('observed','inferred','hypothesized','unknown')),
  source_kind text,
  evidence_id uuid REFERENCES evidence(id),
  PRIMARY KEY(context_snapshot_id, feature_key, vocabulary_version),
  FOREIGN KEY (feature_key, vocabulary_version) REFERENCES feature_vocabulary(feature_key, vocabulary_version),
  CHECK ((epistemic = 'unknown') = (value_json IS NULL))
);

CREATE TABLE cases (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  task_id uuid NOT NULL REFERENCES tasks(id),
  context_snapshot_id uuid NOT NULL REFERENCES context_snapshots(id),
  situation text NOT NULL,
  action_taken text,
  reported_outcome text NOT NULL DEFAULT 'unknown' CHECK(reported_outcome IN ('success','failure','unknown')),
  verification_status text NOT NULL DEFAULT 'not_verified' CHECK(verification_status IN ('not_verified','verified','disputed')),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE case_evidence (
  case_id uuid NOT NULL REFERENCES cases(id),
  evidence_id uuid NOT NULL REFERENCES evidence(id),
  relation text NOT NULL CHECK(relation IN ('supports','challenges','context')),
  PRIMARY KEY(case_id, evidence_id, relation)
);

CREATE TABLE case_interpretations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  case_id uuid NOT NULL REFERENCES cases(id),
  explanation text NOT NULL,
  derivation text NOT NULL CHECK(derivation IN ('hypothesized','inferred','validated')),
  support_status text NOT NULL CHECK(support_status IN ('unverified','corroborated','disputed','refuted')),
  source_evidence_id uuid REFERENCES evidence(id),
  replaces_interpretation_id uuid REFERENCES case_interpretations(id),
  recorded_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE knowledge_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_project_id uuid NOT NULL REFERENCES projects(id),
  kind text NOT NULL CHECK(kind IN ('principle','constraint','finding','verification')),
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE knowledge_revisions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  item_id uuid NOT NULL REFERENCES knowledge_items(id),
  revision_number integer NOT NULL CHECK(revision_number > 0),
  statement text NOT NULL,
  applicability_json jsonb NOT NULL DEFAULT '{}'::jsonb,
  derivation text NOT NULL CHECK(derivation IN ('observed','inferred','hypothesized','imported')),
  support_status text NOT NULL CHECK(support_status IN ('unverified','corroborated','disputed','refuted')),
  content_sha256 text NOT NULL CHECK(content_sha256 ~ '^[0-9a-f]{64}$'),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(item_id, revision_number),
  UNIQUE(item_id, id)  -- used to enforce effective revision belongs to the item
);

-- Bitemporal authoritative projection: for one item, a (valid_time, system_time)
-- pair can resolve to at most one revision. Candidate revisions do not appear here.
-- Closing system_range is an UPDATE of a projection, not of immutable evidence/revisions.
CREATE TABLE knowledge_effective_states (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  item_id uuid NOT NULL,
  revision_id uuid NOT NULL,
  valid_range tstzrange NOT NULL,
  system_range tstzrange NOT NULL,
  lifecycle text NOT NULL CHECK(lifecycle IN ('validated','promoted','challenged','deprecated')),
  FOREIGN KEY (item_id, revision_id) REFERENCES knowledge_revisions(item_id, id),
  CHECK (NOT isempty(valid_range)),
  CHECK (NOT isempty(system_range)),
  CHECK (lower_inc(valid_range) AND NOT upper_inc(valid_range)),
  CHECK (lower_inc(system_range) AND NOT upper_inc(system_range)),
  EXCLUDE USING gist (
    item_id WITH =,
    valid_range WITH &&,
    system_range WITH &&
  )
);
CREATE INDEX effective_by_item ON knowledge_effective_states(item_id);

CREATE TABLE knowledge_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  item_id uuid NOT NULL REFERENCES knowledge_items(id),
  revision_id uuid REFERENCES knowledge_revisions(id),
  event_type text NOT NULL CHECK(event_type IN (
    'proposed','validated','promoted','challenged','deprecated','corrected','approval_granted','approval_denied'
  )),
  actor_id text NOT NULL,
  reason text NOT NULL,
  approval_ref text,
  occurred_at timestamptz NOT NULL,
  recorded_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX knowledge_events_by_item ON knowledge_events(item_id, recorded_at DESC);

CREATE TABLE knowledge_edges (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  source_revision_id uuid NOT NULL REFERENCES knowledge_revisions(id),
  target_revision_id uuid NOT NULL REFERENCES knowledge_revisions(id),
  relation text NOT NULL CHECK(relation IN ('supports','challenges','generalizes','supersedes','requires','conflicts_with')),
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK(source_revision_id <> target_revision_id),
  UNIQUE(source_revision_id, target_revision_id, relation)
);

CREATE TABLE revision_evidence (
  revision_id uuid NOT NULL REFERENCES knowledge_revisions(id),
  evidence_id uuid NOT NULL REFERENCES evidence(id),
  relation text NOT NULL CHECK(relation IN ('supports','challenges','source')),
  PRIMARY KEY(revision_id, evidence_id, relation)
);

-- Initial embedding profile: BGE-M3 (1024 dimensions). New profiles with other
-- dimensions require an additional table/index or a migration; never pad/truncate.
CREATE TABLE knowledge_embeddings_1024 (
  revision_id uuid NOT NULL REFERENCES knowledge_revisions(id),
  model_id text NOT NULL,
  embedding vector(1024) NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY(revision_id, model_id)
);
-- Exact nearest neighbor search is the initial default; create HNSW after measurement.

CREATE TABLE decisions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  context_snapshot_id uuid NOT NULL REFERENCES context_snapshots(id),
  revision_id uuid NOT NULL REFERENCES knowledge_revisions(id),
  result text NOT NULL CHECK(result IN (
    'applicable','not_applicable','insufficient_evidence','conflicting_evidence','out_of_scope'
  )),
  input_sha256 text NOT NULL CHECK(input_sha256 ~ '^[0-9a-f]{64}$'),
  model_id text NOT NULL,
  model_config jsonb NOT NULL DEFAULT '{}'::jsonb,
  decision_details jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE decision_evidence (
  decision_id uuid NOT NULL REFERENCES decisions(id),
  evidence_id uuid NOT NULL REFERENCES evidence(id),
  relation text NOT NULL CHECK(relation IN ('supports','challenges','context')),
  PRIMARY KEY(decision_id, evidence_id, relation)
);

CREATE TABLE verifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  decision_id uuid REFERENCES decisions(id),
  revision_id uuid REFERENCES knowledge_revisions(id),
  method text NOT NULL,
  status text NOT NULL CHECK(status IN ('passed','failed','not_run','inconclusive')),
  evidence_id uuid REFERENCES evidence(id),
  run_at timestamptz,
  CHECK(decision_id IS NOT NULL OR revision_id IS NOT NULL)
);

CREATE TABLE skill_catalog (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_project_id uuid NOT NULL REFERENCES projects(id),
  skill_name text NOT NULL,
  skill_version text NOT NULL,
  artifact_sha256 text NOT NULL CHECK (artifact_sha256 ~ '^[0-9a-f]{64}$'),
  metadata_json jsonb NOT NULL DEFAULT '{}'::jsonb,
  UNIQUE(owner_project_id, skill_name, skill_version)
);

CREATE TABLE skill_bindings (
  skill_id uuid NOT NULL REFERENCES skill_catalog(id),
  revision_id uuid NOT NULL REFERENCES knowledge_revisions(id),
  purpose text NOT NULL,
  PRIMARY KEY(skill_id, revision_id)
);

CREATE TABLE compaction_runs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id uuid NOT NULL REFERENCES projects(id),
  kind text NOT NULL CHECK(kind IN ('episodic','semantic','procedural')),
  status text NOT NULL DEFAULT 'proposed' CHECK(status IN ('proposed','review','validated','rejected')),
  algorithm_id text NOT NULL,
  input_snapshot_sha256 text NOT NULL CHECK(input_snapshot_sha256 ~ '^[0-9a-f]{64}$'),
  output_manifest jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE compaction_case_inputs (
  run_id uuid NOT NULL REFERENCES compaction_runs(id),
  case_id uuid NOT NULL REFERENCES cases(id),
  PRIMARY KEY(run_id, case_id)
);
CREATE TABLE compaction_revision_outputs (
  run_id uuid NOT NULL REFERENCES compaction_runs(id),
  revision_id uuid NOT NULL REFERENCES knowledge_revisions(id),
  PRIMARY KEY(run_id, revision_id)
);

-- Cross-time dedup lives in a normal table, even if the execution event table
-- becomes a TimescaleDB hypertable partitioned by occurred_at.
CREATE TABLE ingest_receipts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  project_id uuid NOT NULL REFERENCES projects(id),
  connector_name text NOT NULL,
  source_event_id text NOT NULL,
  ingested_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(project_id, connector_name, source_event_id)
);

COMMIT;
