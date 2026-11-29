defmodule Veteran.Repo.Migrations.CreateV03CoreSchema do
  use Ecto.Migration

  @doc """
  Veteran v0.3 core schema migration for pg-hardened (`app` schema, executed as `migrator` role).
  Requires admin-installed extensions in `public`: `vector`, `btree_gist`, `pgcrypto`.
  """
  def up do
    execute("""
    CREATE TABLE app.projects (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      slug text NOT NULL UNIQUE,
      name text NOT NULL,
      created_at timestamptz NOT NULL DEFAULT now(),
      CONSTRAINT project_slug_not_blank CHECK (length(trim(slug)) > 0)
    )
    """)

    execute("""
    CREATE TABLE app.tasks (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      project_id uuid NOT NULL REFERENCES app.projects(id),
      request_text text NOT NULL,
      request_sha256 text NOT NULL CHECK (request_sha256 ~ '^[0-9a-f]{64}$'),
      status text NOT NULL DEFAULT 'open' CHECK (status IN ('open','running','completed','cancelled','unknown')),
      created_at timestamptz NOT NULL DEFAULT now()
    )
    """)

    execute("CREATE INDEX tasks_by_project ON app.tasks(project_id, created_at DESC)")

    execute("""
    CREATE TABLE app.task_opportunities (
      task_id uuid PRIMARY KEY REFERENCES app.tasks(id),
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
    )
    """)

    execute("""
    CREATE TABLE app.evidence (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      project_id uuid NOT NULL REFERENCES app.projects(id),
      source_kind text NOT NULL,
      source_system text NOT NULL DEFAULT 'local_file',
      source_scope text,
      source_object_id text,
      source_version text,
      artifact_uri text NOT NULL,
      sha256 text NOT NULL CHECK (sha256 ~ '^[0-9a-f]{64}$'),
      content_hash_status text NOT NULL DEFAULT 'hashed' CHECK (content_hash_status IN ('hashed','external_unfetched','redacted')),
      source_state text NOT NULL DEFAULT 'active' CHECK (source_state IN ('active','vanished','redacted')),
      collected_at timestamptz NOT NULL DEFAULT now(),
      occurred_at timestamptz,
      visibility text NOT NULL DEFAULT 'project' CHECK (visibility IN ('project','restricted')),
      retention_policy text NOT NULL DEFAULT 'review_required',
      UNIQUE(project_id, sha256, artifact_uri)
    )
    """)

    execute("CREATE INDEX evidence_by_project ON app.evidence(project_id, collected_at DESC)")
    execute("CREATE INDEX evidence_by_source ON app.evidence(project_id, source_system, source_object_id)")

    execute("""
    CREATE TABLE app.observations (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      task_id uuid NOT NULL REFERENCES app.tasks(id),
      evidence_id uuid REFERENCES app.evidence(id),
      observed_kind text NOT NULL,
      observed_statement text NOT NULL,
      observed_at timestamptz,
      recorded_at timestamptz NOT NULL DEFAULT now(),
      observation_status text NOT NULL CHECK (observation_status IN ('observed','not_observed','uncertain'))
    )
    """)

    execute("""
    CREATE TABLE app.context_snapshots (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      task_id uuid NOT NULL REFERENCES app.tasks(id),
      replaces_snapshot_id uuid REFERENCES app.context_snapshots(id),
      captured_at timestamptz NOT NULL DEFAULT now(),
      known_at timestamptz NOT NULL DEFAULT now(),
      features_json jsonb NOT NULL DEFAULT '{}'::jsonb,
      source_hash text NOT NULL CHECK (source_hash ~ '^[0-9a-f]{64}$')
    )
    """)

    execute("CREATE INDEX context_by_task ON app.context_snapshots(task_id, captured_at DESC)")

    execute("""
    CREATE TABLE app.feature_vocabulary (
      feature_key text NOT NULL,
      vocabulary_version integer NOT NULL CHECK (vocabulary_version > 0),
      description text NOT NULL,
      value_type text NOT NULL CHECK (value_type IN ('boolean','integer','number','string','object')),
      unit text,
      PRIMARY KEY (feature_key, vocabulary_version)
    )
    """)

    execute("""
    CREATE TABLE app.context_features (
      context_snapshot_id uuid NOT NULL REFERENCES app.context_snapshots(id),
      feature_key text NOT NULL,
      vocabulary_version integer NOT NULL,
      value_json jsonb,
      epistemic text NOT NULL CHECK (epistemic IN ('observed','inferred','hypothesized','unknown')),
      source_kind text,
      evidence_id uuid REFERENCES app.evidence(id),
      PRIMARY KEY(context_snapshot_id, feature_key, vocabulary_version),
      FOREIGN KEY (feature_key, vocabulary_version) REFERENCES app.feature_vocabulary(feature_key, vocabulary_version),
      CHECK ((epistemic = 'unknown') = (value_json IS NULL))
    )
    """)

    execute("""
    CREATE TABLE app.cases (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      task_id uuid NOT NULL REFERENCES app.tasks(id),
      context_snapshot_id uuid NOT NULL REFERENCES app.context_snapshots(id),
      situation text NOT NULL,
      action_taken text,
      reported_outcome text NOT NULL DEFAULT 'unknown' CHECK (reported_outcome IN ('success','failure','unknown')),
      verification_status text NOT NULL DEFAULT 'not_verified' CHECK (verification_status IN ('not_verified','verified','disputed')),
      created_at timestamptz NOT NULL DEFAULT now()
    )
    """)

    execute("""
    CREATE TABLE app.case_evidence (
      case_id uuid NOT NULL REFERENCES app.cases(id),
      evidence_id uuid NOT NULL REFERENCES app.evidence(id),
      relation text NOT NULL CHECK (relation IN ('supports','challenges','context')),
      PRIMARY KEY(case_id, evidence_id, relation)
    )
    """)

    execute("""
    CREATE TABLE app.case_interpretations (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      case_id uuid NOT NULL REFERENCES app.cases(id),
      explanation text NOT NULL,
      derivation text NOT NULL CHECK (derivation IN ('hypothesized','inferred','validated')),
      support_status text NOT NULL CHECK (support_status IN ('unverified','corroborated','disputed','refuted')),
      source_evidence_id uuid REFERENCES app.evidence(id),
      replaces_interpretation_id uuid REFERENCES app.case_interpretations(id),
      recorded_at timestamptz NOT NULL DEFAULT now()
    )
    """)

    execute("""
    CREATE TABLE app.knowledge_items (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      owner_project_id uuid NOT NULL REFERENCES app.projects(id),
      kind text NOT NULL CHECK (kind IN ('principle','constraint','finding','verification')),
      sharing_scope text NOT NULL DEFAULT 'project_only' CHECK (sharing_scope IN ('project_only','global_approved')),
      created_at timestamptz NOT NULL DEFAULT now()
    )
    """)

    execute("""
    CREATE TABLE app.knowledge_revisions (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      item_id uuid NOT NULL REFERENCES app.knowledge_items(id),
      revision_number integer NOT NULL CHECK (revision_number > 0),
      statement text NOT NULL,
      applicability_json jsonb NOT NULL DEFAULT '{}'::jsonb,
      derivation text NOT NULL CHECK (derivation IN ('observed','inferred','hypothesized','imported')),
      support_status text NOT NULL CHECK (support_status IN ('unverified','corroborated','disputed','refuted')),
      content_sha256 text NOT NULL CHECK (content_sha256 ~ '^[0-9a-f]{64}$'),
      created_at timestamptz NOT NULL DEFAULT now(),
      UNIQUE(item_id, revision_number),
      UNIQUE(item_id, id)
    )
    """)

    execute("""
    CREATE TABLE app.applicability_rules (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      revision_id uuid NOT NULL REFERENCES app.knowledge_revisions(id),
      feature_key text NOT NULL,
      vocabulary_version integer NOT NULL,
      polarity text NOT NULL CHECK (polarity IN ('required','except')),
      operator text NOT NULL CHECK (operator IN ('eq','neq','in','gte','lte','exists')),
      expected_value_json jsonb NOT NULL,
      criticality text NOT NULL DEFAULT 'hard' CHECK (criticality IN ('hard','advisory')),
      source_evidence_id uuid REFERENCES app.evidence(id),
      FOREIGN KEY (feature_key, vocabulary_version) REFERENCES app.feature_vocabulary(feature_key, vocabulary_version)
    )
    """)

    execute("CREATE INDEX applicability_rules_by_revision ON app.applicability_rules(revision_id)")

    execute("""
    CREATE TABLE app.knowledge_effective_states (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      item_id uuid NOT NULL,
      revision_id uuid NOT NULL,
      valid_range tstzrange NOT NULL,
      system_range tstzrange NOT NULL,
      lifecycle text NOT NULL CHECK (lifecycle IN ('validated','promoted','challenged','deprecated')),
      FOREIGN KEY (item_id, revision_id) REFERENCES app.knowledge_revisions(item_id, id),
      CHECK (NOT isempty(valid_range)),
      CHECK (NOT isempty(system_range)),
      CHECK (lower_inc(valid_range) AND NOT upper_inc(valid_range)),
      CHECK (lower_inc(system_range) AND NOT upper_inc(system_range)),
      EXCLUDE USING gist (
        item_id WITH =,
        valid_range WITH &&,
        system_range WITH &&
      )
    )
    """)

    execute("CREATE INDEX effective_by_item ON app.knowledge_effective_states(item_id)")

    execute("""
    CREATE TABLE app.knowledge_events (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      item_id uuid NOT NULL REFERENCES app.knowledge_items(id),
      revision_id uuid REFERENCES app.knowledge_revisions(id),
      event_type text NOT NULL CHECK (event_type IN (
        'proposed','validated','promoted','challenged','deprecated','corrected',
        'approval_granted','approval_denied','sharing_approved','distribution_revoked'
      )),
      actor_id text NOT NULL,
      reason text NOT NULL,
      approval_ref text,
      occurred_at timestamptz NOT NULL,
      recorded_at timestamptz NOT NULL DEFAULT now()
    )
    """)

    execute("CREATE INDEX knowledge_events_by_item ON app.knowledge_events(item_id, recorded_at DESC)")

    execute("""
    CREATE TABLE app.knowledge_project_grants (
      item_id uuid NOT NULL REFERENCES app.knowledge_items(id),
      target_project_id uuid NOT NULL REFERENCES app.projects(id),
      approved_event_id uuid NOT NULL REFERENCES app.knowledge_events(id),
      granted_at timestamptz NOT NULL DEFAULT now(),
      PRIMARY KEY (item_id, target_project_id)
    )
    """)

    execute("""
    CREATE TABLE app.knowledge_edges (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      source_revision_id uuid NOT NULL REFERENCES app.knowledge_revisions(id),
      target_revision_id uuid NOT NULL REFERENCES app.knowledge_revisions(id),
      relation text NOT NULL CHECK (relation IN ('supports','challenges','generalizes','supersedes','requires','conflicts_with')),
      created_at timestamptz NOT NULL DEFAULT now(),
      CHECK (source_revision_id <> target_revision_id),
      UNIQUE(source_revision_id, target_revision_id, relation)
    )
    """)

    execute("""
    CREATE TABLE app.revision_evidence (
      revision_id uuid NOT NULL REFERENCES app.knowledge_revisions(id),
      evidence_id uuid NOT NULL REFERENCES app.evidence(id),
      relation text NOT NULL CHECK (relation IN ('supports','challenges','source')),
      PRIMARY KEY(revision_id, evidence_id, relation)
    )
    """)

    execute("""
    CREATE TABLE app.knowledge_embeddings_1024 (
      revision_id uuid NOT NULL REFERENCES app.knowledge_revisions(id),
      model_id text NOT NULL,
      embedding vector(1024) NOT NULL,
      created_at timestamptz NOT NULL DEFAULT now(),
      PRIMARY KEY(revision_id, model_id)
    )
    """)

    execute("""
    CREATE TABLE app.decisions (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      context_snapshot_id uuid NOT NULL REFERENCES app.context_snapshots(id),
      revision_id uuid NOT NULL REFERENCES app.knowledge_revisions(id),
      effective_state_id uuid REFERENCES app.knowledge_effective_states(id),
      evaluated_valid_at timestamptz NOT NULL,
      evaluated_known_at timestamptz NOT NULL,
      result text NOT NULL CHECK (result IN (
        'applicable','not_applicable','insufficient_evidence','conflicting_evidence','out_of_scope'
      )),
      input_sha256 text NOT NULL CHECK (input_sha256 ~ '^[0-9a-f]{64}$'),
      model_id text NOT NULL,
      model_config jsonb NOT NULL DEFAULT '{}'::jsonb,
      decision_details jsonb NOT NULL DEFAULT '{}'::jsonb,
      created_at timestamptz NOT NULL DEFAULT now()
    )
    """)

    execute("""
    CREATE TABLE app.context_comparisons (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      decision_id uuid NOT NULL REFERENCES app.decisions(id),
      source_case_id uuid REFERENCES app.cases(id),
      feature_key text NOT NULL,
      vocabulary_version integer NOT NULL,
      comparison_result text NOT NULL CHECK (comparison_result IN ('same','different','unknown','not_comparable')),
      criticality text NOT NULL DEFAULT 'hard' CHECK (criticality IN ('hard','advisory')),
      reason text NOT NULL,
      source_evidence_id uuid REFERENCES app.evidence(id),
      FOREIGN KEY (feature_key, vocabulary_version) REFERENCES app.feature_vocabulary(feature_key, vocabulary_version)
    )
    """)

    execute("""
    CREATE TABLE app.decision_features (
      decision_id uuid NOT NULL REFERENCES app.decisions(id),
      feature_key text NOT NULL,
      effect text NOT NULL CHECK (effect IN ('supports_apply','blocks_apply','forces_abstain','neutral')),
      reason text NOT NULL,
      PRIMARY KEY (decision_id, feature_key)
    )
    """)

    execute("""
    CREATE TABLE app.decision_evidence (
      decision_id uuid NOT NULL REFERENCES app.decisions(id),
      evidence_id uuid NOT NULL REFERENCES app.evidence(id),
      relation text NOT NULL CHECK (relation IN ('supports','challenges','context')),
      PRIMARY KEY(decision_id, evidence_id, relation)
    )
    """)

    execute("""
    CREATE TABLE app.verifications (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      decision_id uuid REFERENCES app.decisions(id),
      revision_id uuid REFERENCES app.knowledge_revisions(id),
      method text NOT NULL,
      status text NOT NULL CHECK (status IN ('passed','failed','not_run','inconclusive')),
      evidence_id uuid REFERENCES app.evidence(id),
      run_at timestamptz,
      CHECK (decision_id IS NOT NULL OR revision_id IS NOT NULL)
    )
    """)

    execute("""
    CREATE TABLE app.skill_catalog (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      owner_project_id uuid NOT NULL REFERENCES app.projects(id),
      skill_name text NOT NULL,
      skill_version text NOT NULL,
      artifact_sha256 text NOT NULL CHECK (artifact_sha256 ~ '^[0-9a-f]{64}$'),
      metadata_json jsonb NOT NULL DEFAULT '{}'::jsonb,
      UNIQUE(owner_project_id, skill_name, skill_version)
    )
    """)

    execute("""
    CREATE TABLE app.skill_bindings (
      skill_id uuid NOT NULL REFERENCES app.skill_catalog(id),
      revision_id uuid NOT NULL REFERENCES app.knowledge_revisions(id),
      purpose text NOT NULL,
      PRIMARY KEY(skill_id, revision_id)
    )
    """)

    execute("""
    CREATE TABLE app.artifact_distributions (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      revision_id uuid NOT NULL REFERENCES app.knowledge_revisions(id),
      skill_id uuid REFERENCES app.skill_catalog(id),
      target_project_id uuid REFERENCES app.projects(id),
      harness text NOT NULL CHECK (harness IN ('opencode','codex','hermes','antigravity','commandcode','cursor','ci')),
      artifact_kind text NOT NULL CHECK (artifact_kind IN ('skill','constraint','rule_doc','ci_check','hook')),
      target_path text NOT NULL,
      artifact_sha256 text NOT NULL CHECK (artifact_sha256 ~ '^[0-9a-f]{64}$'),
      distribution_status text NOT NULL DEFAULT 'active' CHECK (distribution_status IN ('active','stale','revoked')),
      distributed_at timestamptz NOT NULL DEFAULT now(),
      revoked_at timestamptz,
      revocation_event_id uuid REFERENCES app.knowledge_events(id)
    )
    """)

    execute("CREATE INDEX distributions_by_revision ON app.artifact_distributions(revision_id, distribution_status)")

    execute("""
    CREATE TABLE app.compaction_runs (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      project_id uuid NOT NULL REFERENCES app.projects(id),
      kind text NOT NULL CHECK (kind IN ('episodic','semantic','procedural')),
      status text NOT NULL DEFAULT 'proposed' CHECK (status IN ('proposed','review','validated','rejected')),
      algorithm_id text NOT NULL,
      input_snapshot_sha256 text NOT NULL CHECK (input_snapshot_sha256 ~ '^[0-9a-f]{64}$'),
      output_manifest jsonb NOT NULL DEFAULT '{}'::jsonb,
      created_at timestamptz NOT NULL DEFAULT now()
    )
    """)

    execute("""
    CREATE TABLE app.compaction_case_inputs (
      run_id uuid NOT NULL REFERENCES app.compaction_runs(id),
      case_id uuid NOT NULL REFERENCES app.cases(id),
      PRIMARY KEY(run_id, case_id)
    )
    """)

    execute("""
    CREATE TABLE app.compaction_revision_outputs (
      run_id uuid NOT NULL REFERENCES app.compaction_runs(id),
      revision_id uuid NOT NULL REFERENCES app.knowledge_revisions(id),
      PRIMARY KEY(run_id, revision_id)
    )
    """)

    execute("""
    CREATE TABLE app.ingest_receipts (
      id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
      project_id uuid NOT NULL REFERENCES app.projects(id),
      connector_name text NOT NULL,
      source_event_id text NOT NULL,
      ingested_at timestamptz NOT NULL DEFAULT now(),
      UNIQUE(project_id, connector_name, source_event_id)
    )
    """)

    execute("""
    CREATE TABLE app.ingest_checkpoints (
      project_id uuid NOT NULL REFERENCES app.projects(id),
      connector_name text NOT NULL,
      cursor_json jsonb NOT NULL DEFAULT '{}'::jsonb,
      updated_at timestamptz NOT NULL DEFAULT now(),
      PRIMARY KEY (project_id, connector_name)
    )
    """)
  end

  def down do
    tables = [
      "app.ingest_checkpoints",
      "app.ingest_receipts",
      "app.compaction_revision_outputs",
      "app.compaction_case_inputs",
      "app.compaction_runs",
      "app.artifact_distributions",
      "app.skill_bindings",
      "app.skill_catalog",
      "app.verifications",
      "app.decision_evidence",
      "app.decision_features",
      "app.context_comparisons",
      "app.decisions",
      "app.knowledge_embeddings_1024",
      "app.revision_evidence",
      "app.knowledge_edges",
      "app.knowledge_project_grants",
      "app.knowledge_events",
      "app.knowledge_effective_states",
      "app.applicability_rules",
      "app.knowledge_revisions",
      "app.knowledge_items",
      "app.case_interpretations",
      "app.case_evidence",
      "app.cases",
      "app.context_features",
      "app.feature_vocabulary",
      "app.context_snapshots",
      "app.observations",
      "app.evidence",
      "app.task_opportunities",
      "app.tasks",
      "app.projects"
    ]

    Enum.each(tables, fn table -> execute("DROP TABLE IF EXISTS #{table}") end)
  end
end
