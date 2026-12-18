# FSAC: Compliance Matrix (by requirement area)

| Item | Value |
| :--- | :--- |
| File | `docs/07_cert_data/compliance_matrix.md` |
| Revision | 3 |
| Built from | The `HLR_*.md` files, `requirements_index.md` section 4, the link files, `verification_campaign.md` rev 4 |
| Objectives | **Not filled.** The objective lists (DO-178C, DO-326A) are not used in this version, by the owner's decision. The matrix names no objective, and no objective is shown as met |
| Status | **A map from requirement areas to evidence, with the limits written by hand. Not a compliance claim** |

## 1. Rules

1. The evidence column uses only link-file claims and recorded runs. A header citation is not evidence (index, X-6).
2. The numbers of the trace checker are not copied here. Run `python traceability/trace_check.py` for them.
3. The limits column is written by hand and is never shortened to fit.
4. Every statement was derived from the code (HLR files, section 1). A proof or test does not check that the statement is the right requirement.
5. Labels are those of `PSecAC.md` 5.2: proved, tested, reviewed, assumed, written.

## 2. Software requirements and their evidence

| Area | IDs | Statements | Evidence on record | Limits (hand-written) |
| :--- | :-: | :--- | :--- | :--- |
| CTL, control laws | 34 | `HLR_CTL.md` rev 4 | Proof: `Step`, `Make_Params`, `Rebase`, gain schedule contracts. `test_core` 127/0. Chain: `test_chain` 28/0 | 0012 is a placeholder (no loader). 0020 to 0022 are test-only (the contracts do not pin the law), and 0020 to 0022 are also compared with an independent integer model: 18 000 frames, seed 1, 0 differing under reading B (V-24, V-25). The equality case of the anti-windup test is not covered (F-11). The integrator limit is never reached by a test. Negative saturation is tested only in the chain (CH-04) and by the randomized vectors. The model covers the damper law only, not `Rebase`, `Make_Params` or the gain schedule, and it shares an author with the code |
| HSI, sensor driver (C) | 13 | `HLR_HSI.md` rev 2 | `test_sensor_ingest` 154/0, `test_bridge` 39/0. **No proof** (C code) | 0011 (single copy of the mailbox) has no test and no recorded inspection. No comparison of the C scaling with `Mul_Q` (F-HSI-3). The driver accepts 9.2 rad/s and the bridge stops it (F-HSI-1). No MISRA tool, no sanitizer |
| MOD, mode logic | 16 | `HLR_MOD.md` rev 1 | Proof: `Update` (D1 to D4), `Reset`, `Scaled_Params`. `test_signal_mgmt` 206/0. Integration: `test_chain`, `test_consensus_modes`, `test_full_loop` | `Demand` and `Profile_Of` have no contract (F-MOD-1). Limits and scales are placeholders. A persistently unusable sensor may never be latched Failed (F-MOD-2, a question). `Mode_State` is a public record (F-MOD-3). The floor on `Kq` is never binding in a test (F-MOD-6) |
| SIG, signal management | 48 | `HLR_SIG.md` rev 5 | Proof: `Median3`, `Midpoint`, `Vote`, `Cross_Check`, `Observer.Update`, `Voter.Step`. `test_signal_mgmt` 206/0 | F-SIG-14 is closed (the bound is 23, with a compile-time check, test OB-14). F-SIG-12 and F-SIG-16 are open (no `Predict` postcondition, no clause says when `Aided` must be true) |
| NUM, fixed point | 15 (0007 to 0009 free) | `HLR_NUM.md` rev 2 | Proof: `Fixed_Math` contracts. `test_core` 127/0 | `To_Rate_Error` has no test (F-NUM-3) |
| BRG, Ada/C bridge | 6 | `HLR_BRG.md` rev 1 | Proof: `To_Rate_Reading`, `Classify`. `test_bridge` 39/0 | Row 4 over row 5 of `Classify` is untested (F-BRG-1) |
| CON, LRU consensus | 8 | `HLR_CON.md` rev 1 (ADR-001) | Proof: `Update` (K1 to K4), `Median`, `Reset`. `test_consensus` 46/0, which includes a model of the miscompare rule. Integration: `test_consensus_modes`, `test_full_loop` | **Placeholders.** The miscompare rule has no contract clause. The model has the same author as the code (F-CON-12). A three-way split latches both outer LRUs (F-CON-4). Three silent LRUs reach Fail_Passive in 3 frames after the limit (F-CON-11). No producer of the reports: no CCDL driver, no authentication, no synchronisation (`ICD_ccdl.md`, F-CCDL-1) |
| ACT, actuator side | 8 (+ Reset, no ID) | `HLR_ACT.md` rev 1 (ADR-014) | Proof: `Vote` (A1, A2), `Monitor_Update` (A3, A4). `test_actuator` 59/0, with models of the vote and the monitor. Integration: `test_full_loop` | **Placeholders.** The two-source midpoint can be wrong by half the gap (F-ACT-1). Three LRUs can vote on different inputs (F-ACT-2). The tracking threshold has no plant lag behind it (F-ACT-3). No real actuator, feedback sensor or output-enable register |
| SYS, SUB, TIM, SAF | 4 + 8 + 3 + 1 | `HLR_SYS.md` rev 1 | `HLR-SYS-0002`, `0003` and `SYS-SAF-0001`: compile-time pragmas (`analysis` links). `fsac_core.gpr` applies `fsac.adc` to the core build, which runs clean in both profiles | `SYS-TIM-0002` and `0003` are placeholders: no schedule, WCET analysis or timing measurement. `HLR-SUB-0008` is a placeholder (no target last-chance handler). The jitter pragma allows 50 us against a 25 us requirement (F-SYS-3). 24 frames equals 120 ms (F-SYS-1). The restrictions do not apply to the test programs |

