---- MODULE IngestionIdempotency ----
EXTENDS Integers, FiniteSets

Events == {"ev1", "ev2"}

VARIABLES
  receipts,       \* SUBSET Events: recorded in ingest_receipts
  evidenceState,  \* [Events -> {"none", "active", "vanished"}]
  ingestCount,    \* [Events -> 0..2]: number of times evidence was newly ingested
  cursor          \* 0..3: monotonically non-decreasing checkpoint

vars == <<receipts, evidenceState, ingestCount, cursor>>

Init ==
  /\ receipts = {}
  /\ evidenceState = [e \in Events |-> "none"]
  /\ ingestCount = [e \in Events |-> 0]
  /\ cursor = 0

\* Ingest event e: if already in receipts, skip; otherwise record receipt + active evidence
IngestEvent(e) ==
  /\ cursor < 3
  /\ IF e \in receipts
     THEN /\ UNCHANGED <<receipts, evidenceState, ingestCount>>
          /\ cursor' = cursor + 1
     ELSE /\ receipts' = receipts \cup {e}
          /\ evidenceState' = [evidenceState EXCEPT ![e] = "active"]
          /\ ingestCount' = [ingestCount EXCEPT ![e] = @ + 1]
          /\ cursor' = cursor + 1

\* Source disappears: mark active evidence as vanished tombstone (never deleted)
MarkVanished(e) ==
  /\ cursor < 3
  /\ evidenceState[e] = "active"
  /\ evidenceState' = [evidenceState EXCEPT ![e] = "vanished"]
  /\ cursor' = cursor + 1
  /\ UNCHANGED <<receipts, ingestCount>>

Next ==
  \/ \E e \in Events : IngestEvent(e)
  \/ \E e \in Events : MarkVanished(e)

Spec == Init /\ [][Next]_vars

\* Invariant 1: Every event is newly ingested at most once (idempotency)
AtMostOnceIngest ==
  \A e \in Events : ingestCount[e] <= 1

\* Invariant 2: Once ingested (in receipts), evidence row is never physically deleted
TombstonePreserved ==
  \A e \in Events : (e \in receipts) => (evidenceState[e] \in {"active", "vanished"})

====
