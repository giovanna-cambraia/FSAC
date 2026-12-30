# FSAC: Verification Campaign

| Item | Value |
| :--- | :--- |
| File | `docs/07_cert_data/verification_campaign.md` |
| Revision | 11 |
| Purpose | What is run, the exact command, the expected result, and the record of a run, with the commit and the tool versions |
| Platform | Windows, Git Bash (MINGW64), work machine, repo at `~/projetos-dv/FSAC` |
| Status | **A record of runs on the owner's machine. Not a certification record.** No run is independent |

## 1. Rules

1. A result belongs to the commit it was run on. A result from another commit does not count.
2. The whole campaign is run by one script, `verification/run_campaign.sh`. The record of a baseline is the output of **one** run of that script at the tagged commit, not a collection of runs from different days.
3. "Expected" is the number recorded in the last good run. A different number is a finding, not a reason to edit a test (the G-06 case, section 5). When a requirement, a test or a unit is added, the expected values at the top of the script change in the same commit.
4. A passing test shows only that the checks written passed. It does not show that the checks are enough.
5. Generated files (executables, objects, coverage files, `trace_matrix.csv`, `build/`) are not committed.
6. The script prints one line per run and a record block (commit, tree state, tool versions). It exits with a non-zero code if any run differs from its expected value.

## 2. Campaign

| ID | What | Expected |
| :-: | :--- | :--- |
| V-01 | Core build, debug profile (`gprbuild -P software/core_spark/fsac_core.gpr -XFSAC_PROFILE=debug -f`) | clean: no warning, no error (`-gnatwe`) |
| V-02 | Core build, release profile (same, release) | clean |
| V-03 | Proof (`gnatprove -P software/core_spark/fsac_core.gpr`) | all checks proved, 267 checks (the `Predict` postcondition, clauses P1 to P3, added one to the earlier 266; the Voter clause V6 changed nothing) |
| V-04 | Bridge test (`gprbuild -P fsac_bridge_tests.gpr`, `./test_bridge`) | 39 passed, 0 failed |
| V-05 | Sensor driver, C (`test_sensor_ingest.c` with `fsac_sensor_ingest.c`) | 154 passed, 0 failed |
| V-06 | Secure boot, C (`test_secure_boot.c` with `fsac_secure_boot.c`) | 846 passed, 0 failed |
| V-07 | Mission gateway, C (`test_gw_1553.c` with `fsac_gw_1553.c`) | 4822 passed, 0 failed |
| V-08 | Gateway coverage (`gcov -b -c`) | lines 100% of 141, branches 100% of 112, calls 100% of 19 |
| V-09 | Boot coverage (`gcov -b -c`) | lines 100% of 121, branches 100% of 122, calls 100% of 38 (recorded in `PSecAC.md`; the command is new here, so a first difference is a finding) |
| V-10 | `test_core` (gnatmake, `-gnata -gnato`) | 127 passed, 0 failed |
| V-11 | `test_signal_mgmt` | 206 passed, 0 failed |
| V-12 | `test_consensus` | 46 passed, 0 failed |
| V-13 | `test_actuator` | 59 passed, 0 failed |
| V-14 | Integration: `test_chain` | 28 passed, 0 failed |
| V-15 | Integration: `test_gateway_isolation` | 33 passed, 0 failed |
| V-16 | Integration: `test_consensus_modes` | 33 passed, 0 failed |
| V-17 | Integration: `test_full_loop` | 59 passed, 0 failed |
| V-18 | Trace check (`python traceability/trace_check.py`) | 0 errors, 198 IDs seen, 195 defined, 3 undefined |
| V-19 | Private-key scan, working tree (one header pattern) | no match |
| V-20 | Private-key scan, git history (same pattern) | no match |
| V-21 | Sanitizer: mission gateway (`verification/run_sanitizers.sh`, WSL, AddressSanitizer and UndefinedBehaviorSanitizer) | 4822 passed, 0 failed, exit 0, no finding |
| V-22 | Sanitizer: secure boot | 846 passed, 0 failed, exit 0, no finding |
| V-23 | Sanitizer: sensor driver | 154 passed, 0 failed, exit 0, no finding |
| V-24 | Damper reference model, vector generation (`reference_model.py --vectors build/campaign/damper_vectors.csv --seed 1 --sequences 300 --frames 60`, sha256 of the file) | `3cf3978ca45358ec3f1ad14784fbc2588cffe133461cdc63957a9f3791ee09d8` |
| V-25 | Damper against the model (`test_damper_vectors` on that file) | agrees with reading B, 3 passed, 0 failed (18 000 frames, 0 differing under B, 627 under A) |
| V-26 | Damper reference model, exact-limit vectors (`reference_model.py --edge-vectors build/campaign/damper_edge_vectors.csv --seed 1 --sequences 200 --frames 30`, sha256 of the file) | `02e1795a8964844c4d08b254c70e8b1a6b9a1a75151712570ccfd304c5d94337` |
| V-26b | Damper against the model on the edge vectors (`test_damper_vectors`) | agrees with reading B, 3 passed, 0 failed (6000 frames, 0 differing under B, 242 under A). The first frame of each sequence has the demand exactly at Out_Limit |
| V-27 | Plant model, run P-1 (`verification/mil/plant_model.py`, defaults: alpha0 6554, 400 frames, sha256 of the trace) | `ce4df66a5e112e284a18f0f27d2d8579e16e7bd44b45d917a1c265fd46003615` |
| V-28 | Integration: `test_plant_loop` (open loop equals the P-1 trace bit for bit, closed loop at scale 1.0, sweep without saturation) | 6 passed, 0 failed. The sweep table is read, not judged |
| V-29 | Integration: `test_plant_modes` (mode changes with the plant in the loop) | 4 passed, 0 failed. The step sizes are read, not judged |
| V-30 | Integration: `test_plant_actuator` (P-5, isolated: monitor against a lagged feedback) | 2 passed, 0 failed. Locked for reproducibility only; the gap and latching table is read, not judged |

