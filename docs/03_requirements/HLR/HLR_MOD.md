# FSAC: High-Level Requirements, Mode Logic (HLR-MOD)

| Item | Value |
| :--- | :--- |
| File | `docs/03_requirements/HLR/HLR_MOD.md` |
| Revision | 2 (rev 2 incorporates findings from reading the test bodies) |
| IDs | `HLR-MOD-0001 .. HLR-MOD-0016` |
| Derived from | `fsac-modes.ads`, `fsac-modes.adb`, `fsac-control-params.ads`, `fsac-types.ads`, the MD and IT check lines and bodies of `test_signal_mgmt.adb`, `requirements_index.md` |
| Not read | `fsac-fixed_math` (`Mul_Q`), `fsac-control.ads` (`Loop_Status`), `fsac.ads` (`Num_Lrus`, `Max_Uncorrected_Frames`), ADR-012, any caller of `Update` |
| Status | **Statements derived from as-built code. Not independent requirements.** Proving or testing a statement here does not check that the statement is right (HANDOFF caveat 3). |

## 1. How this file was made

The statements come from the specification and the body of `Fsac.Modes`, not from a requirements source. `requirements_index.md` defines no `HLR-MOD` block; it only says the range `0001 .. 0016` is cited. **The split of the 16 IDs among properties is my assignment**, and nothing outside this file confirms it. The test file header cites the range as a whole, and group IT cites `HLR-MOD-0001`; under this assignment `0001` is the mode ordering, so that citation does not match (finding F-MOD-4).

Each statement has a method (Proof, Test, Inspection, Analysis), evidence, and a state (`verified`, `partly verified`, `stated`, `placeholder`) as in `requirements_index.md`, rule I-5.

**Rev 2 change:** the bodies of the MD and IT checks were read. The statements and findings below reflect what the bodies actually do, not what their names suggest. Changes are marked **[rev 2]**.

## 2. Statements

### 2.1 The modes and the demand table

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-MOD-0001` | The mode shall take one of five values, ordered from least to most severe: Normal, Degraded_1, Degraded_2, Direct, Fail_Passive. | Inspection | `type Mode` and the comment "Ordered from best to worst" in `fsac-modes.ads`. Every ordering property below depends on this declaration order. | stated |
| `HLR-MOD-0002` | `Demand` shall depend only on the three persistence counters and the inputs of the current frame, and on no stored state. | Inspection | `function Demand`: an expression function with `Global => null`. | stated |
| `HLR-MOD-0003` | `Demand` shall return Fail_Passive when the Lost counter has reached `Lost_Limit` or when no LRU is healthy. | Test | MD-01h (no LRU), MD-02e (lost 11: Normal), MD-02f (lost 12: Fail_Passive). Each disjunct is tested alone. Also proof: clause M1 of the `Demand` postcondition (after v1.5, proved, 266 checks). | verified (note 1) |
| `HLR-MOD-0004` | `Demand` shall return Direct, when row 0003 does not apply, if two or more sensors are Failed or only one LRU is healthy. | Test | MD-01f (two failed), MD-01g (one LRU), MD-01i (three failed: Direct). Also proof: clause M2 of the `Demand` postcondition, stated as "at least Direct", so it does not pin the exact row. | verified (note 1) |
| `HLR-MOD-0005` | `Demand` shall return Degraded_2, when rows 0003 and 0004 do not apply, if disagreement has stayed Unresolved for `Unresolved_Limit` frames, or the surface has stayed saturated for `Saturation_Limit` frames, or one sensor is Failed and an actuator path is degraded. | Test | MD-01e (sensor and actuator), MD-02a/b (unresolved 3 and 4), MD-02c/d (saturated 9 and 10). The limits are tested at the boundary. | verified (notes 1, 4) |
| `HLR-MOD-0006` | `Demand` shall return Degraded_1, when rows 0003 to 0005 do not apply, if one sensor is Failed, or two LRUs are healthy, or an actuator path is degraded. | Test | MD-01b, MD-01c, MD-01d. | verified (note 1) |
| `HLR-MOD-0007` | `Demand` shall evaluate the rows from the most severe to the least severe, the first matching row shall win, and Normal shall be returned when no row matches. | Test | MD-01a (healthy: Normal), MD-01i, MD-02g. **[rev 2]** MD-02g is `Demand (4, 10, 12, Healthy_Inputs)`: it puts all three persistence counters at their limits together, so it tests the counters at their limits, not the table rows combined. Its name ("the worst row wins") is misleading. No test combines two non-counter table rows. | partly verified (F-MOD-1) |

### 2.2 The latch and the counters

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-MOD-0008` | `Update` shall never produce a mode less severe than the mode it received (D1). | Proof, Test | Postcondition clause D1 of `Update`. Tests MD-03a to MD-03d, MD-12a (randomized, fixed seed). | verified (notes 1, 2) |
| `HLR-MOD-0009` | `Update` shall set the mode to the more severe of the old mode and the demand computed from the updated counters and the current inputs (D2). | Proof, Test | Postcondition clause D2. Tests MD-03d, MD-12c. | verified (notes 1, 2) |
| `HLR-MOD-0010` | Each persistence counter shall count consecutive frames in which its condition holds, return to zero when the condition ends, and saturate without wrapping (D3). The conditions are: check result Unresolved, loop status Saturated, redundancy level Lost. | Proof, Test | Postcondition clause D3 with `Next_Run`. Tests MD-04a to MD-04e, MD-05a, MD-05d (saturates at 24), MD-12b. **[rev 2]** MD-12b's generator draws `Level` only from Lost or Triplex; Simplex and Duplex are never fed to the counter (F-MOD-10). | verified (notes 1, 2) |
| `HLR-MOD-0011` | After `Lost_Limit` consecutive frames without a usable sensor, the mode shall be Fail_Passive (D4). | Proof, Test | Postcondition clause D4. Tests MD-05a (eleven: not yet), MD-05b (twelfth: Fail_Passive), MD-05c (not undone), IT-04a (frame 21), IT-04b. | verified (notes 1, 2) |
| `HLR-MOD-0012` | `Reset` shall return the state to `Initial_State`. | Proof, Test | Postcondition of `Reset`. Test MD-06. "Ground only" is not enforced (note 5). | partly verified |
| `HLR-MOD-0013` | The persistence limits shall satisfy two compile-time rules: `Lost_Limit` is at most half of `Max_Uncorrected_Frames`, and neither soft limit exceeds `Lost_Limit`. | Analysis | Two `pragma Compile_Time_Error` in `fsac-modes.ads`. The unit has been built (`fsac-modes.o` is in the tests folder), so the pragmas did not fire for 4, 10 and 12. | verified (note 3) |