## 3. Integration evidence

| Test | What it shows | What it does not show |
| :--- | :--- | :--- |
| `test_chain` (28) | The parameter chain from gain schedule to damper stays valid at every pressure in every active mode, and no gain or limit grows as the mode worsens | The command steps by 9831 and 6553 at the mode changes, far above the new rate limits (F-INT-1, a design question). The plant does not react |
| `test_gateway_isolation` (33) | In this harness, hostile gateway traffic changes no mode and no control output | Ada and C share no data, so equality is expected by construction. Real isolation needs the memory map |
| `test_consensus_modes` (33) | An LRU fault reaches the mode logic at the frame the ADR predicts | All LRUs share one damper (F-INT-4) |
| `test_full_loop` (59) | Voter, consensus, actuator vote and monitor, mode logic and damper run together. A lost LRU, an outlier, a runaway or a hardware flag leaves the surface command unchanged. A sensor fault plus an actuator fault reaches Degraded_2 | A one-frame lag is not a plant. No summing at the surface. The sensors fail only in one scenario |

## 4. Security requirements (`SECR`)

State and evidence are those of `requirements_index.md`, section 4. All security tests run against fakes.

| Group | IDs | Evidence on record | Limits (hand-written) |
| :--- | :-: | :--- | :--- |
| BOOT | 0001 to 0008 | `test_secure_boot` 846/0, 100 percent line, branch and call coverage | **Fake verifier.** Crypto library and Root of Trust assumed. "Ground only" is the caller's statement. 0007 "no partial start" belongs to a hypervisor that is not built. Sanitizer run: no finding (V-22) |
| ARC | 0001, 0002 | Gateway half of 0002: `test_gw_1553` group G-06 and `test_gateway_isolation` | 0001 needs a memory-map review that cannot start. 0002 is shown for the harness only |
| GW | 0001 to 0007 | `test_gw_1553` 4822/0, coverage 100 percent (141 lines, 112 branches, 19 calls) | 0002: run under a sanitizer with no finding (V-21, one Linux toolchain, tests as written). The message set is a placeholder. 0003 to 0007 are adopted and tested in the same file (4822 checks) |
| TARA, PLAN | 0001 to 0005 each | Inspection by the author only | PLAN-0003 holds through `verification/run_campaign.sh`. PLAN-0004 is one key pattern, tree and history. Weak evidence |
| MNT, DBG, LOG | one each | None | Placeholders: P7, P8 and the hardware review do not exist |

## 5. What this matrix does not show

1. Any objective being met. No objective list is used.
2. Independence. No reviewer other than the author exists.
3. Structural coverage of the Ada core. Only the gateway and boot files have figures.
4. MISRA tool results, sanitizer results for anything on the Ada side, WCET, timing, closed-loop stability, hardware. Sanitizer runs exist only for the gateway, boot and sensor driver (V-21 to V-23).
5. The correctness of the placeholder values. The consensus, actuator and mode limits are placeholders chosen for v1.

## 6. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First draft by area, objectives left empty. |
| 2 | CON and ACT rows added. Integration section added. Checker counts removed. SIG row lists F-SIG-14 and F-SIG-16. Objective columns removed by the owner's decision. |
| 3 | CTL row: reading B of the anti-windup rule locked by V-24 and V-25, HLR_CTL rev 4. SIG row: F-SIG-14 shown as closed. Test counts for `test_signal_mgmt` corrected to 206. Section 5 item 4 reworded: only the Ada side lacks sanitizer runs. |