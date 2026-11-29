---- MODULE KnowledgeLifecycleDistribution ----
EXTENDS Integers, FiniteSets

\* Bounds for finite-state model checking
CONSTANTS
  Revisions,   \* e.g. {"rev1", "rev2"}
  Harnesses,   \* e.g. {"opencode", "codex"}
  ValidTimes,  \* e.g. {1, 2}
  MaxSysTime   \* e.g. 3

\* Open upper bounds for half-open intervals [start, end)
InfValid == 3
InfSys   == MaxSysTime + 1

VARIABLES
  sysTime,         \* Current system clock tick (1..MaxSysTime)
  verified,        \* [Revisions -> BOOLEAN]: independent Verification passed
  approved,        \* [Revisions -> BOOLEAN]: approval_granted event recorded
  effectiveStates, \* Set of projections in knowledge_effective_states
  distributions    \* [Revisions \X Harnesses -> {"none", "active", "stale", "revoked"}]

vars == <<sysTime, verified, approved, effectiveStates, distributions>>

TypeOK ==
  /\ sysTime \in 1..MaxSysTime
  /\ verified \in [Revisions -> BOOLEAN]
  /\ approved \in [Revisions -> BOOLEAN]
  /\ distributions \in [Revisions \X Harnesses -> {"none", "active", "stale", "revoked"}]
  /\ \A s \in effectiveStates :
       /\ s.rev \in Revisions
       /\ s.vStart \in ValidTimes
       /\ s.vEnd \in ValidTimes \cup {InfValid}
       /\ s.vStart < s.vEnd
       /\ s.sStart \in 1..MaxSysTime
       /\ s.sEnd \in (1..MaxSysTime) \cup {InfSys}
       /\ s.sStart < s.sEnd
       /\ s.lifecycle \in {"validated", "promoted", "challenged", "deprecated"}

Init ==
  /\ sysTime = 1
  /\ verified = [r \in Revisions |-> FALSE]
  /\ approved = [r \in Revisions |-> FALSE]
  /\ effectiveStates = {}
  /\ distributions = [p \in Revisions \X Harnesses |-> "none"]

\* Half-open interval [a1, b1) overlaps [a2, b2)
Overlaps(a1, b1, a2, b2) == (a1 < b2) /\ (a2 < b1)

\* Current open effective state for revision r
HasOpenLifecycle(r, statesSet) ==
  \E s \in effectiveStates :
    s.rev = r /\ s.sEnd = InfSys /\ s.lifecycle \in statesSet

\* 1. Independent verification (verifications.status = 'passed')
VerifyRevision(r) ==
  /\ ~verified[r]
  /\ verified' = [verified EXCEPT ![r] = TRUE]
  /\ UNCHANGED <<sysTime, approved, effectiveStates, distributions>>

\* 2. Explicit human approval (knowledge_events: approval_granted)
GrantApproval(r) ==
  /\ verified[r]
  /\ ~approved[r]
  /\ approved' = [approved EXCEPT ![r] = TRUE]
  /\ UNCHANGED <<sysTime, verified, effectiveStates, distributions>>

\* 3. Promote revision into knowledge_effective_states (atomic bitemporal close + insert)
PromoteRevision(r, vStart) ==
  /\ sysTime < MaxSysTime
  /\ verified[r]
  /\ approved[r]
  /\ ~HasOpenLifecycle(r, {"promoted"})
  /\ LET nextT == sysTime + 1
         toClose == {s \in effectiveStates :
                       s.sEnd = InfSys /\ Overlaps(s.vStart, s.vEnd, vStart, InfValid)}
         closed  == {[s EXCEPT !.sEnd = nextT] : s \in toClose}
         newProj == [rev |-> r, vStart |-> vStart, vEnd |-> InfValid,
                     sStart |-> nextT, sEnd |-> InfSys, lifecycle |-> "promoted"]
     IN /\ effectiveStates' = (effectiveStates \ toClose) \cup closed \cup {newProj}
        /\ sysTime' = nextT
        /\ UNCHANGED <<verified, approved, distributions>>

\* 4. Distribute a currently promoted revision to a harness (artifact_distributions)
DistributeRevision(r, h) ==
  /\ HasOpenLifecycle(r, {"promoted"})
  /\ distributions[<<r, h>>] \in {"none", "stale", "revoked"}
  /\ distributions' = [distributions EXCEPT ![<<r, h>>] = "active"]
  /\ UNCHANGED <<sysTime, verified, approved, effectiveStates>>

\* 5. Challenge or deprecate a revision; in the SAME transaction, mark active distributions stale
ChallengeOrDeprecate(r, newState) ==
  /\ newState \in {"challenged", "deprecated"}
  /\ sysTime < MaxSysTime
  /\ HasOpenLifecycle(r, {"promoted"})
  /\ LET nextT == sysTime + 1
         toClose == {s \in effectiveStates : s.rev = r /\ s.sEnd = InfSys}
         closed  == {[s EXCEPT !.sEnd = nextT] : s \in toClose}
         newProjs == {[rev |-> s.rev, vStart |-> s.vStart, vEnd |-> s.vEnd,
                       sStart |-> nextT, sEnd |-> InfSys, lifecycle |-> newState] : s \in toClose}
     IN /\ effectiveStates' = (effectiveStates \ toClose) \cup closed \cup newProjs
        /\ sysTime' = nextT
        /\ distributions' = [p \in Revisions \X Harnesses |->
             IF p[1] = r /\ distributions[p] = "active"
             THEN "stale"
             ELSE distributions[p]]
        /\ UNCHANGED <<verified, approved>>

\* 6. Revoke a stale distribution after harness cleanup
RevokeDistribution(r, h) ==
  /\ distributions[<<r, h>>] = "stale"
  /\ distributions' = [distributions EXCEPT ![<<r, h>>] = "revoked"]
  /\ UNCHANGED <<sysTime, verified, approved, effectiveStates>>

Next ==
  \/ \E r \in Revisions : VerifyRevision(r)
  \/ \E r \in Revisions : GrantApproval(r)
  \/ \E r \in Revisions, vt \in ValidTimes : PromoteRevision(r, vt)
  \/ \E r \in Revisions, h \in Harnesses : DistributeRevision(r, h)
  \/ \E r \in Revisions, st \in {"challenged", "deprecated"} : ChallengeOrDeprecate(r, st)
  \/ \E r \in Revisions, h \in Harnesses : RevokeDistribution(r, h)

Spec == Init /\ [][Next]_vars

\* ---- Invariants ----

\* Invariant 1: Bitemporal uniqueness (PostgreSQL GiST exclusion constraint)
BitemporalUniqueness ==
  \A vt \in ValidTimes, st \in 1..MaxSysTime :
    Cardinality({s \in effectiveStates :
      s.vStart <= vt /\ vt < s.vEnd /\ s.sStart <= st /\ st < s.sEnd}) <= 1

\* Invariant 2: No promotion without independent verification and explicit approval
NoUnapprovedPromotion ==
  \A s \in effectiveStates :
    s.lifecycle = "promoted" => (verified[s.rev] /\ approved[s.rev])

\* Invariant 3: Closed-loop distribution invalidation
\* No harness may retain an active distribution for a revision whose current open state is challenged/deprecated
NoActiveDistributionForInvalidatedRevision ==
  \A r \in Revisions, h \in Harnesses :
    HasOpenLifecycle(r, {"challenged", "deprecated"}) => (distributions[<<r, h>>] # "active")

====
