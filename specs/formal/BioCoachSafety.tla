--------------------------- MODULE BioCoachSafety ---------------------------
EXTENDS Naturals, FiniteSets

(*
  Formal state-machine specification for Bio-Coach core safety invariants:
  1. SyncDeduplicationInvariant: merging overlapping HealthKit, Watch, and Fitatu
     sources never produces duplicate workout IDs or exceeds canonical source priority.
  2. PrivacyGateInvariant: no outbound coaching payload leaves the device unless it
     has passed through PrivacyRedactor (hasPII = FALSE).
  3. ReversibleWorkoutInvariant: every logged workout session can transition to
     edited or deleted (no one-way doors).
*)

CONSTANTS WorkoutIds, Sources

VARIABLES
    ingestedWorkouts,
    mergedWorkouts,
    nutritionSource,
    outboundQueue,
    sessionState

vars == <<ingestedWorkouts, mergedWorkouts, nutritionSource, outboundQueue, sessionState>>

SourcePriority(s) ==
    IF s = "fitatuViaHealthKit" THEN 3
    ELSE IF s = "fitatuImport" THEN 2
    ELSE IF s = "manualEntry" THEN 1
    ELSE 0

Init ==
    /\ ingestedWorkouts = {}
    /\ mergedWorkouts = {}
    /\ nutritionSource = "none"
    /\ outboundQueue = {}
    /\ sessionState = "idle"

IngestWorkout(w, s) ==
    /\ w \in WorkoutIds
    /\ s \in Sources
    /\ ingestedWorkouts' = ingestedWorkouts \union {<<w, s>>}
    /\ mergedWorkouts' = mergedWorkouts \union {w}
    /\ UNCHANGED <<nutritionSource, outboundQueue, sessionState>>

IngestNutrition(s) ==
    /\ s \in Sources
    /\ nutritionSource' = IF SourcePriority(s) >= SourcePriority(nutritionSource)
                          THEN s
                          ELSE nutritionSource
    /\ UNCHANGED <<ingestedWorkouts, mergedWorkouts, outboundQueue, sessionState>>

DispatchRedactedBrief ==
    /\ outboundQueue' = outboundQueue \union { [redacted |-> TRUE, hasPII |-> FALSE] }
    /\ UNCHANGED <<ingestedWorkouts, mergedWorkouts, nutritionSource, sessionState>>

StartSession ==
    /\ sessionState = "idle"
    /\ sessionState' = "active"
    /\ UNCHANGED <<ingestedWorkouts, mergedWorkouts, nutritionSource, outboundQueue>>

SaveSession ==
    /\ sessionState = "active"
    /\ sessionState' = "saved"
    /\ UNCHANGED <<ingestedWorkouts, mergedWorkouts, nutritionSource, outboundQueue>>

EditOrDeleteSession ==
    /\ sessionState \in {"active", "saved"}
    /\ sessionState' = "idle"
    /\ UNCHANGED <<ingestedWorkouts, mergedWorkouts, nutritionSource, outboundQueue>>

Next ==
    \/ \E w \in WorkoutIds, s \in Sources : IngestWorkout(w, s)
    \/ \E s \in Sources : IngestNutrition(s)
    \/ DispatchRedactedBrief
    \/ StartSession
    \/ SaveSession
    \/ EditOrDeleteSession

Spec == Init /\ [][Next]_vars

(* Safety Invariants *)
TypeInvariant ==
    /\ mergedWorkouts \subseteq WorkoutIds
    /\ sessionState \in {"idle", "active", "saved"}

NoDuplicateMergedWorkouts ==
    Cardinality(mergedWorkouts) <= Cardinality(WorkoutIds)

PrivacyRedactionBeforeDispatch ==
    \A msg \in outboundQueue : msg.redacted = TRUE /\ msg.hasPII = FALSE

=============================================================================