Notes:
- The C tests use `-std=c11 -Wall -Wextra -Wpedantic -Wconversion -Wshadow`. The Ada tests use `gnatmake -gnat2012 -gnata -gnato`. `-gnata` is required (MD-10 depends on it).
- The Ada and C test programs use `Ada.Text_IO` or the standard library, so they are built outside `fsac_core.gpr` and without `fsac.adc` on purpose. The flight configuration is V-01 to V-03.
- The integration programs are built by `fsac_integration_tests.gpr` in `software/integration/tests/`.
- V-18 changes when requirements are added or adopted (the six gateway proposals were adopted in v1).
- V-21 to V-23 are run by `verification/run_sanitizers.sh` in WSL (Ubuntu, GCC 15.2.0, on the second machine), not by `run_campaign.sh`, and add no line to the 28-run result of `run_campaign.sh` (V-01 to V-20, V-24 to V-30, with V-26b). From Git Bash: `R=$(MSYS_NO_PATHCONV=1 wsl -e wslpath -u "$(pwd -W)")` then `MSYS_NO_PATHCONV=1 wsl -e bash -c 'tr -d "\r" < "$1/verification/run_sanitizers.sh" | bash -s -- "$1"' _ "$R"`.
- V-24 and V-25 lock reading B of the anti-windup rule (HLR-CTL-0022, F-CTL-11 in HLR_CTL.md, listed there as F-11). If the damper ever agrees with A, with both, or with neither, V-25 fails. The model and the Ada share an author, so the independence is of reading, not of author. One seed only.

## 3. Tool versions

The script prints these in every record: gcc (default in the shell, Alire GNAT-FSF-builds 16.1.0), MinGW gcc (15.2.0, used once for the gateway cross-check, not in the script), GNATprove (FSF 16.1.0), GPRbuild (26.0.0), gnatmake (same toolchain), Python (3.12.10), git.

## 4. Record

**The record of the v1 baseline is the output of `verification/run_campaign.sh` at the tagged commit.** It is the message of the annotated tag `v1` (`git show v1`).

Results of the individual runs of this phase, for reference (each at the commit named, with only documents or link files modified, except where said):

| Run | Result | Commit |
| :-: | :--- | :--- |
| V-03 | 265 checks, all proved | working tree before `609c654` |
| V-04, V-05, V-06 | 39, 154, 846 passed, 0 failed | `9e9dc40` |
| V-07, V-08 | 4822 passed, 0 failed (first run 4820 passed, 2 failed, VF-1), coverage 100% | `4e2a17b` |
| V-10, V-11 | 127 and 201 passed, 0 failed (V-11 is now 206, see section 2) | `9e9dc40` |
| V-12 | 46 passed, 0 failed | `b774ad6` |
| V-13 | 59 passed, 0 failed | `609c654` |
| V-14, V-15, V-16 | 28, 33, 33 passed, 0 failed | uncommitted at the time of the run |
| V-17 | 59 passed, 0 failed | uncommitted at the time of the run |
| V-18 | 0 errors, 198 seen, 189 defined, 9 undefined | `19af492` plus two files |
| V-24, V-25 | Reading B, 3 passed, 0 failed, 22 of 22 runs as expected | working tree on top of `a4b8c08`, before the v1.2 commit |

