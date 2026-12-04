# FSAC: High-Level Requirements, Sensor Interface (HLR-HSI)

| Item | Value |
| :--- | :--- |
| File | `docs/03_requirements/HLR/HLR_HSI.md` |
| Area | HSI: the sensor acquisition driver at the border between the I/O FPGA and the SPARK core (partition P1) |
| Blocks written | `0001 .. 0013` (`fsac_hsi_sensor.h`, `test_sensor_ingest.c`, `test_bridge.adb`). `0012` and `0013` are the rules of ADR-008 and ADR-007 |
| Sources read | `software/hal_c/include/fsac_hsi_sensor.h`, `software/hal_c/tests/test_sensor_ingest.c`, `software/platform_bridge/tests/test_bridge.adb` |
| Sources not read | `fsac_sensor_ingest.c` (the body), `reference_crc.py`, `fsac-platform_ports.ads` and its body, the C helpers called by `test_bridge.adb` (`fsac_test_pipeline` and the others), `software/hal_c/misra/README.md`, the two ADRs |
| Status | **Derived from the as-built header and tests, not written before them.** The statements describe what the contract and the tests show. That is useful, but it is not independent of the code (section 1). |

## 1. How these statements were made

The header and the test file cite `HLR-HSI-0001 .. 0012` as one block ("placeholder IDs"). The only link between a group of tests and a range of IDs is the group list in the header of `test_sensor_ingest.c` (L to 0001, I to 0002, S to 0003, C to 0004, R and O to 0005, P to 0006 .. 0010, N to 0012). I kept that mapping. Where it was silent I assigned the ID myself (section 2). `test_bridge.adb` cites `HLR-HSI-0001` and `HLR-HSI-0013` by number, and both citations fit the statements below.

Four consequences a reviewer should know:

1. **The statements follow the header and the tests, so neither is an independent check of its statement.** A test shows that the driver gives the expected result for the inputs chosen. Whether the statement is the right requirement is a review question, and it has not been reviewed.
2. **The body was not read.** Nothing here says what it does beyond what the header promises and the tests show.
3. **There is no proof in this area.** The driver is C. The evidence is tests, the `_Static_assert` lines, and reading. The label "tested" never means "proved".
4. **Statement numbering is final once saved** (rule I-1 of the requirements index).

## 2. Where each block came from

| Statement | Source |
| :--- | :--- |
| 0001 | Header: mailbox and sample layouts, the `_Static_assert` lines, the Q16 and physical-limit constants. Test group L. Ada side: `test_bridge.adb`, group B-01 |
| 0002 | Header: "Consistency required", `fsac_sensor_init`. Test group I |
| 0003 | Header: the scaling formula, rule R6, `fsac_sensor_scale`. Test group S |
| 0004 | Header: the CRC layout note, `fsac_sensor_crc16`. Test group C and R-11 |
| 0005 | Header: "Order of checks" 1 to 8. Test groups R (R-10 .. R-55) and O |
| 0006 | Policy P1 (sequence baseline), test group P, checks P1-01 .. P1-05 |
| 0007 | Step baseline is the last valid value (R-52, R-53). **My assignment**, see note 6 |
| 0008 | Policy P3 (re-arm), test group P, checks P3-01 .. P3-08 |
| 0009 | Policy P4 and rule R7 (the output rule). Test group N and the `expect` helper. End to end: B-04 |
| 0010 | Policy P5 (saturating counters), test group P, checks P5-01 .. P5-06 |
| 0011 | Rule R5 (volatile mailbox, one copy) and the handoff's mapping of the mailbox as device memory |
| 0012 | Rule R4 and ADR-008 (NULL checks at the public boundary). Test group N and the NULL checks in groups I, S, C |
| 0013 | The `hw_flags` comment and ADR-007 (fail closed). Checks R-20 .. R-24. End to end: B-04b, B-04f |

## 3. Statements

