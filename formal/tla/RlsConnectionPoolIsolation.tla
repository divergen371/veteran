---- MODULE RlsConnectionPoolIsolation ----
EXTENDS FiniteSets

\* Pooled DB connections serving requests from two projects (projA, projB)
Projects == {"projA", "projB"}
Conns == {"c1", "c2"}

VARIABLES
  connSetting,  \* [Conns -> Projects \cup {"unset"}]: current_setting('app.current_project_id')
  inTx,         \* [Conns -> BOOLEAN]: whether connection is inside a transaction
  activeCaller, \* [Conns -> Projects \cup {"none"}]: caller currently holding the connection
  leaked        \* BOOLEAN: TRUE if a caller ever reads another project's project_only row

vars == <<connSetting, inTx, activeCaller, leaked>>

Init ==
  /\ connSetting = [c \in Conns |-> "unset"]
  /\ inTx = [c \in Conns |-> FALSE]
  /\ activeCaller = [c \in Conns |-> "none"]
  /\ leaked = FALSE

\* Caller acquires an idle connection and starts a transaction with SET LOCAL (is_local = true)
BeginWithSetLocal(c, p) ==
  /\ ~inTx[c]
  /\ activeCaller[c] = "none"
  /\ inTx' = [inTx EXCEPT ![c] = TRUE]
  /\ activeCaller' = [activeCaller EXCEPT ![c] = p]
  /\ connSetting' = [connSetting EXCEPT ![c] = p]
  /\ UNCHANGED leaked

\* Caller acquires an idle connection WITHOUT setting app.current_project_id (e.g., forgotten call)
BeginWithoutSetting(c, p) ==
  /\ ~inTx[c]
  /\ activeCaller[c] = "none"
  /\ inTx' = [inTx EXCEPT ![c] = TRUE]
  /\ activeCaller' = [activeCaller EXCEPT ![c] = p]
  /\ UNCHANGED <<connSetting, leaked>>

\* Caller executes SELECT on project_only rows under PostgreSQL RLS
QueryProjectOnly(c) ==
  /\ inTx[c]
  /\ activeCaller[c] \in Projects
  /\ LET caller == activeCaller[c]
         visibleProj == connSetting[c]
     IN leaked' = (leaked \/ (visibleProj \in Projects /\ visibleProj # caller))
  /\ UNCHANGED <<connSetting, inTx, activeCaller>>

\* Transaction ends: SET LOCAL automatically resets connSetting to "unset"
EndTxLocalReset(c) ==
  /\ inTx[c]
  /\ inTx' = [inTx EXCEPT ![c] = FALSE]
  /\ activeCaller' = [activeCaller EXCEPT ![c] = "none"]
  /\ connSetting' = [connSetting EXCEPT ![c] = "unset"]
  /\ UNCHANGED leaked

Next ==
  \/ \E c \in Conns, p \in Projects : BeginWithSetLocal(c, p)
  \/ \E c \in Conns, p \in Projects : BeginWithoutSetting(c, p)
  \/ \E c \in Conns : QueryProjectOnly(c)
  \/ \E c \in Conns : EndTxLocalReset(c)

Spec == Init /\ [][Next]_vars

\* Invariant: Pooled connection reuse never leaks another project's project_only rows
NoCrossProjectLeak == ~leaked

====
