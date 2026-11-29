---
name: verify-bitemporal-distribution
description: Verify bitemporal knowledge lifecycle transitions, approval-gated promotion, and closed-loop artifact distribution invalidation using TLA+/TLC. Use whenever changing knowledge_effective_states, knowledge_events, artifact_distributions, promotion/challenge/deprecation transactions, or sync_distributions logic.
---

# Verify Bitemporal Lifecycle & Distribution Invalidation

## What this verifies

- **Property**: Under any interleaving of verification, approval, bitemporal promotion/retroactive correction, harness distribution (`sync_distributions`), and invalidation (`challenged` / `deprecated`), (1) every `(valid_time, system_time)` point resolves to at most one `knowledge_effective_states` row, (2) no revision becomes `promoted` without both verification and `approval_granted`, and (3) no harness keeps an `active` `artifact_distributions` entry for a revision whose current open effective state is `challenged` or `deprecated`.
- **Harm if broken**: Refuted or deprecated principles remain `active` in OpenCode or other harnesses and silently poison future agent runs, or bitemporal history becomes ambiguous so past decisions cannot be reproduced.

## Coverage & sync record

- **Model**: `formal/tla/KnowledgeLifecycleDistribution.tla`
- **Config**: `formal/tla/KnowledgeLifecycleDistribution.cfg`
- **Covered design & code**:
  - `database/migrations/0001_core.sql` (`knowledge_effective_states`, `knowledge_events`)
  - `database/tests/001_bitemporal_as_of.sql`
  - `docs/DATA_MODEL.md` (Section 5: Bitemporal, Section 7: Lifecycle/Approval, Section 8: `artifact_distributions`)
  - `docs/DECISION_PROTOCOL.md` (Section 7: separation of decision, promotion, and distribution invalidation)
- **Last synced commit**: `UNCOMMITTED` (update to `git rev-parse HEAD` after initial commit and whenever the model is confirmed to match updated code).

Only advance **Last synced commit** after confirming that every action and atomic transaction boundary in `KnowledgeLifecycleDistribution.tla` still matches the real SQL/Ecto implementation.

## How to run

Run TLC from the repository root:

```bash
java -XX:+UseParallelGC -cp "${TLA2TOOLS_JAR:-$HOME/.local/share/mise/installs/http-tla2tools/1.7.4/tla2tools.jar}" tlc2.TLC \
  -cleanup \
  -workers auto \
  -config formal/tla/KnowledgeLifecycleDistribution.cfg \
  formal/tla/KnowledgeLifecycleDistribution.tla
```

Read every TLC result with the `/statechart` skill:
- On an invariant violation, `/statechart` turns the counterexample into the shortest path in plain words.
- On a pass, `/statechart` renders the state transition chart.

## Telling a real bug from a modeling error

1. **Invariant fails after a code/design change**: Check whether the counterexample sequence is actually reachable in the SQL/Ecto transactions (for example, `ChallengeOrDeprecate` updating `knowledge_effective_states` and `artifact_distributions` in separate transactions, or `DistributeRevision` not locking/checking the current open `promoted` state). If reachable in code, it is a **real bug** — report the counterexample in code terms and do not weaken the invariant.
2. **Model no longer matches intended behavior**: If an intentional design change adds a new lifecycle state or changes transaction boundaries, update `KnowledgeLifecycleDistribution.tla` to reflect the exact new atomic steps, rerun TLC, and verify it fails on a broken variant before advancing **Last synced commit**.

## Scope & bounds

- **Checked**: 1 `knowledge_item`, 2 revisions (`rev1`, `rev2`), 2 harnesses (`opencode`, `codex`), 2 discrete valid times (`1..2`), system clock up to `MaxSysTime = 3`.
- **Not checked**: Multi-item `conflicts_with` / `requires` graphs, PostgreSQL RLS enforcement (`project_only` / `global_approved`), SQL syntax/index performance, and physical file hash drift on disk.
