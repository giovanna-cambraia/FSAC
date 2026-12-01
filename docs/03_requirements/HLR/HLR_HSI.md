# FSAC: High-Level Requirements, Sensor Interface (HLR-HSI)

| Item | Value |
| :--- | :--- |
| File | `docs/03_requirements/HLR/HLR_HSI.md` |
| Area | HSI: the sensor acquisition driver at the border between the I/O FPGA and the SPARK core (partition P1) |
| Blocks written | `0001 .. 0013` (`fsac_hsi_sensor.h`, `test_sensor_ingest.c`). `0012` and `0013` are the rules of ADR-008 and ADR-007 |
| Sources read | `software/hal_c/include/fsac_hsi_sensor.h`, `software/hal_c/tests/test_sensor_ingest.c` |
| Sources not read | `fsac_sensor_ingest.c` (the body), `reference_crc.py`, `fsac-platform_ports.ads`, `test_bridge.adb`, `software/hal_c/misra/README.md`, the two ADRs |
| Status | **Derived from the as-built header and tests, not written before them.** The statements describe what the contract and the tests show. That is useful, but it is not independent of the code (section 1). |

## 1. How these statements were made

The header and the test file cite `HLR-HSI-0001 .. 0012` as one block ("placeholder IDs"). The only link between a group of tests and a range of IDs is the group list in the header of `test_sensor_ingest.c` (L to 0001, I to 0002, S to 0003, C to 0004, R and O to 0005, P to 0006 .. 0010, N to 0012). I kept that mapping. Where it was silent I assigned the ID myself (section 2).

Four consequences a reviewer should know:

1. **The statements follow the header and the tests, so neither is an independent check of its statement.** A test shows that the driver gives the expected result for the inputs chosen. Whether the statement is the right requirement is a review question, and it has not been reviewed.
2. **The body was not read.** Nothing here says what it does beyond what the header promises and the tests show.
3. **There is no proof in this area.** The driver is C. The evidence is tests, the `_Static_assert` lines, and reading. The label "tested" never means "proved".
4. **Statement numbering is final once saved** (rule I-1 of the requirements index).

## 2. Where each block came from

| Statement | Source |
| :--- | :--- |
| 0001 | Header: mailbox and sample layouts, the `_Static_assert` lines, the Q16 and physical-limit constants. Test group L |
| 0002 | Header: "Consistency required", `fsac_sensor_init`. Test group I |
| 0003 | Header: the scaling formula, rule R6, `fsac_sensor_scale`. Test group S |
| 0004 | Header: the CRC layout note, `fsac_sensor_crc16`. Test group C and R-11 |
| 0005 | Header: "Order of checks" 1 to 8. Test groups R (R-10 .. R-55) and O |
| 0006 | Policy P1 (sequence baseline), test group P, checks P1-01 .. P1-05 |
| 0007 | Step baseline is the last valid value (R-52, R-53). **My assignment**, see note 6 |
| 0008 | Policy P3 (re-arm), test group P, checks P3-01 .. P3-08 |
| 0009 | Policy P4 and rule R7 (the output rule). Test group N and the `expect` helper |
| 0010 | Policy P5 (saturating counters), test group P, checks P5-01 .. P5-06 |
| 0011 | Rule R5 (volatile mailbox, one copy) and the handoff's mapping of the mailbox as device memory |
| 0012 | Rule R4 and ADR-008 (NULL checks at the public boundary). Test group N and the NULL checks in groups I, S, C |
| 0013 | The `hw_flags` comment and ADR-007 (fail closed). Checks R-20 .. R-24 |

## 3. Statements

