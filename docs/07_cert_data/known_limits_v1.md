# FSAC: Known Limits of v1

| Item | Value |
| :--- | :--- |
| File | `docs/07_cert_data/known_limits_v1.md` |
| Revision | 11 |
| Purpose | One place that says what the v1 baseline does not do, which findings are still open, and what closed them |
| Baseline | The `v1` tag (`git show v1`), with additions at `v1.1` (sanitizer runs) and `v1.2` (damper reference model). The record of what ran is the message of each tag |
| Status | **A statement of limits, not of compliance.** Read this before giving any weight to a pass in `verification_campaign.md` |

## 1. What v1 is

A learning and portfolio baseline of a flight-stability computer: a SPARK core (types, fixed-point kernel, gain schedule, pitch-rate damper, signal management, mode logic, LRU consensus, actuator vote and monitor), a C layer (sensor driver, secure-boot decision, mission-bus gateway), an Ada/C bridge, requirements derived from that code, trace links, and a campaign script that runs it all. Every proof and test was run by the owner on one machine.

## 2. The limits that apply to everything

| # | Limit |
| :-: | :--- |
| L-1 | **No claim of certification.** There is no authority, no applicant and no aircraft programme. No objective list of any standard is used |
| L-2 | **One author.** The code, the HLR statements, the tests and the models inside the tests were written by the same author with an AI assistant. A passing test shows the code does what its author expected. It is not an independent check. `HLR_*.md` section 1 says so for every area |
| L-3 | **Every number that matters is a placeholder:** gains, limits, thresholds, persistence limits, mode scales, the gain floor, the vote and monitor limits, the observer model, the message set of the mission bus, and the rates. None comes from an airframe or a safety analysis |
| L-4 | **No plant.** Closed-loop stability, gain and phase margins and the lower gain margin of the reduced modes are not computed (FHA FC-16). The integration tests use a one-frame lag, not an airframe. **Partial evidence since v1.3:** a two-state integer placeholder plant (`docs/02_system/plant_model.md` rev 3, `test_plant_loop.adb`, `test_plant_modes.adb`) shows the real damper holding it at 100 percent and at the 70 and 50 percent mode scales, and diverging at 5 percent. 10 percent is unresolved. Every coefficient is invented, so this is behaviour on a placeholder, not a margin of any aircraft. The runs are not in the campaign |
| L-5 | **No timing.** No schedule, WCET analysis, jitter or on-target measurement exists. `SYS-TIM-0001 .. 0003` are constants and consistency checks |
| L-6 | **Security evidence is against fakes.** The boot tests use a fake verifier. The Root of Trust, the crypto library and the signing facility are assumptions. The gateway tests use a fake bus |
| L-7 | **No hardware.** No FPGA, LRU, sensor, actuator, output-enable register, BSP or last-chance handler exists |

## 3. What the verification does not include

| # | Gap | What would close it |
| :-: | :--- | :--- |
| V-1 | Sanitizer runs cover the three C tests (gateway, boot, sensor driver) on one Linux toolchain (Ubuntu GCC 15.2.0 in WSL2), with the tests as written and the fixed-seed fuzz campaign. A test result, not a proof for every input. **Closed in v1.1** | More inputs: a longer or differently seeded fuzz run, a second compiler |
| V-2 | No MISRA tool run. Rule 15.5 (early returns) needs a deviation record | A tool run and a deviation register |
| V-3 | Structural coverage only for `fsac_gw_1553.c` and `fsac_secure_boot.c`. None for the sensor driver or the Ada core | `gcov` on the C driver, an Ada coverage tool for the core |
| V-4 | No object-code check. The release build exists, but object code is not compared with the source | A review of the generated code |
| V-5 | The reference model of the control law (`verification/requirements_tests/reference_model.py`, written from the header and the statements, without the body) agrees with `Pitch_Rate_Damper.Step` on 18 000 frames (seed 1, 300 sequences, 0 differing under reading B, 627 under reading A). Campaign runs V-24 and V-25. **Closed in v1.2 for the damper law, with limits:** one seed; a demand exactly at Out_Limit is covered only on the first frame of each sequence (V-26, from the initial state), and there the model follows the body for the status (F-12); `Rebase`, `Make_Params` and the gain schedule are not modelled; model, tests and code share an author | A second seed, equality vectors mid-sequence with a non-zero integrator, a model of `Rebase` and `Make_Params`, a model by someone else |
| V-6 | The models inside `test_consensus` and `test_actuator` share an author with the code (F-CON-12) | A model by someone else |
| V-7 | The restrictions of `fsac.adc` apply to the core build and the proofs, not to the test programs (`fsac_core.gpr`). Whether object code under them was inspected is not recorded (F-SUB-2) | A recorded run of the release image |

