---- MODULE ThreeValuedDecisionGate ----
EXTENDS FiniteSets

\* Three-valued logic domain {T, F, U} from docs/THEORY_AND_MATH.md Section 3.2
Tri == {"T", "F", "U"}

\* Bounded rule sets: 2 required conditions (N_p) and 2 exception conditions (X_p)
ReqKeys == {"n1", "n2"}
ExcKeys == {"e1", "e2"}

VARIABLES
  access,        \* "allowed" | "denied" (Scope & RLS Gate)
  reqVals,       \* [ReqKeys -> Tri]
  excVals,       \* [ExcKeys -> Tri]
  hasConflict,   \* BOOLEAN (contradictory evidence / disputed)
  workerUp,      \* BOOLEAN (Stage 2 Decision Gateway / Port worker availability)
  workerOutput,  \* "applicable" | "not_applicable" | "insufficient_evidence" | "conflicting_evidence"
  stage,         \* "init" | "done"
  decision       \* "none" | "applicable" | "not_applicable" | "insufficient_evidence" | "conflicting_evidence" | "out_of_scope"

vars == <<access, reqVals, excVals, hasConflict, workerUp, workerOutput, stage, decision>>

\* Deterministic 3-valued logic gate Permit(p, x) (zero tokens)
Permit(rV, eV) ==
  IF (\E k \in ReqKeys : rV[k] = "F") \/ (\E k \in ExcKeys : eV[k] = "T")
  THEN "deny"
  ELSE IF (\E k \in ReqKeys : rV[k] = "U") \/ (\E k \in ExcKeys : eV[k] = "U")
       THEN "review"
       ELSE "eligible"

\* Explore every possible combination of inputs in Init
Init ==
  /\ access \in {"allowed", "denied"}
  /\ reqVals \in [ReqKeys -> Tri]
  /\ excVals \in [ExcKeys -> Tri]
  /\ hasConflict \in BOOLEAN
  /\ workerUp \in BOOLEAN
  /\ workerOutput \in {"applicable", "not_applicable", "insufficient_evidence", "conflicting_evidence"}
  /\ stage = "init"
  /\ decision = "none"

\* Multi-stage evaluation protocol (docs/DECISION_PROTOCOL.md Section 3 & 5)
Evaluate ==
  /\ stage = "init"
  /\ stage' = "done"
  /\ decision' =
       IF access = "denied"
       THEN "out_of_scope"
       ELSE LET gate == Permit(reqVals, excVals)
            IN IF gate = "deny"
               THEN "not_applicable"
               ELSE IF gate = "review"
                    THEN "insufficient_evidence"
                    ELSE IF hasConflict
                         THEN "conflicting_evidence"
                         ELSE IF ~workerUp
                              \* REQ-08 Degraded Mode: never auto-apply when worker is unavailable
                              THEN "insufficient_evidence"
                              ELSE workerOutput
  /\ UNCHANGED <<access, reqVals, excVals, hasConflict, workerUp, workerOutput>>

Next == Evaluate

Spec == Init /\ [][Next]_vars

\* ---- Invariants ----

\* 1. Scope & RLS boundary: denied access MUST ALWAYS yield out_of_scope
ScopeBoundaryEnforced ==
  (stage = "done" /\ access = "denied") => (decision = "out_of_scope")

\* 2. Deterministic deny: failed required condition or triggered exception MUST yield not_applicable (when in scope)
DenyNeverApplied ==
  (stage = "done" /\ access = "allowed" /\ Permit(reqVals, excVals) = "deny")
    => (decision = "not_applicable")

\* 3. Unknown preservation: unknown in any required/exception condition MUST NOT silently become applicable
UnknownNeverBecomesApplicable ==
  (stage = "done" /\ access = "allowed" /\ Permit(reqVals, excVals) = "review")
    => (decision = "insufficient_evidence")

\* 4. Conflict safety: conflicting evidence MUST NOT silently become applicable
ConflictNeverAutoApplied ==
  (stage = "done" /\ access = "allowed" /\ Permit(reqVals, excVals) = "eligible" /\ hasConflict)
    => (decision = "conflicting_evidence")

\* 5. REQ-08 Degraded mode safety: unavailable Stage 2 worker MUST hold as insufficient_evidence
DegradedWorkerNeverAutoApplies ==
  (stage = "done" /\ access = "allowed" /\ Permit(reqVals, excVals) = "eligible" /\ ~hasConflict /\ ~workerUp)
    => (decision = "insufficient_evidence")

====
