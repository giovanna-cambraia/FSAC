# FSAC: Configuration Index (SCI and HCI)

| Item | Value |
| :--- | :--- |
| File | `docs/07_cert_data/configuration_index.md` |
| Revision | 1 |
| Purpose | Which files make up the baseline, which tools built it, and what is not yet under configuration control (SECR-PLAN-0003, ADR-007) |
| Built from | `git ls-files` at the time of writing (182 tracked paths, 74 of them other than `.gitkeep`), the ADR-007 grep, `verification_campaign.md` |
| Status | **Index of a learning and portfolio project. Not a certified configuration index.** No file hash is recorded. A file is identified by its path and the commit. |

## 1. Baseline

| Item | Value |
| :--- | :--- |
| Tag | **Not created.** `part5-security` waits for D-10, D-13 and D-15 (decision open) |
| Last commit recorded here | `9d93be9`. Commits made after it are not covered by this index |
| Tracked executables | None. The two test `.exe` files no longer appear in `git ls-files` |
| Untracked, ignored | `build/`, `*.o`, `*.ali`, `*.exe`, coverage files, `FSAC.md` (the handoff), `trace_matrix.csv` once it is in `.gitignore` |

A result belongs to the commit it ran on (`verification_campaign.md`, rule 1).

## 2. Software configuration items (SCI)

| Group | Files | Notes |
| :--- | :--- | :--- |
| Core build | `software/core_spark/fsac_core.gpr`, `fsac.adc` | The project applies `fsac.adc` to the core only |
| Core, types and math | `src/fsac.ads`, `src/types/fsac-types.ads`, `src/math/fsac-fixed_math.ads/.adb` | |
| Core, parameters and control | `src/params/fsac-control-params.ads`, `src/control/fsac-control.ads`, `...-gain_schedule.ads/.adb`, `...-pitch_rate_damper.ads/.adb` | |
| Core, signal management | `src/signal_mgmt/fsac-signal_mgmt.ads` and the `cross_check`, `mid_value_select`, `observer`, `voter` units (`.ads` and `.adb`) | |
| Core, modes | `src/modes/fsac-modes.ads/.adb` | |
| Ada/C bridge | `software/platform_bridge/fsac-platform_ports.ads/.adb` | |
| C drivers | `software/hal_c/include/fsac_gw_1553.h`, `fsac_hsi_sensor.h`, `fsac_secure_boot.h`; `src/mission_gateway/fsac_gw_1553.c`, `src/secure_boot_loader/fsac_secure_boot.c`, `src/sensor_ingest/fsac_sensor_ingest.c` | |
| C MISRA notes | `software/hal_c/misra/README.md` | No MISRA tool has been run |
| Tests, Ada | `software/core_spark/tests/test_core.adb`, `test_signal_mgmt.adb`; `software/platform_bridge/tests/test_bridge.adb`, `fsac_bridge_tests.gpr`, `fsac_bridge_test_helpers.c` | |
| Tests, C | `software/hal_c/tests/test_gw_1553.c`, `test_secure_boot.c`, `test_sensor_ingest.c`, `reference_crc.py` | |
| Trace tooling | `traceability/trace_check.py`, `traceability/links/*.links` (8 files) | The checker is a review aid, not a qualified tool |
| Repository files | `.gitignore`, `.vscode/settings.json`, `CODEOWNERS`, `Makefile`, `README.md`, `alire.toml` | Not read in this phase |
| Placeholders | Folders `actuator_out`, `bit`, `ccdl` under `software/hal_c/src/` hold only `.gitkeep` | Nothing is built there |

## 3. Data items

| Group | Files |
| :--- | :--- |
| Requirements | `docs/03_requirements/requirements_index.md`, `HLR/HLR_BRG.md`, `HLR_CTL.md`, `HLR_HSI.md`, `HLR_MOD.md`, `HLR_NUM.md`, `HLR_SIG.md`, `HLR_SYS.md` |
| Safety and timing | `docs/02_system/FHA.md`, `FDIR_timing_analysis.md` |
| Decisions | `docs/02_system/architecture/adr/ADR-007` to `ADR-012` |
| Interface | `docs/04_interface/ICD_mission_bus.md` |
| Security | `docs/05_security/PSecAC.md`, `TARA.md`, `security_architecture.md`; `security/signing/secure_boot.md` |
| Certification data | `docs/07_cert_data/` (this file, `compliance_matrix.md`, `verification_campaign.md`) once committed |

## 4. Tools used to build and verify

| Tool | Version |
| :--- | :--- |
| gcc (Alire, default) | GNAT-FSF-builds 16.1.0 |
| gcc (MinGW, cross-check only) | MinGW-W64 15.2.0 |
| GNATprove | FSF 16.1.0 |
| GPRbuild | 26.0.0 |
| Python | 3.12.10 |
| gnatmake | **not recorded** |
| git | **not recorded** |

## 5. Hardware configuration items (HCI)

| Item | Value |
| :--- | :--- |
| FPGA bitstream version | **Not assigned.** ADR-007 requires the version to be recorded with the software baseline, but its text (line 18) only says a mismatch between bitstream and software is the usual cause of a hardware-flag fault. No version is named anywhere in the repository |
| FPGA source | None. No RTL exists |
| Root of Trust, LRUs, sensors | Specified, not built. No part number is recorded |

## 6. Cited but not in the repository

These are named by tracked files but absent from `git ls-files`. They may exist untracked, or not exist.

| Item | Cited by |
| :--- | :--- |
| `ADR-001` to `ADR-006`, `ADR-013` | `HLR_*.md`, `fsac.ads`, `PSecAC.md` |
| `ci/gates.yaml` | `fsac.ads` |
| `ICD_maintenance.md`, `ICD_ccdl.md` | `PSecAC.md` |
| `verification/requirements_tests/reference_model.py` | `HLR_CTL.md` note 6 |
| `software/config/memory_map/`, `software/os/bsp` | `PSecAC.md`, `fsac.adc` |
| `tools/codegen/`, `models/control_laws/`, `verification/mil/` | `fsac-control-params.ads` |
| `tests/fsac_tests.gpr` | `fsac_core.gpr` (the tests are built with `gnatmake`) |

## 7. Open items

1. Choose the tag (`part5-security`) and record its commit in section 1.
2. Record the `gnatmake` and `git` versions.
3. Assign and record the bitstream version, or state in ADR-007 that none exists.
4. Decide whether the missing ADRs and files of section 6 should exist.
5. Add `traceability/trace_matrix.csv` to `.gitignore`.

## 8. What this index does not cover

1. File hashes. A path and a commit identify a file here.
2. Problem reports and change requests.
3. Independent review of the baseline.
4. Anything outside the repository.

## 9. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version, from the tracked file list of this phase. |