# FSAC: Verification Campaign

| Item | Value |
| :--- | :--- |
| File | `docs/07_cert_data/verification_campaign.md` |
| Revision | 2 |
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
| V-03 | Proof (`gnatprove -P software/core_spark/fsac_core.gpr`) | all checks proved, 265 checks |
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

Notes:
- The C tests use `-std=c11 -Wall -Wextra -Wpedantic -Wconversion -Wshadow`. The Ada tests use `gnatmake -gnat2012 -gnata -gnato`. `-gnata` is required (MD-10 depends on it).
- The Ada and C test programs use `Ada.Text_IO` or the standard library, so they are built outside `fsac_core.gpr` and without `fsac.adc` on purpose. The flight configuration is V-01 to V-03.
- The integration programs are built by `fsac_integration_tests.gpr` in `software/integration/tests/`.
- V-18 changes when requirements are added or adopted (the six gateway proposals were adopted in v1).
- V-21 to V-23 are run by `verification/run_sanitizers.sh` in WSL (Ubuntu, GCC 15.2.0, on the second machine), not by `run_campaign.sh`, and add no line to its 20-of-20 result. From Git Bash: `R=$(MSYS_NO_PATHCONV=1 wsl -e wslpath -u "$(pwd -W)")` then `MSYS_NO_PATHCONV=1 wsl -e bash -c 'tr -d "\r" < "$1/verification/run_sanitizers.sh" | bash -s -- "$1"' _ "$R"`.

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
| V-10, V-11 | 127 and 201 passed, 0 failed | `9e9dc40` |
| V-12 | 46 passed, 0 failed | `b774ad6` |
| V-13 | 59 passed, 0 failed | `609c654` |
| V-14, V-15, V-16 | 28, 33, 33 passed, 0 failed | uncommitted at the time of the run |
| V-17 | 59 passed, 0 failed | uncommitted at the time of the run |
| V-18 | 0 errors, 198 seen, 189 defined, 9 undefined | `19af492` plus two files |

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

1. **Sanitizer runs.** None. The shell has no sanitizer. Needed for `SECR-GW-0002` and `SECR-BOOT-0003`.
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
