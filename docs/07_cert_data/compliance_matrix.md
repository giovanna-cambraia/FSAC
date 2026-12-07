# FSAC: Compliance Matrix (draft, by requirement area)

| Item | Value |
| :--- | :--- |
| File | `docs/07_cert_data/compliance_matrix.md` |
| Revision | 1 (draft) |
| Built from | `trace_check.py` area table (commit `4e2a17b` plus documents, 182 IDs seen, 173 defined, 0 errors), the `HLR_*.md` files, `requirements_index.md` section 4, the run record of `PSecAC.md` section 6.1 |
| Objectives | **Not filled.** The owner has no copy of the DO-178C or DO-326A objective lists yet. The two objective columns are empty on purpose. |
| Status | **A map from requirement areas to evidence, with the limits written by hand. Not a compliance claim.** No objective is shown as met. |

## 1. Rules

1. The evidence column uses only link-file claims and recorded runs. A header citation is not evidence (index, X-6).
2. The "tested" column of the checker overstates coverage, because a header that cites a range counts every ID in it. Only link lines count here.
3. The limits column is written by hand and is never shortened to fit.
4. Every statement was derived from the code (HLR files, section 1). A proof or test therefore does not check that the statement is the right requirement.
5. Labels are those of `PSecAC.md` 5.2: proved, tested, reviewed, assumed, written.

## 2. Software requirements and the evidence behind them

| Area | IDs | Statements | Evidence on record | Limits (hand-written) | DO-178C objective | DO-326A objective |
| :--- | :-: | :--- | :--- | :--- | :-: | :-: |
| CTL (control laws) | 34 | `HLR_CTL.md` rev 3 | GNATprove 218 checks, all proved (15 proof links). `test_core` 127/0. Integration campaign IT-02, IT-04 in `test_signal_mgmt` 201/0 | 0012 is a placeholder (no loader). 0020 to 0022 are test-only: the contracts do not pin the law (note 3). No test reaches the integrator limit or negative saturation (F-6). No reference model. Gains are placeholders. Bodies not read | | |
| HSI (sensor driver, C) | 13 | `HLR_HSI.md` rev 2 | `test_sensor_ingest` 154/0, `test_bridge` 39/0 (end to end for 0009 and 0013). **No proof** (C code) | 0011 (single copy of the mailbox) has no test and no recorded inspection. 0001 and 0003 not compared with the Ada side or `Mul_Q` (F-HSI-3, F-HSI-7). The driver accepts 9.2 rad/s and the bridge stops it (F-HSI-1). No MISRA tool, no sanitizer | | |
| MOD (mode logic) | 16 | `HLR_MOD.md` rev 1 | `fsac-modes` inside the 218 proved checks: postconditions of `Update` (D1 to D4), `Reset`, `Scaled_Params`, plus a predicate check at the return. `test_signal_mgmt` 201/0 (MD-01 to MD-12, IT) | `Demand` and `Profile_Of` have no contract (F-MOD-1). All limits and scales are placeholders. A persistently unusable sensor may never be latched Failed (F-MOD-2, a question). `Mode_State` is a public record (F-MOD-3). LRU and actuator inputs are only tested with constants | | |
| SIG (signal management) | 48 | `HLR_SIG.md` rev 5 | 31 proof links, 48 areas with test links. `test_signal_mgmt` 201/0 | Open findings F-SIG-14 (reference never expires at `Max_Age` 24) and F-SIG-16 (no contract says when `Aided` must be true). States per statement: see the file | | |
| NUM (fixed point) | 15 written (0007 to 0009 free) | `HLR_NUM.md` rev 2 | 10 proof links. `test_core` 127/0 | `To_Rate_Error` has no test (F-NUM-3). States: see the file | | |
| BRG (Ada/C bridge) | 6 | `HLR_BRG.md` rev 1 | 3 proof links. `test_bridge` 39/0 | Row 4 over row 5 of `Classify` untested (F-BRG-1). States: see the file | | |
| SYS, SUB, TIM, SAF | 4 + 8 + 3 + 1 | `HLR_SYS.md` rev 1 | `HLR-SYS-0002` and `0003`: compile-time pragmas, the unit built (`analysis` links). `fsac_core.gpr` applies `fsac.adc` to the core build, which ran clean in debug and release | `SYS-TIM-0002` and `0003` are placeholders: no schedule, WCET analysis or timing measurement exists. `HLR-SUB-0008` is a placeholder (no target last-chance handler). The jitter pragma allows 50 us against a 25 us requirement (F-SYS-3). The restrictions do not apply to the test programs. 24 frames equals 120 ms (F-SYS-1) | | |

## 3. Security requirements (`SECR`)

State and evidence are those of `requirements_index.md`, section 4. All security tests run against fakes.

| Group | IDs | Evidence on record | Limits (hand-written) | DO-326A objective |
| :--- | :-: | :--- | :--- | :-: |
| BOOT | 0001 to 0008 | `test_secure_boot` 846/0, 100 percent line, branch and call coverage | **Fake verifier.** Crypto library and Root of Trust are assumed. "Ground only" is the caller's statement. 0007 "no partial start" belongs to a hypervisor that is not built. No sanitizer run | |
| ARC | 0001, 0002 | Gateway half of 0002: `test_gw_1553` group G-06 | 0001 needs a memory-map review that cannot start (no map). 0002 needs the integration test with the mode logic | |
| GW | 0001, 0002 | `test_gw_1553` 4822/0, coverage 100 percent of 141 lines, 112 branches, 19 calls | 0002 needs a memory-sanitizer run (not done). The message set is a placeholder. 0003 to 0007 are proposals, not adopted | |
| TARA, PLAN | 0001 to 0005, PLAN 0001 to 0005 | Inspection by the author only | PLAN-0003 not met in general. PLAN-0004: one key pattern, tree and history, empty. Weak evidence | |
| MNT, DBG, LOG | one each | None | Placeholders: P7, P8 and the hardware review do not exist | |

## 4. What this matrix does not show

1. Any objective being met. The objective columns are empty.
2. Independence. No reviewer other than the author exists.
3. Structural coverage for the Ada core. Only `fsac_secure_boot.c` and `fsac_gw_1553.c` have `gcov` numbers.
4. MISRA tool results, sanitizer results, WCET, timing, closed-loop stability, hardware.
5. The correctness of the placeholder values.

## 5. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First draft by area, objectives left empty. |