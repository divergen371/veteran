-- TimescaleDB events table (optional for Phase 1, target PostgreSQL + TimescaleDB)
-- Must be applied AFTER 0001_core.sql with the extension installed.
-- Treat as UNTESTED migration example until validated on pinned runtime versions.
BEGIN;
CREATE EXTENSION IF NOT EXISTS timescaledb;

CREATE TABLE execution_events (
  occurred_at timestamptz NOT NULL,
  event_id uuid NOT NULL DEFAULT gen_random_uuid(),
  receipt_id uuid REFERENCES ingest_receipts(id),
  project_id uuid NOT NULL REFERENCES projects(id),
  task_id uuid REFERENCES tasks(id),
  event_kind text NOT NULL,
  recorded_at timestamptz NOT NULL DEFAULT now(),
  payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  PRIMARY KEY(occurred_at, event_id)
);

-- by_range() is available in supported modern TimescaleDB releases.
SELECT create_hypertable('execution_events', by_range('occurred_at'), if_not_exists => TRUE);
CREATE INDEX execution_events_project_time ON execution_events (project_id, occurred_at DESC);
CREATE INDEX execution_events_kind_time ON execution_events (event_kind, occurred_at DESC);
COMMIT;
