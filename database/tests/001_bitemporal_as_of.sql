-- INTEGRATION TEST DRAFT: run in isolated dev DB after 0001_core.sql.
-- The transaction is rolled back. This script has NOT been executed in a live database.
BEGIN;

INSERT INTO projects(id, slug, name) VALUES
  ('00000000-0000-4000-8000-000000000001', 'temporal-fixture', 'Bitemporal Fixture');

INSERT INTO knowledge_items(id, owner_project_id, kind) VALUES
  ('00000000-0000-4000-8000-000000000010', '00000000-0000-4000-8000-000000000001', 'principle');

INSERT INTO knowledge_revisions(
  id,item_id,revision_number,statement,derivation,support_status,content_sha256
) VALUES
  ('00000000-0000-4000-8000-000000000011','00000000-0000-4000-8000-000000000010',1,'暫定的な原因推定','inferred','unverified',repeat('a',64)),
  ('00000000-0000-4000-8000-000000000012','00000000-0000-4000-8000-000000000010',2,'後日に得られた原因解釈','inferred','corroborated',repeat('b',64));

INSERT INTO knowledge_effective_states(
 item_id,revision_id,valid_range,system_range,lifecycle
) VALUES
 ('00000000-0000-4000-8000-000000000010',
  '00000000-0000-4000-8000-000000000011',
  tstzrange('2026-01-01 00:00+00',NULL,'[)'),
  tstzrange('2026-01-10 00:00+00','2026-03-01 00:00+00','[)'),
  'validated'),
 ('00000000-0000-4000-8000-000000000010',
  '00000000-0000-4000-8000-000000000012',
  tstzrange('2026-01-01 00:00+00',NULL,'[)'),
  tstzrange('2026-03-01 00:00+00',NULL,'[)'),
  'promoted');

DO $$
DECLARE
  before_id uuid;
  after_id uuid;
  overlap_rejected boolean := false;
BEGIN
  SELECT revision_id INTO STRICT before_id FROM knowledge_effective_states
  WHERE item_id='00000000-0000-4000-8000-000000000010'
    AND valid_range @> '2026-02-01 00:00+00'::timestamptz
    AND system_range @> '2026-02-01 00:00+00'::timestamptz;
  SELECT revision_id INTO STRICT after_id FROM knowledge_effective_states
  WHERE item_id='00000000-0000-4000-8000-000000000010'
    AND valid_range @> '2026-02-01 00:00+00'::timestamptz
    AND system_range @> '2026-04-01 00:00+00'::timestamptz;
  IF before_id <> '00000000-0000-4000-8000-000000000011'::uuid
      OR after_id <> '00000000-0000-4000-8000-000000000012'::uuid THEN
    RAISE EXCEPTION 'As-of temporal replay failed';
  END IF;

  BEGIN
    INSERT INTO knowledge_effective_states(item_id,revision_id,valid_range,system_range,lifecycle)
    VALUES (
      '00000000-0000-4000-8000-000000000010',
      '00000000-0000-4000-8000-000000000012',
      tstzrange('2026-02-01 00:00+00',NULL,'[)'),
      tstzrange('2026-03-15 00:00+00',NULL,'[)'),
      'promoted'
    );
  EXCEPTION WHEN exclusion_violation THEN
    overlap_rejected := true;
  END;
  IF NOT overlap_rejected THEN
    RAISE EXCEPTION 'Double authoritative state was not rejected';
  END IF;
END;
$$;

ROLLBACK;
