# FSAC: Configuration Index (SCI and HCI)

| Item | Value |
| :--- | :--- |
| File | `docs/07_cert_data/configuration_index.md` |
| Revision | 2 |
| Purpose | Which files make up the baseline, which tools built it, and what is not under configuration control (SECR-PLAN-0003, ADR-007) |
| Built from | `git ls-files`, the git log of this phase, `verification_campaign.md` rev 2 |
| Status | **Index of a learning and portfolio project. Not a certified configuration index.** No file hash is recorded. A file is identified by its path and the commit |

## 1. Baseline

| Item | Value |
| :--- | :--- |
| Tag | **`v1`, not yet created.** It is made after round 3 (section 7). The record of the baseline is the output of `verification/run_campaign.sh` at that commit |
| Last commit before the tag | to be filled when the tag is made |
| Tracked executables | None |
| Untracked, ignored | `build/`, objects, executables, coverage files, `FSAC.md` (the handoff), `traceability/trace_matrix.csv` |

A result belongs to the commit it ran on (`verification_campaign.md`, rule 1).

## 2. Software configuration items (SCI)

| Group | Files | Notes |
| :--- | :--- | :--- |
| Core build | `software/core_spark/fsac_core.gpr`, `fsac.adc` | The project applies `fsac.adc` to the core only. `Source_Dirs` includes `src/consensus` and `src/actuator` |
| Core, types, math | `src/fsac.ads`, `src/types/fsac-types.ads`, `src/math/fsac-fixed_math.ads/.adb` | |
| Core, parameters and control | `src/params/fsac-control-params.ads`, `src/control/` (`fsac-control.ads`, `gain_schedule`, `pitch_rate_damper`) | |
| Core, signal management | `src/signal_mgmt/` (`fsac-signal_mgmt.ads`, `cross_check`, `mid_value_select`, `observer`, `voter`) | |
| Core, modes | `src/modes/fsac-modes.ads/.adb` | |
| Core, consensus | `src/consensus/fsac-consensus.ads/.adb` | New. ADR-001 |
| Core, actuator | `src/actuator/fsac-actuator.ads/.adb` | New. ADR-014 |
| Ada/C bridge | `software/platform_bridge/fsac-platform_ports.ads/.adb` | |
| C drivers | `software/hal_c/include/` (3 headers), `src/mission_gateway/fsac_gw_1553.c`, `src/secure_boot_loader/fsac_secure_boot.c`, `src/sensor_ingest/fsac_sensor_ingest.c` | |
| Tests, Ada core | `software/core_spark/tests/`: `test_core.adb`, `test_signal_mgmt.adb`, `test_consensus.adb`, `test_actuator.adb` | Built with `gnatmake`, outside the project file |
| Tests, bridge | `software/platform_bridge/tests/`: `test_bridge.adb`, `fsac_bridge_tests.gpr`, `fsac_bridge_test_helpers.c` | |
| Tests, integration | `software/integration/tests/`: `test_chain.adb`, `test_gateway_isolation.adb`, `test_consensus_modes.adb`, `test_full_loop.adb`, `fsac_integration_gw_helpers.c`, `fsac_integration_tests.gpr` | New |
| Tests, C | `software/hal_c/tests/`: `test_gw_1553.c`, `test_secure_boot.c`, `test_sensor_ingest.c`, `reference_crc.py` | |
| Campaign | `verification/run_campaign.sh` | New. Edit its expected values together with `verification_campaign.md` |
| Trace tooling | `traceability/trace_check.py`, `traceability/links/*.links` (10 files) | The checker is a review aid, not a qualified tool |
| Repository files | `.gitignore`, `.vscode/settings.json`, `CODEOWNERS`, `Makefile`, `README.md`, `alire.toml` | Not read in this phase |
| Placeholders | `software/hal_c/src/actuator_out`, `bit`, `ccdl` hold only `.gitkeep` | Nothing is built there. The CCDL driver does not exist |