## 4. Open findings that affect behaviour

| Area | IDs | Limit | Effect |
| :--- | :--- | :--- | :--- |
| Mode logic | F-MOD-1 | `Profile_Of` has no contract. `Demand` has a proved postcondition (M1 to M3, v1.6) that pins the Fail_Passive and Normal anchors and "at least Direct"; M4 to M6 (after v1.6) add lower bounds for the Degraded rows and pin Direct or worse to its triggers; a body returning Degraded_1 or Degraded_2 with no trigger would still pass. The clauses share an author with the body | A wrong row would pass the proof |
| | F-MOD-2 | A persistently unusable sensor may never be latched Failed (derived from specifications, a question) | The mode could stay Normal until all sensors are lost |
| | F-MOD-3 | `Mode_State` is a public record | The one-way latch is a property of `Update`, not of the type |
| | F-MOD-6 | The gain floor on `Kq` is typed as a surface limit and is never the binding limit in any test | The floor's effect is untested |
| Signal management | F-SIG-12, F-SIG-16 | `Predict` has a proved postcondition (P1 to P3, after v1.7), closed in part: P1 restates the body and shares its author, so it does not show the formula is right. `Aided` has a proved clause (V6, after v1.8), closed in part: it is stated on the published cross-check report, which the Voter's postcondition does not tie to the cross-check result | A body that reported Unresolved and did not aid could still pass the proof. Only tests would catch it |
| | F-SIG-8, F-SIG-10 | The three-sensor decision, the two-sensor reference rule and the bucket arithmetic have no contract clause | Tested only |
| Control laws | `HLR_CTL.md` F-5 to F-12 | Gain-schedule tests cover 5 of 8 breakpoints. The integrator clamp is never reached by a test. No test builds an invalid parameter set. Two separate floors act on `Kq` (F-9). The mode logic reverts on a different counter than the damper's hold counter (F-10). The header of the damper does not say which demand the anti-windup test uses; the body implements the demand after this frame's integrator step, and the header's equality case is now stated (F-11, F-CTL-11). At a demand exactly at Out_Limit the integrator updates and the status is Nominal, as clause C6 of the damper header states (F-12). The Fixed_Math header cites an independent Python model that did not exist until the damper one (F-NUM-1 of `HLR_NUM.md`) | See the file |
| Numerics, bridge | F-NUM-2, F-NUM-3, F-BRG-1 | `To_Rate_Error` has no test. Row 4 over row 5 of `Classify` is untested | Small |
| Sensor driver | F-HSI-1, F-HSI-3, F-HSI-4, F-HSI-6, F-HSI-7, F-HSI-8 | The driver accepts 9.2 rad/s and the bridge stops it. The C scaling is never compared with `Mul_Q`. The single copy of the mailbox is untested. The mailbox layout and limits are not compared with Ada. End to end covers flag and range faults only | See `HLR_HSI.md` |
| Consensus | F-CON-2, F-CON-4, F-CON-6, F-CON-11, F-CON-13, F-CCDL-1 | After one LRU fails, nobody is latched by miscompare. A three-way split latches both outer LRUs. A frame without a reference restarts the divergence count. Three silent LRUs reach Fail_Passive 3 frames after the limit. **Silence is itself a latching trigger, so the CCDL is an availability path with no authentication** | A forged or flooded link can cause a failure. v1 does nothing against it |
| | `ICD_ccdl.md` OI-1 to OI-6 | No clock synchronisation, no real latency, no authentication, no physical layer | The consensus has no producer |
| Actuator | F-ACT-1 to F-ACT-4 | With two usable LRUs the vote can be wrong by half their gap. Three LRUs can vote on different inputs if one CCDL frame is lost. The tracking threshold has no plant lag behind it. A failed feedback sensor degrades the mode after 10 frames | The real summing and the real actuator are not designed. **F-ACT-3 partial evidence (P-5, isolated):** with a first-order lag between command and feedback on the placeholder plant, the monitor tolerated 80 ms for commands up to 22624 raw and latched at 160 ms with the largest command (`plant_model.md` rev 4). Not a margin of any actuator; the consistent loop is not run |
| Integration | F-INT-1 | At a mode change the surface command steps by 9831 and 6553 against new rate limits of 2293 and 1638 (observed in `test_chain`, open loop with the command on the limit). With the placeholder plant in the loop the steps are 454 and 389 raw (alpha0 6554) and 1814 and 1550 (alpha0 26214), and `Rebase` clamps nothing, so 9831 and 6553 are an upper bound. A disturbance large enough to reach it was not tried | A design question for the FHA |
| | F-INT-3, F-INT-4 | The gateway isolation test shows the harness only. Every integration test shares one damper among the three LRUs | Real isolation needs the memory map. A failed LRU never changes the damper |
| System | F-SYS-1, F-SYS-2, F-SYS-3, F-SYS-5, F-SYS-6 | 24 frames equals 120 ms, not "below". `Sensors_Per_Measurement` is declared twice. The jitter pragma allows 50 us against a 25 us requirement. The three-LRU and three-sensor assumptions are unchecked outside the consensus. The `fsac.ads` TRACEABILITY comment lacks the `HLR-SYS` IDs | Each is a build-time check or a comment |
| | F-SUB-3, F-SUB-4 | No target last-chance handler. `fsac_core.gpr` cites `tests/fsac_tests.gpr`, which does not exist | |

