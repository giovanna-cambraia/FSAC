# FSAC: Verification Campaign

| Item | Value |
| :--- | :--- |
| File | `docs/07_cert_data/verification_campaign.md` |
| Revision | 1 |
| Purpose | What is run, the exact command, the expected result, and the record of the last run (SECR-PLAN-0003) |
| Platform | Windows, Git Bash (MINGW64), work machine, repo at `~/projetos-dv/FSAC` |
| Status | **A record of runs on the owner's machine. Not a certification record.** No run here is independent. |

## 1. Rules

1. A result belongs to the commit it was run on. A result from another commit does not count.
2. Every command starts from the repository root unless it says otherwise.
3. "Expected" is the number recorded in the last run. A different number is a finding, not a reason to edit the test (the G-06 case, section 5).
4. A test passing shows only that the checks written passed. It does not show the checks are enough.
5. Generated files (`*.exe`, `*.o`, `*.ali`, `*.gcov`, `trace_matrix.csv`) are not committed.

## 2. Tool versions

| Tool | Version |
| :--- | :--- |
| gcc (default in the shell, Alire) | GNAT-FSF-builds 16.1.0 |
| gcc (`/c/mingw64/bin/gcc`) | MinGW-W64 15.2.0. Used only for the gateway cross-check |
| gnatmake | from the Alire toolchain; version not printed separately |
| GNATprove | FSF 16.1.0 |
| GPRbuild | 26.0.0 (2026-04-15) |
| Python | 3.12.10 |

## 3. Campaign

| ID | What | Command | Expected |
| :-: | :--- | :--- | :--- |
| V-01 | Core build, debug | `gprbuild -P software/core_spark/fsac_core.gpr -XFSAC_PROFILE=debug -f` | ends with `[Archive] libfsac_core.a`, no warning (`-gnatwe`) |
| V-02 | Core build, release | same with `-XFSAC_PROFILE=release -f` | same |
| V-03 | Proof | `gnatprove -P software/core_spark/fsac_core.gpr` | `Success: all checks proved (218 checks).` |
| V-04 | Bridge test | `cd software/platform_bridge/tests`, `gprbuild -P fsac_bridge_tests.gpr`, `./test_bridge` | passed 39, failed 0 |
| V-05 | Sensor driver | `cd software/hal_c/tests`, `gcc -std=c11 -Wall -Wextra -Wpedantic -Wconversion -Wshadow -I../include -o test_sensor_ingest test_sensor_ingest.c ../src/sensor_ingest/fsac_sensor_ingest.c`, `./test_sensor_ingest` | passed 154, failed 0 |
| V-06 | Secure boot | same flags, `-o test_secure_boot test_secure_boot.c ../src/secure_boot_loader/fsac_secure_boot.c`, `./test_secure_boot` | passed 846, failed 0 |
| V-07 | Gateway | same flags, `-o test_gw_1553 test_gw_1553.c ../src/mission_gateway/fsac_gw_1553.c`, `./test_gw_1553` | passed 4822, failed 0, exit 0 |
| V-08 | Gateway coverage | `gcc -std=c11 -O0 --coverage -I../include -o test_gw_cov test_gw_1553.c ../src/mission_gateway/fsac_gw_1553.c`, `./test_gw_cov`, `gcov -b -c test_gw_cov-fsac_gw_1553`, then delete the generated files | lines 100% of 141, branches 100% of 112, calls 100% of 19 |
| V-09 | Core tests | `cd software/core_spark/tests`, `gnatmake -f -gnat2012 -gnata -gnato -o test_core test_core.adb -I../src -I../src/types -I../src/math -I../src/params -I../src/control -I../src/signal_mgmt -I../src/modes`, `./test_core` | passed 127, failed 0 |
| V-10 | Signal and mode tests | same, `-o test_signal_mgmt test_signal_mgmt.adb`, `./test_signal_mgmt` | passed 201, failed 0 |
| V-11 | Trace check | `python traceability/trace_check.py` (add `--csv traceability/trace_matrix.csv` for the matrix) | 182 IDs seen, 173 defined, 9 undefined, 0 errors, W-NOTEST 1 (`HLR-CTL-0012`) |
| V-12 | Key scan, tree | `grep -rIl "BEGIN .*PRIVATE KEY" . --exclude-dir=.git --exclude-dir=build` | no output |
| V-13 | Key scan, history | `git log --all -G"BEGIN .*PRIVATE KEY" --oneline` | no output |

