# FSAC: High-Level Requirements, Control Laws (HLR-CTL)

| Item | Value |
| :--- | :--- |
| File | `docs/03_requirements/HLR_CTL.md` |
| Area | CTL: the control laws of the SPARK core |
| Blocks written | `HLR-CTL-0020 .. 0034`: the pitch-rate damper (`Fsac.Control.Pitch_Rate_Damper`) |
| Blocks not written | `0001 .. 0003` (`fsac-control.ads`), `0004 .. 0012` (`fsac-control-params.ads`), `0013 .. 0019` (`fsac-control-gain_schedule`) |
| Source | `software/core_spark/src/control/fsac-control-pitch_rate_damper.ads`: header, data types and contracts |
| Status | **Derived from the as-built specification, not written before it.** The statements describe what the damper does and what GNATprove proved about it. That is useful, but it is not independent of the code (section 1). |

## 1. How these statements were made

The header of the specification cites `HLR-CTL-0020 .. 0034` as one range ("placeholder IDs"), as do the body and the tests. It does not say which ID is which property. The assignment below was made when this file was written, from the header's description of the law and the eight properties C1 to C8 of its contract. Since every file cites the range as a whole, any assignment is consistent with the code.

Three consequences a reviewer should know:

1. **The statements follow the contracts, so a proof of a contract is not an independent check of the statement.** Proof shows the code keeps its contract. Whether the contract is the right requirement is a review question, and it has not been reviewed.
2. **The body (`.adb`) was not read** for this revision. Nothing here claims what the body does beyond what its specification promises.
3. **Statement numbering is final once saved** (rule I-1 of the requirements index). Changing the meaning of an ID later means withdrawing it and adding a new one.

## 2. Where each property of the header went

| Property in the header | Statement(s) |
| :--- | :--- |
| The control law, in order | 0020 |
| Integral term | 0021 |
| Anti-windup | 0022 |
| C1 position limit | 0023 |
| C2 rate limit | 0024 |
| C3 integrator bound | 0025 |
| C4 invalid input holds everything | 0026 (hold), 0027 (reporting) |
| C5 hold counter | 0028 |
| C6 status truth | 0029 (Saturated), 0030 (Rate_Limited) |
| C7 closed state | 0031 |
| C8 no hidden state | 0032 |
| Parameter construction (`Make_Params`) | 0033 |
| Reconfiguration (`Rebase`) | 0034 |

## 3. Statements

