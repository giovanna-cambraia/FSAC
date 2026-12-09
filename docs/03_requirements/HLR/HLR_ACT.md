# FSAC: High-Level Requirements, Actuator Side (HLR-ACT)

| Item | Value |
| :--- | :--- |
| File | `docs/03_requirements/HLR/HLR_ACT.md` |
| Revision | 1 |
| IDs | `HLR-ACT-0001 .. HLR-ACT-0008` |
| Derived from | `ADR-014-actuator-output-voting-v1.md`, `fsac-actuator.ads`, `fsac-actuator.adb`, `test_actuator.adb`, the GNATprove summary of this phase |
| Not read | Any caller of `Vote` or `Monitor_Update` (none exists), `ICD_ccdl.md` for the real frame |
| Status | **Statements derived from code written in this phase, not independent requirements.** Code, ADR and tests have one author, so a pass does not check that the rule is right. |

## 1. How this file was made

`ADR-014` and `fsac-actuator.ads` cite `HLR-ACT-0001 .. 0008` as a range. **The split among properties is my assignment.** The unit was written before these statements, then proved and tested. Reset of the monitor has no ID left (section 5).

## 2. Statements

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-ACT-0001` | A command shall be usable only when its LRU is Healthy and its report is Fresh. | Inspection, Test | Function `Usable`, `Usable_Count`. Tests AC-01a to AC-01h | verified (note 1) |
| `HLR-ACT-0002` | The vote shall count its sources exactly, shall be valid exactly when at least one source exists, and shall be command 0 when there is none. | Proof, Test | Clause A1 of the `Vote` postcondition. Tests AC-02k, AC-02l, AC-10a | verified (notes 1, 2) |
| `HLR-ACT-0003` | With three usable commands the vote shall be their median. | Proof, Test | Clause A2, built on `Consensus.Median` (itself proved). Tests AC-02a, AC-02b | verified (notes 1, 2) |
| `HLR-ACT-0004` | With two usable commands the vote shall be their midpoint, truncated toward zero. With one it shall be that command. | Test | AC-02c to AC-02j, AC-07d, AC-08a, AC-10b (against a model). **No contract clause states these values** | partly verified (notes 3, 4) |
| `HLR-ACT-0005` | Only a Healthy LRU shall drive. A Failed LRU shall be fail-silent. | Inspection, Test | Function `Drives`. Tests AC-03a to AC-03c, AC-07c, AC-08c. The output-enable register behind it does not exist | partly verified (note 5) |
| `HLR-ACT-0006` | A frame shall count as bad tracking when the feedback is invalid or the commanded and fed-back positions differ by more than `Track_Threshold`. The count of consecutive bad frames shall reset on a good frame and saturate without wrapping. | Proof, Test | Clause A3 and `Tracking_Bad`. Tests AC-04a to AC-04g, AC-05h, AC-11b | verified (notes 1, 2, 6) |
| `HLR-ACT-0007` | Degraded shall latch at once on a hardware fault flag and after `Track_Limit` consecutive bad frames. Once latched it shall not clear during a flight. | Proof, Test | Clause A4. Tests AC-05b, AC-05c, AC-05f, AC-06a, AC-09a, AC-11a | verified (notes 1, 2, 7) |
| `HLR-ACT-0008` | `Track_Limit` shall be at most `Modes.Lost_Limit`, checked at build. | Analysis | `pragma Compile_Time_Error` in `fsac-actuator.ads`. The unit built, so it did not fire for 10 and 12 | verified (note 8) |

## 3. Notes

1. **Test evidence.** `test_actuator` passed 59 checks, 0 failed (gcc 16.1.0 toolchain, `gnatmake`). Check names come from the file I wrote.
2. **Proof.** GNATprove (`fsac_core.gpr`, 265 checks, all proved) lists `fsac-actuator`: 9 subprograms. `Vote` 1 check, `Monitor_Update` 1, `Usable_Count` 3, `Mid` 1, `Monitor_Reset` 1. The summary gives counts, not clause names. An unproved postcondition would have failed the run.
3. **Two and one source are test-only.** A body that returned the first command whenever one source exists would pass the proof. AC-02, AC-07 and the model AC-10 catch it. The model has the same author as the body.
4. **Range.** The vote is checked over the full Surface_Cmd range in AC-10 (20 000 random draws), and the midpoint cannot overflow (proved).
5. **Drives is an inspection.** The test checks the function, not any hardware. The BSP does not exist.
6. **The threshold is a placeholder** with no actuator lag behind it (F-ACT-3).
7. **No producer.** Nothing in the repository sets `Hw_Fault` or `Feedback`. Every test builds them by hand.
8. **Compile-time rules** show that the values are consistent, not that they are right.

## 4. Findings

| ID | Finding | Action |
| :-: | :--- | :--- |
| F-ACT-1 | With two usable LRUs the vote is the midpoint and can be wrong by half their gap. Nothing latches a miscompare below three LRUs (F-CON-2) | The one place a real two-source policy replaces |
| F-ACT-2 | Three LRUs can vote on different inputs if a CCDL frame is lost on one link only. This design does not fix that. Real systems sum or vote at the actuator | Needs the real actuator interface |
| F-ACT-3 | `Track_Threshold` (0.20) has no plant lag behind it. A real actuator lags the command | Needs a plant model |
| F-ACT-4 | A failed feedback sensor degrades the mode after 10 frames (AC-05g) | Conservative, accepted for v1 |
| F-ACT-5 | The vote and the monitor are not connected to `Modes.Update` or the damper. Every campaign still passes `Actuator_Degraded => False` | The integration test is next |
| F-ACT-6 | The monitor takes `Commanded` and `Feedback` from the caller. Nothing says `Commanded` is the voted value | Fix when the integration is written |
| F-ACT-7 | `Source_Dirs` of `fsac_core.gpr` listed `src/actuator` twice. It builds, and it is a duplicate | Remove one (told above) |

## 5. Obligations without a statement

| Obligation | Where it appears | Why there is no ID |
| :--- | :--- | :--- |
| `Monitor_Reset` returns the monitor to its initial state | Postcondition and AC-05i | The block `0001 .. 0008` is full. Proposal: `HLR-ACT-0009`, which needs an index update. "Ground only" is not enforced |
| The Failed LRU's output enable is off | `fsac.adc`, ADR-014 D4 | BSP not built |
| The LRUs agree on Degraded | ADR-014, section 4 | Not designed |
| Summing or voting at the surface | ADR-014, section 4 | Needs the real interface |

## 6. What this document does not cover

1. The actuator, its feedback sensor and its dynamics.
2. The producers of `Feedback` and `Hw_Fault`, and every consumer of `Vote`.
3. Whether the placeholder values are right.
4. Independent review.

## 7. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version: 8 statements, 7 findings, 4 unassigned obligations. |