Method vocabulary is that of the requirements index (rule I-4). Evidence for "tested": `test_sensor_ingest` 154 passed, 0 failed, after the ADR-007 and ADR-008 edits (owner's machine, `PSecAC.md` section 6.1). The test labels (`R-40`, `P3-04` and so on) are the check names in the file. States are those of `HLR_CTL.md`.

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-HSI-0001` | The mailbox shall be 20 bytes and the output sample 12 bytes, with the field order, sizes and offsets declared in `fsac_hsi_sensor.h`, matching the Ada mirror in `Fsac.Platform_Ports`. The Q16 constants and the four physical limits of the header shall equal the constants of `fsac-types.ads`. | Test, Inspection | `_Static_assert` on both sizes. Checks L-01 to L-16 (sizes, every offset, 18 sensors, the two flag masks). The limits (524_288, 65_536, 1_048_576, 8_388_608) equal 8, 1, 16 and 128 times 65_536, which I checked by reading both files. **No test compares them with the Ada side**, and the Ada mirror was not read (note 7). | partly verified (notes 1, 7) |
| `HLR-HSI-0002` | The initialisation shall accept a configuration only if its scale is positive, its minimum is below its maximum, both lie inside the symmetric Q16 range, and its maximum step is positive. On any error it shall leave the state cleared. | Test | Checks I-01 to I-12. I-03 shows the state is cleared on a NULL configuration. I-12 shows the widest legal range is accepted. | verified (notes 1, 8) |
| `HLR-HSI-0003` | The scaling shall compute (counts minus offset) times scale in 64 bits, divide by 65_536 with truncation toward zero, and saturate to the symmetric Q16 range, as `Mul_Q` does. A NULL configuration shall give 0. | Test | Checks S-01 to S-11 (zero, both signs, truncation, both saturations, NULL). The header says the function is exposed so tests can compare it with the Ada `Mul_Q`; **no such comparison is in this file** (note 5). | partly verified (notes 1, 5) |
| `HLR-HSI-0004` | The CRC shall be CRC-16/CCITT-FALSE over seq_begin, counts, timestamp_us and hw_flags, each little endian, in that order. A snapshot whose CRC differs shall be rejected as ERR_CRC. The crc16 and seq_end fields shall not be covered. | Test | Checks CRC-1a to CRC-1d (known answers from `reference_crc.py`, an independent model that I did not read), CRC-2a to CRC-2d (a different, table-driven implementation), CRC-3, CRC-4 (all 112 single-bit flips detected), CRC-5, and R-11. | verified (notes 1, 8) |
| `HLR-HSI-0005` | A read shall apply these checks in this order and report the first failure: arguments, configuration, torn mailbox, CRC, hardware flags, sequence (stale or jump), plausible range, step. A sequence jump above 4 lost samples, or a backwards sequence, shall be ERR_SEQ. The range and step limits shall be inclusive. | Test | Boundary checks R-10, R-11, R-20 to R-24, R-30 to R-36, R-40 to R-44, R-50 to R-55. Order checks O-01 to O-07. **Not tested**: arguments before configuration (check 1 against 2) (note 4). | partly verified (notes 1, 4) |
| `HLR-HSI-0006` | A fresh, intact snapshot (not torn, CRC good) shall move the sequence baseline even if a later check rejects it. A torn or corrupt snapshot shall not move it. | Test | Checks P1-01 to P1-05, and R-34 (the sample after a jump rejoins). | verified (notes 1, 6) |
| `HLR-HSI-0007` | The step check shall compare a sample with the last valid value, never with a rejected one. | Test | Checks R-52, R-53, R-55. **Assigned by me** (note 6). | verified (notes 1, 6) |
| `HLR-HSI-0008` | After 8 consecutive invalid frames the step check shall be dropped and the sensor may rejoin; the range check shall never be dropped; the first sample ever has no step check; a valid sample clears the invalid run. | Test | Checks P3-01 to P3-08. | verified (note 1) |
| `HLR-HSI-0009` | On every call, including errors, the sample shall be written. If the status is not OK, valid shall be 0 and value shall be 0. The reserved field shall be 0. The frame shall be recorded, also on a NULL error. | Test | The `expect` helper checks status, valid, value and reserved in every test that uses it. Checks N-02, N-03, N-04, N-05, N-07. **A NULL output pointer cannot be written**; N-01 checks only the return code. | verified (notes 1, 2) |
| `HLR-HSI-0010` | The invalid-run counter and the fault total shall saturate at the maximum and never wrap. A valid sample after saturation shall be accepted, shall clear the run, and shall keep the total. | Test | Checks P5-01 to P5-06. | verified (note 1) |
| `HLR-HSI-0011` | The driver shall copy the mailbox once into a local snapshot and check the snapshot, never the live registers. The mailbox shall be mapped as device memory. | Inspection, Review | The parameter is declared `const volatile` in the header. **No test can show a single copy** (the test mailbox is plain RAM), and the body was not read. The device-memory mapping belongs to the BSP and the memory map, which do not exist. | stated (notes 3, 9) |
| `HLR-HSI-0012` | Every pointer argument of a public function shall be checked for NULL at the boundary, and the failure shall be reported, never ignored. | Test | Checks I-01, I-02, S-11, CRC-3, N-01 to N-06. ADR-008. | verified (notes 1, 2) |
| `HLR-HSI-0013` | A sample shall be accepted only when hw_flags is zero. Any set bit, including a bit the software does not define, shall give ERR_HW. | Test | Checks R-20 to R-24 (defined bits, bit 4, bit 15, all bits, no bit). L-15 and L-16 check the mask values. ADR-007. | verified (note 1) |

## 4. Notes

**Note 1: what "tested" means here.** The check passed in `test_sensor_ingest` in the run recorded in `PSecAC.md` section 6.1 (154 passed, 0 failed). The compiler and its version for that run are not recorded in what I read. It does not mean the statement is the right requirement or that the body is correct beyond the inputs chosen.

**Note 2: N-01 and the output.** With a NULL output pointer the driver has nowhere to write. N-01 therefore checks only the return code.

**Note 3: what a test of the driver cannot show.** The tests drive a RAM structure through `fsac_sensor_read`. A body that read the mailbox twice would pass every check here, because the fake mailbox does not change between reads. Statement 0011 therefore rests on inspection of the body, which has not been recorded.

**Note 4: the order group is partial.** Group O checks six adjacent pairs of checks 2 to 7 plus the step. It does not check that a NULL argument beats a bad configuration, and it does not exercise ERR_SEQ against ERR_STALE (both are check 6).

**Note 5: scaling against the Ada rule.** Requirement R6 of the header says C and Ada agree to the last bit. The expected values of group S are hand-derived, not taken from the Ada `Mul_Q`. A comparison may exist in `test_bridge.adb` (not read).

**Note 6: the ID of policy P2.** The header of the test file says groups P cover policies P1 to P5 and maps them to 0006 .. 0010. The comments I read name P1, P3, P4 and P5 only. I assigned 0007 to the step baseline because checks R-52 and R-53 are the nearest candidate. If the body or the compliance record numbers P2 differently, this ID must be withdrawn and replaced (rule I-1).

**Note 7: the Ada side was not read.** The size, offset and constant agreement with `Fsac.Platform_Ports` is stated in comments of the header. This file confirms only the C side and the constants by reading.

**Note 8: the specification of the range.** Initialisation accepts any configuration inside the symmetric Q16 range (I-12). It does not require the range to lie inside the physical limit of the measurement (finding F-HSI-1).

**Note 9: coverage and timing.** The test file expects 100 percent line and branch coverage (72 of 72 outcomes). No measurement is recorded in what I read. The 10 microsecond target per read, and the 250 microsecond budget for 18 sensors, are not measured.

## 5. Obligations with no statement yet

| Obligation | Where it comes from | Evidence today |
| :--- | :--- | :--- |
| One read takes about 10 microseconds, 18 reads fit in window W1 (250 microseconds) | Header, "Timing budget" | Not measured (`FHA.md`, FHA-OI-4) |
| The FPGA bitstream version is recorded with the software baseline | ADR-007 (per the handoff) | `configuration_index.md` does not exist |
| The FPGA writes seq_begin first and seq_end last, and the CRC field as described | Header, "FPGA mailbox layout" | An FPGA (DO-254) matter; no RTL |
| No loop depends on data, no recursion | Rules R3 and R4 of the header | Body not read; no tool check |
| Every sensor of a measurement has its own state and its own configuration | Header, "Usage" | Caller's matter (P1 partition), not built |

## 6. Findings in the header and tests

| ID | Finding | Suggested action |
| :-: | :--- | :--- |
| F-HSI-1 | The header says the driver makes true the premise that Body_Rate is within +-8 rad/s. It does so only if the caller's configuration sets `min_valid` and `max_valid` inside +-8. `fsac_sensor_init` accepts the widest range (I-12), and `FSAC_RATE_MAX_RAW` is not used by any check I read. | Add a per-measurement limit check to the configuration test, or reword the header so the premise is the caller's |
| F-HSI-2 | The header and the test file cite `HLR-HSI-0001 .. 0012`. The statement for ADR-007 is `0013`. | Change the range to `0001 .. 0013` in both comments |
| F-HSI-3 | The header says `fsac_sensor_scale` is exposed so the tests can compare it with the Ada `Mul_Q`. No such comparison is in this file (note 5). | Find it in `test_bridge.adb`, or add it |
| F-HSI-4 | No test or tool shows rule R5 (single copy of the volatile mailbox). | Record an inspection of the body, or add a test mailbox that changes on each read |
| F-HSI-5 | The ID of policy P2 is not identified (note 6). | Confirm against the body's comments |
| F-HSI-6 | Check 1 against check 2 (NULL against configuration) has no order test (note 4). | Add one check to group O |

## 7. What this document does not cover

1. **The body of the driver, and the Ada side of the interface.** Neither was read.
2. **Timing and coverage.** Neither is measured (note 9).
3. **Whether the limits, the sequence-jump bound (4), the re-arm count (8) and the step limits are right.** All are placeholders or chosen values, not derived from the sensors.
4. **The FPGA and the real mailbox.** The tests use a fake in RAM.
5. **MISRA compliance.** No tool was run.
6. **Independent review.** None.

## 8. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version: statements 0001 to 0013, derived from `fsac_hsi_sensor.h` and `test_sensor_ingest.c`. |