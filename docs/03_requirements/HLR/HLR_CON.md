# FSAC: High-Level Requirements, LRU Consensus (HLR-CON)

| Item | Value |
| :--- | :--- |
| File | `docs/03_requirements/HLR/HLR_CON.md` |
| Revision | 1 |
| IDs | `HLR-CON-0001 .. HLR-CON-0008` |
| Derived from | `ADR-001-lru-redundancy-and-consensus-v1.md`, `fsac-consensus.ads`, `fsac-consensus.adb`, `test_consensus.adb`, the GNATprove summary of this phase |
| Not read | Any caller of `Update`, `ICD_ccdl.md` (does not exist) |
| Status | **Statements derived from code written in this phase, not independent requirements.** The code, the ADR and the tests have one author, so a pass here does not check that the rule is right. |

## 1. How this file was made

`ADR-001` and `fsac-consensus.ads` cite `HLR-CON-0001 .. 0008` as a range. **The split among properties is my assignment.** The unit was written before these statements, then proved and tested. Each statement has a method, evidence and a state, as in the other HLR files.

## 2. Statements

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-CON-0001` | An LRU shall be Healthy or Failed. Failed shall be latched: it shall not return to Healthy during a flight. | Proof, Test | Clause K1 of the `Update` postcondition. Tests CS-04d, CS-07b | verified (notes 1, 2) |
| `HLR-CON-0002` | An LRU whose report has not been fresh for `Silent_Limit` consecutive frames shall be Failed. | Proof, Test | Clause K4. Tests CS-04a, CS-04b, CS-07d | verified (notes 1, 2) |
| `HLR-CON-0003` | Each silence counter shall count consecutive frames without a fresh report, return to zero on a fresh report, and saturate without wrapping. | Proof, Test | Clause K2, built on `Modes.Next_Run`. Tests CS-04f, CS-04h, CS-07c, CS-07e | verified (notes 1, 2, 5) |
| `HLR-CON-0004` | When all three LRUs are Healthy and report fresh, the median of the three commands shall be the reference. An LRU whose command differs from it by more than `Cmd_Threshold` for `Diverge_Limit` consecutive frames shall be Failed. | Test | CS-02a, CS-02b (threshold edge), CS-05a, CS-05b, CS-05e, CS-05f, CS-05i. **No contract clause states the rule.** The outlier is tested as LRU 1 and LRU 3, never as LRU 2 | partly verified (notes 3, 4) |
| `HLR-CON-0005` | When fewer than three LRUs are both Healthy and fresh, there shall be no reference: no LRU shall be latched by miscompare, and every divergence counter shall be zero. | Test | CS-05g, CS-05h (two healthy LRUs), CS-05k (a silent report restarts the count) | partly verified (note 3) |
| `HLR-CON-0006` | The number of healthy LRUs shall be the number of LRUs not Failed, and shall never increase. | Proof, Test | Function `Healthy_Count` and clause K3. Tests CS-01a to CS-01d, CS-07a | verified (notes 1, 2) |
| `HLR-CON-0007` | The persistence limits shall each be at most `Modes.Lost_Limit`, and the three-LRU assumption shall be checked at build. | Analysis | Two `pragma Compile_Time_Error` in `fsac-consensus.ads`. The unit built, so they did not fire for 4, 8 and 12 | verified (note 6) |
| `HLR-CON-0008` | `Reset` shall return the consensus state to its initial state. | Proof, Test | Postcondition of `Reset`. Test CS-06. "Ground only" is not enforced: no ground/air state exists | partly verified |

## 3. Notes

1. **Proof.** GNATprove (`fsac_core.gpr`, 236 checks, all proved) lists `fsac-consensus`: 7 subprograms, with `Update` 4 checks, `Reset` 1, `Healthy_Count` 3. The summary gives counts, not clause names. The `Update` postcondition (K1 to K4) is proved, because an unproved postcondition would have failed the run.
2. **The proofs rest on placeholders** and on the contract of `Modes.Next_Run`.
3. **The miscompare rule is test-only.** The `Update` postcondition has no clause for the median, the threshold or the persistence. A body that never latched by miscompare would pass the proof. Only CS-05 would catch it (same limit as `Demand`, F-MOD-1).
4. **Positions.** The outlier is LRU 3 (CS-05a, CS-05b) or LRU 1 (CS-05i). LRU 2 as the outlier has no test.
5. **CS-07c is not independent.** It compares the silence counter with `Modes.Next_Run`, which is also what the body uses.
6. **Compile-time rules** show that the present values are consistent, not that they are right.
7. **Producers.** Nothing in the repository produces the reports (`Fresh` and `Cmd`). Every test builds them by hand.

## 4. Findings

| ID | Finding | Action |
| :-: | :--- | :--- |
| F-CON-1 | `ADR-001` was cited by `fsac.ads`, `fsac.adc` and `fsac-types.ads` and did not exist. It was written in this phase | Review the ADR; align its header with the other ADRs |
| F-CON-2 | After one LRU fails, no miscompare latching is possible: two commands cannot say which is wrong. Two LRUs that disagree are both kept (CS-05g) | Accepted for v1 (ADR-001, D4). Revisit with output voting |
| F-CON-3 | The report content (a freshness flag and one command) is an assumption. `ICD_ccdl.md` does not exist | Write the ICD, then revisit D2 |
| F-CON-4 | A three-way split latches both outer LRUs and keeps the median one. `Healthy_Count` falls from 3 to 1, so `Modes` goes to Direct. Observed by CS-05j, which is a test of ADR-001 as written | Decide whether v1 accepts it |
| F-CON-6 | Persistence counts only frames with a reference. A frame where one LRU is silent restarts every divergence count (CS-05k) | Decide whether that is wanted |
| F-CON-7 | The randomized test CS-07 checks K1 to K4 only. It never checks the miscompare rule. The commands are only two values | Add a reference model of the miscompare rule |
| F-CON-8 | `Median` and `Next_Health` are body functions with no contract. The proof does not say `Median` is the middle value | Add a contract, or a test of every ordering of three values |
| F-CON-9 | `Healthy_Count` is not yet connected to `Modes.Update`. The IT campaigns still pass a constant 3 | Write the integration test |
| F-CON-10 | There is no row for `CON` in `requirements_index.md` | Add it (text below) |

F-CON-5 was withdrawn as a duplicate of F-CON-2.

## 5. Obligations without a statement

| Obligation | Where it appears | Why there is no ID |
| :--- | :--- | :--- |
| The reports come over an authenticated CCDL link | ADR-001, section 4 | No ICD |
| A Failed LRU shall go fail-silent | `fsac.adc`, ADR-001 | The actuator side and the last-chance handler are not built |
| Output voting among the three LRUs | ADR-001, section 4 | Not designed |
| A common-mode fault in all three LRUs | ADR-001, section 3 | Cannot be detected by this design |

## 6. What this document does not cover

1. The CCDL link, its timing and authentication.
2. The producers of the reports, and the consumer `Modes.Update`.
3. Whether the limits and the threshold are right. All are placeholders.
4. Independent review.

## 7. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version: 8 statements, 9 findings, 4 unassigned obligations. |