Method vocabulary is that of the requirements index (rule I-4). **verified** means the contract that expresses the statement was proved, and nothing more (note 1). **stated** means the statement exists and its evidence is a test that has not yet been identified by name, or is missing.

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-CTL-0020` | The damper shall evaluate the control law, on every frame with valid input, in this order: rate error, proportional term, integral term, position limit, surface-rate limit. | Test, Review | `test_core.adb` cites this ID, and `test_signal_mgmt.adb` cites it in the integration tests that run the damper; the check labels are not identified yet. **No contract clause states the formula**, so nothing is proved about the form of the law (note 3). | stated |
| `HLR-CTL-0021` | On a frame with valid input, the damper shall add the product of Ki_Dt and the rate error to the integrator. | Test | `test_core.adb`, labels not identified. Not stated by any contract clause (note 3). | stated |
| `HLR-CTL-0022` | The damper shall not update the integrator when the output is saturated and the rate error pushes further into the saturation. | Test, Review | `test_core.adb`, labels not identified. Not stated by any contract clause: C3 bounds the integrator but does not require anti-windup (note 3). | stated |
| `HLR-CTL-0023` | The damper shall limit the magnitude of the command to Out_Limit on every frame. | Proof | `Step` postcondition, clause C1. GNATprove: postcondition proved. | verified (notes 1, 2) |
| `HLR-CTL-0024` | The damper shall limit the change of the command from one frame to the next to Rate_Limit. | Proof | `Step` postcondition, clause C2. | verified (notes 1, 2) |
| `HLR-CTL-0025` | The damper shall keep the magnitude of the integrator within Integrator_Limit after every frame. | Proof | `Step` postcondition, clause C3. | verified (notes 1, 2) |
| `HLR-CTL-0026` | On a frame with invalid input, the damper shall repeat the previous command and leave the integrator unchanged. | Proof | `Step` postcondition, clause C4. | verified (notes 1, 2) |
| `HLR-CTL-0027` | The damper shall report Input_Invalid on every frame with invalid input, and on no frame with valid input. | Proof | `Step` postcondition, clause C4. | verified (notes 1, 2) |
| `HLR-CTL-0028` | The damper shall count consecutive frames with invalid input: zero after a frame with valid input, one more after each frame with invalid input, never above Hold_Count'Last. | Proof | `Step` postcondition, clause C5. See note 5 on Hold_Count'Last. | verified (notes 1, 2) |
| `HLR-CTL-0029` | The damper shall report Saturated only when the magnitude of the command equals Out_Limit. | Proof | `Step` postcondition, clause C6. | verified (notes 1, 2) |
| `HLR-CTL-0030` | The damper shall report Rate_Limited when the surface-rate limiter changed the command. | Test | The header says this is part of C6, but **the postcondition states only the Saturated half** (note 4). Test evidence not identified. | stated |
| `HLR-CTL-0031` | If the damper state is consistent with the parameters before a frame, the damper shall leave it consistent after the frame. | Proof | `Step` postcondition, clause C7. | verified (notes 1, 2) |
| `HLR-CTL-0032` | The damper shall compute its outputs from its arguments only, and shall read and write no package variable. | Proof | `Global => null` and `Depends` on `Step`. GNATprove: data dependencies and flow dependencies proved. | verified (note 1) |
| `HLR-CTL-0033` | The parameter set for a frame shall take Kq as the larger of the scheduled Kq and Min_Proportional_Gain, and every other gain and limit unchanged from the schedule and the limit set. | Proof | `Make_Params` postcondition. GNATprove: postcondition proved. The value of Min_Proportional_Gain (0.10) is a **placeholder** from the header. | verified (note 1) |
| `HLR-CTL-0034` | When the parameter set changes, the damper shall bring the integrator and the previous command inside the new limits, and shall leave the hold counter unchanged. | Proof | `Rebase` postcondition. GNATprove: postcondition proved. | verified (notes 1, 2) |

## 4. Notes

**Note 1: what "verified" means here.** The contract expressing the statement was proved by GNATprove in the run recorded in `PSecAC.md`, section 6.1 (218 checks, all proved). It does not mean the statement is the right requirement for the aircraft, and it does not mean the statement is complete. The proofs rest on the placeholder parameters and on the contracts of `Fixed_Math` and `Control.Params`.

**Note 2: the precondition.** `Step` has the precondition that the state is consistent with the parameters. The proof of every `Step` clause is conditional on it. `Rebase` and `Initial_State` establish it, and a caller that skips them breaks the proof's assumption. The proof of the call sites is not part of this file.

**Note 3: the contract does not pin the law.** Reading the postcondition of `Step`, a controller that repeated its previous command on every frame would satisfy every clause, yet it would not control anything. The clauses bound and shape the behaviour; none says what value the law computes. So statements 0020, 0021 and 0022, which are the ones that make the damper an actual controller, rest on unit tests, not on proof. The header says the proof "implements the law above"; the contracts do not support that wording. Section 6 lists the comment edit that corrects it.

**Note 4: Rate_Limited is not in the contract.** The header lists "Rate_Limited means the rate limiter acted" under C6, but only "Saturated means the command is at the position limit" appears in the postcondition. Statement 0030 is therefore test-only. Adding a postcondition clause would need a new GNATprove run, and it may or may not prove; that is a decision for later.

**Note 5: Hold_Count'Last.** The header says the counter never exceeds Max_Uncorrected_Frames, while the postcondition uses Hold_Count'Last. This file treats them as equal (the project notes say the hold limit is 24 frames). Confirm in `fsac-control.ads`.

## 5. Obligations in the header with no statement yet

These sit outside the range `0020 .. 0034`. Giving them IDs means extending the range in the file headers, so they stay listed here until that is decided.

| Obligation | Where it comes from | Evidence today |
| :--- | :--- | :--- |
| `Initial_State` is consistent with every valid parameter set | Comment on `Consistent` | An argument by reading (all limits are positive); no test or contract known |
| Straight-line code with a constant execution time, within the 0.60 ms window W4 | "Timing shape" in the header | Not measured (`FHA.md`, FHA-OI-4) |
| The damper never guesses a measurement | "Input validity rule" | Follows from 0026 and 0027 |
| One state instance per lane, in the lane's own partition memory | "State and reuse" | A partition and memory-map matter; the memory map does not exist |
| Conversion to the physical surface sign and actuator units is done elsewhere | Header, end of "The control law" | An allocation boundary for the actuator command partition (P4), not built |

## 6. What this document does not cover

1. **Closed-loop stability, gain and phase margins, behaviour at the actuator limits.** The header says these come from plant analysis, which does not exist yet. `FHA.md` records the missing lower gain margin as FC-16 and FHA-OI-1.
2. **Whether the gains and limits are right.** All are placeholders, including Min_Proportional_Gain.
3. **Whether these statements are the right requirements.** They were derived from the code (section 1).
4. **The other CTL blocks (0001 to 0019).**
5. **The body of the damper and its tests.** Neither was read for this revision.
6. **Independent review.** None.

## 7. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version: the pitch-rate damper block, `HLR-CTL-0020 .. 0034`, derived from the specification. |