## 5. Deliberately outside v1

The CCDL driver and its authentication; clock synchronisation; summing or voting at the surface; the output-enable register and the BSP; the maintenance session (P7) and the log (P8); the FPGA design; the memory map and the hypervisor; the plant model, SIL and HIL; WCET analysis; the roll and yaw dampers and the outer loops; `ICD_maintenance.md`; ADR-002 to 006 and ADR-013 (cited, not written).

## 6. Closed during v1

F-SIG-14 (reference that never expired at `Max_Age` 24: the bound is now 23 and a compile-time check keeps it so, test OB-14). F-ACT-5 and F-ACT-6 (the vote and the monitor feed the mode logic in `test_full_loop`). F-CON-7, F-CON-8 and F-CON-9 (miscompare model, `Median` contract, consensus connected to the modes). F-CON-3 for v1 (the ICD exists, as a placeholder). F-4 of `HLR_CTL.md` (`Ki_Dt >= 0` comes from the subtype `Gain`), F-1, F-2 and F-3. F-HSI-2, F-HSI-9, F-SUB-1, F-SUB-5. D-10, D-13, D-15. VF-1 to VF-9 of the campaign. Limit V-1 (v1.1) and limit V-5 (v1.2), see section 3.

## 7. What a reader may rely on

Only this: at the tagged commit, `verification/run_campaign.sh` printed the results in the tag message. A reader may rely on those lines and on the evidence labels of `PSecAC.md`, section 5.2. Nothing in v1 supports a stronger claim.

## 8. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version, at the v1 tag. |
| 2 | At v1.2: limit V-5 closed with its remaining limits; F-11 of `HLR_CTL.md` (F-CTL-11) and F-NUM-1 (written as F-NUM-4 in error) recorded in section 4; baseline row updated. |
| 3 | Equality case tested (V-26): limit V-5 and the control-laws row updated, F-12 added. |
| 4 | Plant model results (P-1 to P-4) added to L-4 and to the F-INT-1 row. F-ACT-3 stays open: P-5 is not run. |
| 5 | P-5 (isolated) result added to the actuator row. F-ACT-3 stays open. |
| 6 | Finding number corrected: the Python-model finding is F-NUM-1, not F-NUM-4 (F-NUM-4 is a different finding). Control-laws row range now F-5 to F-12. |
| 7 | F-12 decided: Nominal at a demand exactly equal to Out_Limit, stated in clause C6 of the damper header (`c114138`). The model still follows the body there, so it is not independent on that point. |
| 8 | F-MOD-1 partly closed: `Demand` postcondition M1 to M3 (proof 266). |
| 9 | F-MOD-1 narrowed: M4 to M6 added (proof still 266). |
| 10 | F-SIG-12 closed in part: `Predict` postcondition P1 to P3 added (proof 267). Control-laws row corrected: C6 states the F-12 equality case. |
| 11 | F-SIG-16 closed in part: Voter property V6 added (proof still 267). |