### 2.3 What each mode means for the control law

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-MOD-0014` | As the mode becomes more severe, `Profile_Of` shall never give a larger gain scale or a larger limit scale. | Test | MD-08 ("profiles never increase authority as the mode worsens"). The body was not seen. The scale values are placeholders. | partly verified (note 6) |
| `HLR-MOD-0015` | `Scaled_Params` shall return a valid parameter set in which no gain and no limit is larger than in the base set. | Proof, Test | Upper-bound clauses in the postcondition. Validity is the predicate of the result type (finding F-MOD-5). Tests MD-09a to MD-09e. **[rev 2]** MD-09a covers the identity case (scale 1.0 returns the base). No test exercises the floor as the binding limit (F-MOD-6). | partly verified (notes 2, 7) |
| `HLR-MOD-0016` | `Scaled_Params` shall be applied only to an Active profile. | Proof, Test | `Pre => P.Active`. Test MD-10. **[rev 2]** MD-10 catches `Assertion_Error`. If assertions were off, `Scaled_Params` would return `Kq = 6554`, `Rejected` would stay `False`, and the check would fail. The file passed, so assertions were on (`-gnata` in force for this run). | partly verified (notes 2, 8) |

## 3. Notes

1. **Test evidence.** The MD and IT checks are inside `test_signal_mgmt.adb`, which passed 201 checks, 0 failed, on the owner's machine (HANDOFF section 4). **[rev 2]** The bodies of the MD and IT checks were read for rev 2; the statements above reflect what they do, not only their names.
2. **Proof scope.** The handoff records 218 checks, all proved, for `fsac_core.gpr`. It does not say whether `fsac-modes` is inside that count. Until the GNATprove summary shows the `fsac-modes` lines, no statement here carries the label *proved*. The end-of-part battery adds that check.
3. **Compile-time rules.** Passing the build shows the pragmas did not fire. It does not show that 12, 10 and 4 are right: they are placeholders (header of `fsac-modes.ads`).
4. **0005 mixes three triggers** in one row. They are one obligation, one row of the table, so they stay in one ID (rule I-3 is read as one "shall" per row).
5. **Reset.** The header says "ground maintenance action only". No ground or air state exists in this package, so nothing can enforce it. The same limit appears for the signal-management reset (`HLR-SIG-0002`).
6. **Profile values.** The scale factors (0.70 and 0.50 here), the floor and the limits 4, 10 and 12 are placeholders. No statement here fixes them. MD-09b and MD-09d check only that the arithmetic matches the table.
7. **Floor.** **[rev 2]** `Gain_Floor` (6554, = 0.10) is typed `Surface_Limit` (a surface fraction) but applied to `Kq` (a `Gain`). The application is `Min (Base.Kq, Max (50, 6554))` (50 is the lower clamp, 6554 the floor). The floor changes a result only when the base `Kq` lies between 6554 and about 9362 in Degraded_2, or between 6554 and about 13108 in Direct; below 6554 the `Min` with the base wins, so the floor never raises a result. No test uses a base in those windows: the bases are 131072 and 100, so the floor is never the binding limit in any test (F-MOD-6).
8. **Pre and `-gnata`.** **[rev 2]** Settled. MD-10 catches `Assertion_Error`. If assertions were off, `Scaled_Params` would return `Kq = 6554`, `Rejected` would stay `False`, and the check would fail. The file passed, so assertions were on for this run.

## 4. Findings

The numbers are new. The F-MOD numbers of the earlier, unsaved draft are not carried over.

| ID | Finding | Action |
| :-: | :--- | :--- |
| F-MOD-1 | **[rev 2]** `Demand` has no postcondition. D1 to D4 are properties of `Update` given `Demand`, so the table itself rests on tests MD-01 and MD-02 only. Whether `Demand` is monotone in its inputs is neither stated nor tested; single boundaries are tested. MD-02g is `Demand (4, 10, 12, Healthy_Inputs)`: it puts all three counters at their limits together, so it does not combine table rows, and the name "the worst row wins" is misleading. No test combines two non-counter table rows. The finding stands. | **Partly closed after v1.5:** the `Demand` postcondition has clauses M1 (no healthy LRU or long loss is Fail_Passive), M2 (two failed sensors or one LRU is at least Direct) and M3 (Normal exactly when nothing is degraded), proved, 266 checks. Clauses M4 and M5 (the Degraded_2 and Degraded_1 triggers demand at least that mode) and M6 (Direct or worse only when a Direct or Fail_Passive trigger holds) were added after v1.6. Still unpinned: a body that returned Degraded_1 or Degraded_2 with no trigger (M4 and M5 are lower bounds only). The clauses share an author with the body and restate part of the table. Consider renaming MD-02g. |
| F-MOD-2 | `Demand` uses the redundancy level only as `Level = Lost` (through the counter). Simplex, Duplex, `Insufficient` and `Located` appear nowhere in it. From the specs, a sensor that is persistently unusable, with invalid readings, is ignored by the cross-check (XC-07) and never latched Failed (X3 needs a located outlier). In that case `Failed_Sensors` stays 0 and the mode stays Normal until all three sensors are lost for 12 frames. This is derived from specifications; the bodies of `Cross_Check` and `Voter` were not read, so a path that latches such a sensor may exist. | Read the health update in `Cross_Check`. If confirmed, decide on a persistence trigger on `Level` (a design decision, not a comment fix). |
| F-MOD-3 | `Mode_State` is a public record. Any caller can assign `Current` directly, so the one-way latch is a property of `Update`, not of the type. `Reset` is callable from anywhere. | Review every caller (not read). Consider a private type. |
| F-MOD-4 | `fsac-modes.ads` still says "placeholder IDs". `fsac-control.ads` cites `HLR-MOD-xxxx` for the persistent-saturation trigger; under this file that is `HLR-MOD-0005` (it closes F-3 of `HLR_CTL`). The IT group cites `HLR-MOD-0001`; the properties it checks are 0008 and 0011. Comment edits only. | Edit the three comments. |
| F-MOD-5 | `Scaled_Params` yields a valid set by its body: gains and limits are `Min`ed with the base, limits are floored at 1, and the new `Integrator_Limit` is `Min`ed with the new `Out_Limit`. So `Out_Limit > 0`, `Rate_Limit > 0`, `Integrator_Limit <= Out_Limit` and `<= 30 percent` hold. The postcondition states only upper bounds. Validity is carried by the predicate of the result type, checked at return. No clause says the scales are applied, that scale 1.0 returns the base, or that the floors act. **[rev 2]** MD-09a covers the identity clause (scale 1.0 returns the base). The floors-act clause is not covered, as F-MOD-6 shows. | Confirm the predicate check in the GNATprove summary. Decide on an identity clause in the postcondition. |
| F-MOD-6 | **[rev 2]** `Gain_Floor` is typed `Surface_Limit` (a surface fraction) but applied to `Kq` (a `Gain`). It compiles because both are `Q16` subtypes. It is an absolute 6554 (= 0.10), not tied to the base gain. The application is `Min (Base.Kq, Max (50, 6554))`. The floor changes a result only when the base `Kq` lies between 6554 and about 9362 in Degraded_2, or between 6554 and 13108 in Direct; below 6554 the `Min` with the base wins, so the floor never raises a result. MD-09e uses `Kq => 100`: `Min (100, Max (50, 6554)) = 100`, the base value, so the floor never binds there either. No test uses a base in the binding window (the bases are 131072 and 100), so the floor is never the binding limit in any test. Lowering gain on an unstable airframe can destroy stability, and the lower gain margin is not computed (FHA FC-16). | Retype the floor as `Gain`. Add a test with a base in the binding window, or state that the floor is untested. |
| F-MOD-7 | **[rev 2]** Confirmed. The MD numbering jumps from MD-10 to MD-12. MD-11 is absent from the file; the comment block jumps from MD-10 to MD-12. | Ask whether a check was removed. |
| F-MOD-8 | **[rev 2]** Confirmed. The table assumes three LRUs (`Healthy_Lrus = 2` is Degraded_1) and three sensors (`Count_Failed` is written out for three). The integration campaign passes `Healthy_Lrus => 3` and `Actuator_Degraded => False`, so the LRU and actuator rows are exercised only by the MD-01 unit checks, never by a real producer. Per the handoff, `Healthy_Lrus` is a constant 3 and the actuator side is not built. | Settle in `HLR_SYS.md` (`fsac.ads`). |
| F-MOD-9 | **F-4 of `HLR_CTL` is closed.** The header of `fsac-control-params.ads` credits the predicate with `Ki_Dt >= 0`. The predicate checks only `Kq > 0`; `Ki_Dt >= 0` holds because the subtype `Gain` is `0 .. 16.0`. The header attributes the property to the wrong place. `Kq > 0` is in the predicate. | Comment edit in the params header. |
| F-MOD-10 | **[rev 2, new]** The MD-12 generator draws `Level` only from `Lost` or `Triplex`. `Simplex` and `Duplex` are never fed to it. This is harmless today, because `Demand` reads `Level` only through the Lost counter. It would hide a regression if `Demand` started to use `Level` directly. | Widen the generator, or note the restriction in the test header. |

## 5. Obligations without a statement

| Obligation | Where it appears | Why there is no ID |
| :--- | :--- | :--- |
| Only Fail_Passive has an inactive profile, and only Direct and Fail_Passive are unscheduled. | MD-08b, MD-08c | No ID left in the block. Proposal: `HLR-MOD-0017` and `0018`, which needs an index and header update. |
| When the profile is inactive, the surface shall be held at its last command. | Header of `Scaled_Params`; IT-04c ("the command is held") | The hold is the damper's job; the wiring was not read. |
| Normal and Degraded_1 give the same authority. | `Profile_Of` | Stated in the header only. |
| The numeric scales, the floor and the limits 4, 10 and 12. | Placeholders (note 6) | No analysis exists to state them. |
| An unresolved duplex is a degradation event (item left open in `HLR_SIG.md`, note 26). | MD-02b, MD-04c | Covered by `HLR-MOD-0005` (the Unresolved counter). Whether the Voter's unresolved duplex reaches that counter was not read here. |

## 6. What this file does not cover

1. The bodies of `fsac-fixed_math` (`Mul_Q`), `fsac-control.ads` (`Loop_Status`), `fsac.ads` (`Num_Lrus`, `Max_Uncorrected_Frames`), ADR-012, and every caller of `Update` and `Profile_Of`.
2. The producers of `Healthy_Lrus` and `Actuator_Degraded`, and every consumer of `Update` and `Profile_Of`.
3. Whether the thresholds are right. Every limit and scale is a placeholder.
4. Closed-loop behaviour of the reduced-gain modes.
5. Any claim of certification.

## 7. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First saved version. 16 statements, 9 findings, 5 unassigned obligations. Closes F-3 of `HLR_CTL` once the comment is edited, and F-4 of `HLR_CTL` (F-MOD-9). |
| 2 | Read the MD and IT test bodies. F-MOD-1: added that MD-02g tests the three counters at their limits together, not the table rows combined; the finding stands. F-MOD-6: corrected the binding window (6554 to about 9362 in Degraded_2, 6554 to 13108 in Direct) and noted MD-09e uses a base of 100 so the floor never binds; added a test/retest action. Note 7 rewritten to match. Note 8 settled (assertions were on; MD-10 catches `Assertion_Error`). F-MOD-7 confirmed (MD-11 absent). F-MOD-8 confirmed (integration passes `Healthy_Lrus => 3`, `Actuator_Degraded => False`). F-MOD-5: identity clause covered by MD-09a; floors-act clause not covered. New F-MOD-10: MD-12 generator never feeds Simplex or Duplex. Section 6 item 1 narrowed to what was not read. |
| 3 | F-MOD-1 partly closed: `Demand` now has a proved postcondition (M1 to M3). Evidence of 0003 and 0004 updated. No statement changed meaning. |
| 4 | F-MOD-1 narrowed: clauses M4 to M6 added to the `Demand` postcondition (proof total unchanged at 266). No statement changed meaning. |