## 5. Findings of the campaign

| ID | Finding | State |
| :-: | :--- | :-: |
| VF-1 | First `test_gw_1553` run: two failures in group G-06, `total(...) == 9U` and `== 11U`. Eight rejections were counted before the line, then two accepted frames, so the right values are 8 and 10. Every `step` check passed. Cause: arithmetic error in the test. The gateway source was not changed | closed |
| VF-2 | The headers of `test_secure_boot.c`, `test_gw_1553.c` and the banner of `fsac_secure_boot.c` named folders that do not exist | closed by the comment edits of this phase |
| VF-3 | The build line in the header of `test_core.adb` was garbled | closed |
| VF-4 | Two test executables were tracked by git although executables are ignored | closed |
| VF-5 | The gateway result is the same with two compilers. The earlier `NULL` compile failure did not recur | informative |
| VF-6 | The first build of `test_gateway_isolation.adb` failed on a reserved word used as a variable name. The first link failed because a helper file had been created empty | closed |
| VF-7 | The first builds of the consensus unit failed on a redundant `with` (an error under `-gnatwe`) and a missing `use type` | closed |
| VF-8 | A link file named `con.links` could not be written: `CON` is a reserved device name on Windows. It is `hlr_con.links` | closed |
| VF-9 | The integration test programs and the consensus and actuator units are not in the 218-check baseline of earlier records. The proof total is now 265 | informative |

## 6. What this campaign does not cover

1. **Sanitizer runs outside the three C units.** V-21 to V-23 cover the gateway, boot and sensor driver only. Nothing sanitized for the Ada side.
2. **MISRA tool check.** None.
3. **Structural coverage of the Ada core and of the sensor driver.** Only the gateway and boot files have figures.
4. **WCET, timing, jitter, target hardware.** None exists.
5. **Closed-loop behaviour, stability margins, plant model, SIL or HIL.** Not built. The integration tests use a one-frame lag, not a plant.
6. **Independent review.** None. The tests, the models inside them and the code share one author.
7. **Object-code verification.** The release build exists, but no comparison of object code to source is made.

## 7. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version, from the runs of the first phase (V-01 to V-13). |
| 2 | Renumbered to V-01 to V-20: consensus, actuator and the four integration programs added, boot coverage added, proof total 265, trace check 198 IDs. The campaign is run by one script. The literal key-scan pattern is no longer written in this file. Findings VF-6 to VF-9 added; VF-2 to VF-4 closed. |
| 3 | Sanitizer runs added (V-21 to V-23, run by `run_sanitizers.sh` in WSL, outside the 20-run campaign). |
| 4 | V-24 and V-25 added (damper reference model, reading B locked). The campaign now has 22 runs. Header revision corrected. Section 4 and section 6 wording brought up to date (V-11 is 206, sanitizer limit narrowed). |
| 5 | V-26 and V-26b added (exact-limit vectors). The campaign now has 24 runs. At equality the integrator updates and the status is Nominal (F-12 in HLR_CTL.md); the model follows the body for the status, so it is not independent there. |
| 6 | V-27 to V-29 added (plant model P-1 trace, `test_plant_loop`, `test_plant_modes`). The campaign now has 27 runs. They lock the arithmetic and the reproducibility of the placeholder plant. The sweep and the mode-change steps are results to read; no margin is recorded (10 percent unresolved). |
| 7 | V-30 added (`test_plant_actuator`, P-5 isolated). The campaign now has 28 runs. Only reproducibility is locked; F-ACT-3 stays open. |
| 8 | Proof total 265 to 266: `Fsac.Modes.Demand` gained a postcondition (M1 to M3, F-MOD-1 partly closed). No run added; the campaign stays at 28 runs. |
| 9 | `Demand` postcondition extended with M4 to M6 (F-MOD-1 narrowed). Proof total stays 266; the campaign stays at 28 runs. |
| 10 | Proof total 266 to 267: `Fsac.Signal_Mgmt.Observer.Predict` gained a postcondition (P1 to P3, F-SIG-12 closed in part). No run added; the campaign stays at 28 runs. |
| 11 | Voter postcondition V6 added (F-SIG-16 closed in part). Proof total stays 267; the campaign stays at 28 runs. |