Method vocabulary is that of the requirements index (rule I-4). Evidence for "tested": `test_sensor_ingest` 154 passed, 0 failed, after the ADR-007 and ADR-008 edits, and `test_bridge` 39 passed, 0 failed (owner's machine, `PSecAC.md` section 6.1 and the handoff). The test labels (`R-40`, `P3-04`, `B-04f` and so on) are the check names in the files. States are those of `HLR_CTL.md`.

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-HSI-0001` | The mailbox shall be 20 bytes and the output sample 12 bytes, with the field order, sizes and offsets declared in `fsac_hsi_sensor.h`, matching the Ada mirror in `Fsac.Platform_Ports`. The Q16 constants and the four physical limits of the header shall equal the constants of `fsac-types.ads`. | Test, Inspection | `_Static_assert` on both sizes. Checks L-01 to L-16 (sizes, every offset, 18 sensors, the two flag masks). **Sample, Ada against C:** B-01a to B-01j (Ada size 96 bits and alignment 4, C `sizeof` 12 and alignment 4, each of the five Ada offsets equal to the C offset, offsets 0, 4, 8, 9 and 10). The four limits (524_288, 65_536, 1_048_576, 8_388_608) equal 8, 1, 16 and 128 times 65_536, which I checked by reading both files. **Not tested:** the 20-byte mailbox against any Ada declaration (`test_bridge.adb` has no mailbox check), and the limits against the Ada constants (B-03b and B-03c use the literal 524_288, not `Body_Rate_Max_Raw`) (notes 7, 10). | partly verified (notes 1, 7, 10) |
| `HLR-HSI-0002` | The initialisation shall accept a configuration only if its scale is positive, its minimum is below its maximum, both lie inside the symmetric Q16 range, and its maximum step is positive. On any error it shall leave the state cleared. | Test | Checks I-01 to I-12. I-03 shows the state is cleared on a NULL configuration. I-12 shows the widest legal range is accepted. | verified (notes 1, 8) |
| `HLR-HSI-0003` | The scaling shall compute (counts minus offset) times scale in 64 bits, divide by 65_536 with truncation toward zero, and saturate to the symmetric Q16 range, as `Mul_Q` does. A NULL configuration shall give 0. | Test | Checks S-01 to S-11 (zero, both signs, truncation, both saturations, NULL). The header says the function is exposed so tests can compare it with the Ada `Mul_Q`; **no such comparison is in `test_sensor_ingest.c` or in `test_bridge.adb`** (note 5, F-HSI-3). | partly verified (notes 1, 5) |
| `HLR-HSI-0004` | The CRC shall be CRC-16/CCITT-FALSE over seq_begin, counts, timestamp_us and hw_flags, each little endian, in that order. A snapshot whose CRC differs shall be rejected as ERR_CRC. The crc16 and seq_end fields shall not be covered. | Test | Checks CRC-1a to CRC-1d (known answers from `reference_crc.py`, an independent model that I did not read), CRC-2a to CRC-2d (a different, table-driven implementation), CRC-3, CRC-4 (all 112 single-bit flips detected), CRC-5, and R-11. | verified (notes 1, 8) |
| `HLR-HSI-0005` | A read shall apply these checks in this order and report the first failure: arguments, configuration, torn mailbox, CRC, hardware flags, sequence (stale or jump), plausible range, step. A sequence jump above 4 lost samples, or a backwards sequence, shall be ERR_SEQ. The range and step limits shall be inclusive. | Test | Boundary checks R-10, R-11, R-20 to R-24, R-30 to R-36, R-40 to R-44, R-50 to R-55. Order checks O-01 to O-07. **Not tested**: arguments before configuration (check 1 against 2) (note 4). | partly verified (notes 1, 4) |
| `HLR-HSI-0006` | A fresh, intact snapshot (not torn, CRC good) shall move the sequence baseline even if a later check rejects it. A torn or corrupt snapshot shall not move it. | Test | Checks P1-01 to P1-05, and R-34 (the sample after a jump rejoins). | verified (notes 1, 6) |
| `HLR-HSI-0007` | The step check shall compare a sample with the last valid value, never with a rejected one. | Test | Checks R-52, R-53, R-55. **Assigned by me** (note 6). | verified (notes 1, 6) |
| `HLR-HSI-0008` | After 8 consecutive invalid frames the step check shall be dropped and the sensor may rejoin; the range check shall never be dropped; the first sample ever has no step check; a valid sample clears the invalid run. | Test | Checks P3-01 to P3-08. | verified (note 1) |
| `HLR-HSI-0009` | On every call, including errors, the sample shall be written. If the status is not OK, valid shall be 0 and value shall be 0. The reserved field shall be 0. The frame shall be recorded, also on a NULL error. | Test | The `expect` helper checks status, valid, value and reserved in every test that uses it. Checks N-02, N-03, N-04, N-05, N-07. End to end through the real driver: B-04b (a hardware-flag rejection arrives in Ada with value 0 and status `Status_Err_HW`). **A NULL output pointer cannot be written**; N-01 checks only the return code. The Ada side rejects a sample that breaks this rule (B-03j: invalid with a nonzero value is `Inconsistent_Sample`). | verified (notes 1, 2) |
| `HLR-HSI-0010` | The invalid-run counter and the fault total shall saturate at the maximum and never wrap. A valid sample after saturation shall be accepted, shall clear the run, and shall keep the total. | Test | Checks P5-01 to P5-06. | verified (note 1) |
| `HLR-HSI-0011` | The driver shall copy the mailbox once into a local snapshot and check the snapshot, never the live registers. The mailbox shall be mapped as device memory. | Inspection, Review | The parameter is declared `const volatile` in the header. **No test can show a single copy** (the test mailbox is plain RAM), and the body was not read. The device-memory mapping belongs to the BSP and the memory map, which do not exist. | stated (notes 3, 9) |
| `HLR-HSI-0012` | Every pointer argument of a public function shall be checked for NULL at the boundary, and the failure shall be reported, never ignored. | Test | Checks I-01, I-02, S-11, CRC-3, N-01 to N-06. ADR-008. | verified (notes 1, 2) |
| `HLR-HSI-0013` | A sample shall be accepted only when hw_flags is zero. Any set bit, including a bit the software does not define, shall give ERR_HW. | Test | Checks R-20 to R-24 (defined bits, bit 4, bit 15, all bits, no bit). L-15 and L-16 check the mask values. ADR-007. **End to end, real C driver into the Ada bridge:** B-04b (flag 0x0001) and B-04f (unknown flag bit 0x8000): both arrive in Ada as `Driver_Invalid` with `Status_Err_HW` and value 0. | verified (notes 1, 11) |

## 4. Notes

**Note 1: what "tested" means here.** The check passed in `test_sensor_ingest` in the run recorded in `PSecAC.md` section 6.1 (154 passed, 0 failed), or in `test_bridge` (39 passed, 0 failed; reading the file gives 10 + 7 + 16 + 6 = 39 checks, which matches). The compiler and its version for those runs are not recorded in what I read. It does not mean the statement is the right requirement or that the body is correct beyond the inputs chosen.

**Note 2: N-01 and the output.** With a NULL output pointer the driver has nowhere to write. N-01 therefore checks only the return code.

**Note 3: what a test of the driver cannot show.** The tests drive a RAM structure through `fsac_sensor_read`. A body that read the mailbox twice would pass every check here, because the fake mailbox does not change between reads. Statement 0011 therefore rests on inspection of the body, which has not been recorded.

**Note 4: the order group is partial.** Group O checks six adjacent pairs of checks 2 to 7 plus the step. It does not check that a NULL argument beats a bad configuration, and it does not exercise ERR_SEQ against ERR_STALE (both are check 6).

**Note 5: scaling against the Ada rule.** Requirement R6 of the header says C and Ada agree to the last bit. The expected values of group S are hand-derived, not taken from the Ada `Mul_Q`. `test_bridge.adb` was read in this revision and holds no such comparison. The pipeline checks B-04a, B-04e and B-04c return a value equal to the counts (1_000, -1_000, 600_000), which suggests the helper configures a scale of 1.0 and offset 0. That is an inference: the helper was not read. It would exercise only the identity scale, so it is not evidence for the formula.

**Note 6: the ID of policy P2.** The header of the test file says groups P cover policies P1 to P5 and maps them to 0006 .. 0010. The comments I read name P1, P3, P4 and P5 only. I assigned 0007 to the step baseline because checks R-52 and R-53 are the nearest candidate. If the body or the compliance record numbers P2 differently, this ID must be withdrawn and replaced (rule I-1).

**Note 7: the Ada side.** `fsac-platform_ports.ads` was not read. `test_bridge.adb` shows that the Ada type `Sensor_Sample` has five fields (Value, Frame, Status, Valid, Reserved), a size of 96 bits and an alignment of 4, and that every offset agrees with the C struct. The agreement for the 20-byte mailbox is stated in comments of the header and tested by nothing on the Ada side.

**Note 8: the specification of the range.** Initialisation accepts any configuration inside the symmetric Q16 range (I-12). It does not require the range to lie inside the physical limit of the measurement (finding F-HSI-1).

**Note 9: coverage and timing.** The test file expects 100 percent line and branch coverage (72 of 72 outcomes). No measurement is recorded in what I read. The 10 microsecond target per read, and the 250 microsecond budget for 18 sensors, are not measured.

**Note 10: what group B-01 covers.** It compares the **output sample** only. It compares Ada against C by asking the C compiler for `sizeof`, `alignof` and offsets through imported helpers. It shows the two layouts agree at the moment of the test. It does not compare the field types (a `Value` that is 32 bits signed on both sides is assumed from the sizes and the B-02 round trip, which fills a sample in C and reads it in Ada, including `Integer_32'First`).

**Note 11: the end-to-end group.** B-04 runs a fake mailbox through the real C driver and into the Ada bridge, in one process, with a C helper that configures the driver. The helper was not read. B-04 uses six frames with consecutive sequence numbers (1 to 5, 2 appearing as a rejected frame). It does not exercise a CRC error, a torn mailbox, a sequence jump or a step error end to end. Those are tested only in C.

## 5. Obligations with no statement yet

| Obligation | Where it comes from | Evidence today |
| :--- | :--- | :--- |
| One read takes about 10 microseconds, 18 reads fit in window W1 (250 microseconds) | Header, "Timing budget" | Not measured (`FHA.md`, FHA-OI-4) |
| The FPGA bitstream version is recorded with the software baseline | ADR-007 (per the handoff) | `configuration_index.md` does not exist |
| The FPGA writes seq_begin first and seq_end last, and the CRC field as described | Header, "FPGA mailbox layout" | An FPGA (DO-254) matter; no RTL |
| No loop depends on data, no recursion | Rules R3 and R4 of the header | Body not read; no tool check |
| Every sensor of a measurement has its own state and its own configuration | Header, "Usage" | Caller's matter (P1 partition), not built |
| The measurement stays inside +-8 rad/s when it reaches the core | Header of `fsac_hsi_sensor.h` (credited to the driver) | Holds end to end only because the Ada bridge rejects the value (B-04c, B-04d, F-HSI-1). The bridge statement is in `HLR_BRG.md` |

## 6. Findings in the header and tests

| ID | Finding | Suggested action |
| :-: | :--- | :--- |
| F-HSI-1 | **Confirmed by test.** The header says the driver makes true the premise that Body_Rate is within +-8 rad/s. B-04c shows the real driver accepts 600_000 (about 9.2 rad/s) with `Valid = 1`, because the helper uses the widest legal range. B-04d shows the Ada bridge rejects it as `Out_Of_Range` with the driver status still OK. So the limit is enforced by the bridge, not by the driver. `FSAC_RATE_MAX_RAW` is not used by any check I read in C. | Reword the header: the driver checks the configured range, the bridge enforces the physical limit. Or add a per-measurement limit check to the configuration test. |
| F-HSI-2 | The header and the test file cite `HLR-HSI-0001 .. 0012`. The statement for ADR-007 is `0013`. `test_bridge.adb` already cites 0013. | Change the range to `0001 .. 0013` in both C comments |
| F-HSI-3 | **Settled: the comparison does not exist.** The header says `fsac_sensor_scale` is exposed so the tests can compare it with the Ada `Mul_Q`. Neither `test_sensor_ingest.c` nor `test_bridge.adb` does it (note 5). | Either add a check that feeds the same counts, offset and scale to the C function and to `Mul_Q` and compares the results, or reword the header and mark rule R6 as unverified |
| F-HSI-4 | No test or tool shows rule R5 (single copy of the volatile mailbox). | Record an inspection of the body, or add a test mailbox that changes on each read |
| F-HSI-5 | The ID of policy P2 is not identified (note 6). | Confirm against the body's comments |
| F-HSI-6 | Check 1 against check 2 (NULL against configuration) has no order test (note 4). | Add one check to group O |
| F-HSI-7 | `test_bridge.adb` compares the 12-byte sample only. The 20-byte mailbox has no Ada declaration check, and the four physical limits are not compared with the constants of `fsac-types.ads` (B-03b, B-03c use literals). Statement 0001 says both. | Read `fsac-platform_ports.ads`. If a mailbox mirror exists, add a layout check. Compare the limits through the constant `Body_Rate_Max_Raw`. |
| F-HSI-8 | End to end, only hardware-flag faults and the range case are exercised (note 11). Whether the Ada bridge treats a CRC, sequence or step error as `Driver_Invalid` with the right status is tested in C only up to the status code. | Add end-to-end cases for ERR_CRC, ERR_SEQ and ERR_STEP if the helper can inject them. |
| F-HSI-9 | The end-to-end tests depend on helpers (`fsac_test_pipeline`, `fsac_test_fill`, `fsac_test_reset`, `fsac_test_offset`) that I did not read, and on `fsac_bridge_tests.gpr`. The saved project folder was not listed. | Paste the helper source so the configuration used by B-04 is on record. |

## 7. What this document does not cover

1. **The body of the driver, and the body and specification of the Ada side of the interface.** None was read.
2. **Timing and coverage.** Neither is measured (note 9).
3. **Whether the limits, the sequence-jump bound (4), the re-arm count (8) and the step limits are right.** All are placeholders or chosen values, not derived from the sensors.
4. **The FPGA and the real mailbox.** The tests use a fake in RAM.
5. **MISRA compliance.** No tool was run.
6. **Independent review.** None.

## 8. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version: statements 0001 to 0013, derived from `fsac_hsi_sensor.h` and `test_sensor_ingest.c`. |
| 2 | `test_bridge.adb` read. Statement 0001 gained the Ada-against-C evidence for the sample (B-01) and the list of what is still untested. 0009 and 0013 gained end-to-end evidence (B-04b, B-04f). F-HSI-1 confirmed by B-04c and B-04d. F-HSI-3 settled (no comparison exists). Notes 5 and 7 rewritten, notes 10 and 11 added, findings F-HSI-7 to F-HSI-9 added, section 5 gained the +-8 rad/s obligation. No statement changed meaning. |