Notes on the commands:
- V-09 and V-10 are built outside `fsac_core.gpr` on purpose. The test programs use `Ada.Text_IO`, which `fsac.adc` forbids.
- `-gnata` is required for V-09 and V-10. MD-10 depends on it.
- The boot coverage figure (100% of 121 lines, 122 branches, 38 calls) is recorded in `PSecAC.md`, section 6.1. **The command that produced it is not recorded here.** Add it when it is next run.
- V-01 to V-03 apply the flags `-gnatwa -gnatwe -gnatVa -gnatyM120` from the project file.

## 4. Record of the last run

Commit: runs V-01 to V-06 and V-09 to V-11 were made at `9e9dc40`, with only documents and `ctl.links` modified. Runs V-07 and V-08 were made after the test fix, at `4e2a17b`. Between the two commits the only source change is `test_gw_1553.c` (two literals). `9d93be9` followed and changed documents and link files only.

| ID | Result | Compiler or tool |
| :-: | :--- | :--- |
| V-01 | clean | GPRbuild 26.0.0 |
| V-02 | clean | same |
| V-03 | 218 checks, all proved, includes `fsac-modes` | GNATprove FSF 16.1.0 |
| V-04 | 39 passed, 0 failed | gcc 16.1.0 |
| V-05 | 154 passed, 0 failed | gcc 16.1.0 |
| V-06 | 846 passed, 0 failed (fake verifier) | gcc 16.1.0 |
| V-07 | **4822 passed, 0 failed.** First run: 4820 passed, 2 failed (section 5). Same result with both compilers | gcc 16.1.0 and MinGW 15.2.0 |
| V-08 | lines 100% of 141, branches 100% of 112, calls 100% of 19 | gcc 16.1.0, `gcov` |
| V-09 | 127 passed, 0 failed | gnatmake |
| V-10 | 201 passed, 0 failed | gnatmake |
| V-11 | 182 seen, 173 defined, 9 undefined, 8 link files, 0 errors, W-ORPHAN 0, W-NOTEST 1 | Python 3.12.10 |
| V-12, V-13 | empty (one pattern only) | grep, git |

The 9 undefined IDs are `HLR-NUM-0007 .. 0009` (unassigned) and the six proposals of `requirements_index.md`, section 5.1.

## 5. Findings of the campaign

| ID | Finding | State |
| :-: | :--- | :-: |
| VF-1 | First `test_gw_1553` run: two failures, `total(...) == 9U` and `== 11U` in group G-06. Eight rejections were counted before the line, then two accepted frames: the correct values are 8 and 10. Every `step` check passed. Cause: arithmetic error in the test. The gateway source was not changed | closed (4822 passed) |
| VF-2 | The headers of `test_secure_boot.c` and `test_gw_1553.c` name `../src/secure_boot/` and `../src/gw_1553/`. The real folders are `secure_boot_loader/` and `mission_gateway/`. The header commands fail as written | open (comment edit, D-13) |
| VF-3 | The build line in the header of `test_core.adb` is garbled in the comment | open (comment edit) |
| VF-4 | Two test executables were tracked by git although `*.exe` is ignored | to remove with `git rm --cached` |
| VF-5 | The gateway result is the same on two compilers. The earlier `NULL` compile failure on the work machine did not recur | informative |

## 6. What this campaign does not cover

1. **Sanitizer runs.** None. The shell has no sanitizer. Needed for `SECR-GW-0002` and `SECR-BOOT-0003`.
2. **MISRA tool check.** None.
3. **Structural coverage of the Ada core and of the sensor driver.** Only the gateway and boot files have `gcov` figures.
4. **WCET, timing, jitter, target hardware.** None exists.
5. **Closed-loop behaviour, stability margins, plant model, SIL or HIL.** Not built.
6. **Independent review.** None.
7. **Object-code verification.** The release build exists, but no comparison of object code to source is made.

## 7. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version, from the runs of this phase. |