## 3. Data items

| Group | Files |
| :--- | :--- |
| Requirements | `docs/03_requirements/requirements_index.md`; `HLR/HLR_BRG.md`, `HLR_CTL.md`, `HLR_HSI.md`, `HLR_MOD.md`, `HLR_NUM.md`, `HLR_SIG.md`, `HLR_SYS.md`, `HLR_CON.md`, `HLR_ACT.md` |
| Safety and timing | `docs/02_system/FHA.md`, `FDIR_timing_analysis.md` |
| Decisions | `docs/02_system/architecture/adr/`: ADR-001, ADR-007 to ADR-012, ADR-014 |
| Interfaces | `docs/04_interface/ICD_mission_bus.md`, `ICD_ccdl.md` |
| Security | `docs/05_security/PSecAC.md`, `TARA.md`, `security_architecture.md`; `security/signing/secure_boot.md` |
| Certification data | `docs/07_cert_data/`: this file, `compliance_matrix.md`, `verification_campaign.md` |

ADR-014 carries that number because the repository cites ADR-002 to 006 and 013 without having them, and the actuator decision avoided any number that could collide.

## 4. Tools used to build and verify

The tool versions are printed by `verification/run_campaign.sh` in every record. At the time of writing:

| Tool | Version |
| :--- | :--- |
| gcc (Alire, default in the shell) | GNAT-FSF-builds 16.1.0 |
| gcc (MinGW, cross-check of the gateway only) | MinGW-W64 15.2.0 |
| GNATprove | FSF 16.1.0 |
| GPRbuild | 26.0.0 |
| Python | 3.12.10 |
| gnatmake, git | printed by the script; fill in from the first record |

## 5. Hardware configuration items (HCI)

| Item | Value |
| :--- | :--- |
| FPGA bitstream version | **Not assigned.** ADR-007 requires the version to be recorded with the software baseline, but its text names none. No version is named anywhere in the repository |
| FPGA source | None. No RTL exists |
| Root of Trust, LRUs, sensors, actuator, CCDL link | Specified or assumed, not built. No part number is recorded |

## 6. Cited but not in the repository

| Item | Cited by |
| :--- | :--- |
| `ADR-002` to `ADR-006`, `ADR-013` | `HLR_*.md`, `fsac.ads`, `PSecAC.md` |
| `ci/gates.yaml` | `fsac.ads` |
| `ICD_maintenance.md` | `PSecAC.md` |
| `verification/requirements_tests/reference_model.py` | `HLR_CTL.md` note 6 |
| `software/config/memory_map/`, `software/os/bsp` | `PSecAC.md`, `fsac.adc` |
| `tools/codegen/`, `models/control_laws/`, `verification/mil/` | `fsac-control-params.ads` |
| `tests/fsac_tests.gpr` | `fsac_core.gpr` (the Ada tests are built with `gnatmake`) |

ADR-001 and `ICD_ccdl.md` were in this list in revision 1. They now exist.

## 7. Open items

1. Create the `v1` tag after round 3 and record its commit in section 1.
2. Record the `gnatmake` and `git` versions from the first campaign record.
3. Assign and record the bitstream version, or state in ADR-007 that none exists.
4. Decide whether the missing ADRs and files of section 6 should exist.
5. Confirm `traceability/trace_matrix.csv` is in `.gitignore`.

## 8. What this index does not cover

1. File hashes. A path and a commit identify a file here.
2. Problem reports and change requests.
3. Independent review of the baseline.
4. Anything outside the repository.

## 9. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version, from the tracked file list of the first phase |
| 2 | Consensus, actuator and integration items added, with ADR-001, ADR-014, `ICD_ccdl.md`, `HLR_CON.md`, `HLR_ACT.md` and `verification/run_campaign.sh`. The baseline is the `v1` tag, not yet created. ADR-001 and `ICD_ccdl.md` removed from "cited but not in the repository" |