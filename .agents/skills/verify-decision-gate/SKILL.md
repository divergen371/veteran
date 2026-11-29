---
name: verify-decision-gate
description: Verify the deterministic 3-valued logic gate Permit(p, x), pre-retrieval scope boundary, conflict handling, and REQ-08 degraded-mode abstention using TLA+/TLC. Use whenever changing applicability_rules evaluation, Decision Gateway routing, or degraded-mode fallback logic.
---

# Verify 3-Valued Decision Gate & Degraded Mode

## What this verifies

- **Property**: Over every combination of access scope (`allowed` / `denied`), 3-valued required and exception conditions (`T` / `F` / `U`), conflicting evidence, and Stage 2 worker availability (`up` / `down`), (1) out-of-scope requests always return `out_of_scope`, (2) failed required conditions or triggered exceptions always return `not_applicable`, (3) unknown conditions or an unavailable Stage 2 worker never silently coerce to `applicable` and instead hold as `insufficient_evidence`, and (4) conflicting evidence never auto-applies.
- **Harm if broken**: Unobserved preconditions (`unknown`) or a crashed Port worker silently coerce to `applicable`, applying invalid constraints/Skills to unrelated work, or leaking cross-project knowledge.

## Coverage & sync record

- **Model**: `formal/tla/ThreeValuedDecisionGate.tla`
- **Config**: `formal/tla/ThreeValuedDecisionGate.cfg`
- **Covered design & code**:
  - `docs/THEORY_AND_MATH.md` (Section 3.2: 3-valued logic `Permit(p, x)`)
  - `docs/DECISION_PROTOCOL.md` (Section 2: return labels, Section 3: multi-stage flow, Section 5: `REQ-08` degraded mode)
  - `docs/DATA_MODEL.md` (Section 4: `context_features`, `applicability_rules`)
  - `fixtures/evaluation_cases.jsonl` (`E01`–`E12`)
- **Last synced commit**: `1f48baf`

Only advance **Last synced commit** after confirming that the Elixir/OTP `Permit(p, x)` evaluator and Decision Gateway fallback match `ThreeValuedDecisionGate.tla`.

## How to run

Run TLC from the repository root:

```bash
java -XX:+UseParallelGC -cp "${TLA2TOOLS_JAR:-$HOME/.local/share/mise/installs/http-tla2tools/1.7.4/tla2tools.jar}" tlc2.TLC \
  -cleanup \
  -workers auto \
  -config formal/tla/ThreeValuedDecisionGate.cfg \
  formal/tla/ThreeValuedDecisionGate.tla
```

Read every TLC result with the `/statechart` skill:
- On an invariant violation, `/statechart` turns the counterexample into the shortest path in plain words.
- On a pass, `/statechart` renders the state transition chart.

## Telling a real bug from a modeling error

1. **Invariant fails after a code/design change**: Check whether the counterexample input combination (e.g., `reqVals = [n1 |-> "T", n2 |-> "U"]` or `workerUp = FALSE`) can reach `applicable` in the Elixir evaluator or Decision Gateway. If so, it is a **real bug** — report the counterexample in code terms and do not weaken the invariant.
2. **Model no longer matches intended behavior**: If an intentional design change introduces soft/advisory `unknown` handling that routes to Stage 2 instead of immediate `insufficient_evidence`, update both `Permit(p, x)` and the corresponding invariant in `ThreeValuedDecisionGate.tla`, verify it fails on a broken variant, and then advance **Last synced commit**.

## Scope & bounds

- **Checked**: Exhaustive truth-table exploration over 2 required conditions (`n1`, `n2`), 2 exception conditions (`e1`, `e2`), 2 access states, 2 conflict states, 2 worker availability states, and 4 Stage 2 worker outputs.
- **Not checked**: Concrete operator semantics (`gte`, `lte`, `in`, JSON type checking), RRF ranking scores, embedding similarity, and PostgreSQL RLS SQL syntax.
