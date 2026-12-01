# FSAC: High-Level Requirements, Platform Bridge (HLR-BRG)

| Item | Value |
| :--- | :--- |
| File | `docs/03_requirements/HLR/HLR_BRG.md` |
| Area | BRG: the only place where the C sensor driver meets the Ada core (`Fsac.Platform_Ports`) |
| Blocks written | `0001 .. 0006` (`fsac-platform_ports.ads`, `test_bridge.adb`) |
| Sources read | `software/platform_bridge/fsac-platform_ports.ads`, `software/platform_bridge/tests/test_bridge.adb` |
| Sources not read | `fsac-platform_ports.adb`, the C test helper that exports `fsac_test_*`, `fsac_bridge_tests.gpr` |
| Status | **Derived from the as-built specification and tests, not written before them.** The statements describe what the contract and tests show. That is useful, but it is not independent of the code (section 1). |

## 1. How these statements were made

The specification and the test file cite `HLR-BRG-0001 .. 0006` as one block ("placeholder IDs"). They also cite `HLR-HSI-0001` and `HLR-HSI-0013`, which are written in `HLR_HSI.md`. Every BRG assignment below was made when this file was written.

1. **The statements follow the contract and the tests, so neither is an independent check of its statement.** The decision table is both the contract and the thing tested.
2. **The body was not read.** The proof covers it, but nothing here says what it does beyond the postcondition.
3. **The C side of the mixed-language test was not read.** B-01, B-02 and B-04 depend on helper functions in C that I have not seen (note 5).
4. **Statement numbering is final once saved** (rule I-1 of the requirements index).

## 2. Where each block came from

| Statement | Source |
| :--- | :--- |
| 0001 | Record `Sensor_Sample`, its representation clause, the `Status_*` constants, "Layout contract with C". Tests B-01, B-02 |
| 0002 | Expression function `Classify` and the "Decision table" comment. Test B-03 |
| 0003 | `To_Rate_Reading` postcondition: Reason, Valid, Driver_Status |
| 0004 | `To_Rate_Reading` postcondition: a rejected sample carries value 0 |
| 0005 | `To_Rate_Reading` postcondition: an accepted value is the C value |
| 0006 | "Two defences, not one": the bridge enforces the Body_Rate range independently of the driver. Tests B-03b to B-03h, B-04c, B-04d |

## 3. Statements

Method vocabulary and states are those of `HLR_CTL.md`. Evidence: GNATprove, 218 checks proved (the handoff says the run includes the bridge); `test_bridge`, 39 passed, 0 failed (owner's machine, `PSecAC.md` section 6.1).

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-BRG-0001` | The Ada sample record shall have the same size (12 bytes), alignment (4) and field offsets (0, 4, 8, 9, 10) as the C sample, and the Ada status constants shall equal the C status codes. | Test, Inspection | Representation clause and `Sensor_Sample'Size use 96`. Checks B-01a to B-01j compare Ada and C through the C compiler; B-02a to B-02g read a C-filled sample field by field. The status constants equal the header's codes by reading; **only OK and the hardware-fault code are exercised against the real driver** (B-04b, B-04f). | partly verified (notes 1, 5, 6) |
| `HLR-BRG-0002` | The classification of a sample shall follow this table, first match wins: (1) reserved not zero, or valid above 1: inconsistent; (2) valid 0 with a nonzero value: inconsistent; (3) valid 0: driver invalid; (4) valid 1 with status not OK: inconsistent; (5) value outside Body_Rate: out of range; (6) otherwise accepted. | Test, Inspection | `Classify` is the table. Checks B-03a to B-03p cover every row and its edges, and two priorities: row 1 over row 3 (B-03o) and row 2 over row 5 (B-03p). **Not tested**: row 4 over row 5 (note 4). | partly verified (notes 1, 4) |
| `HLR-BRG-0003` | The conversion shall return the reason given by the classification, shall mark the reading valid exactly when the reason is Accepted, and shall pass the driver's status through unchanged. | Proof, Test | `To_Rate_Reading` postcondition, first three clauses. Checks B-03a to B-03p, B-04b, B-04d. | verified (notes 1, 2) |
| `HLR-BRG-0004` | A reading that is not valid shall carry the value 0. | Proof, Test | `To_Rate_Reading` postcondition, fourth clause. Checks B-03e, B-03f, B-03g, B-03i, B-03j, B-04b, B-04d (value 0 on rejection). | verified (notes 1, 2) |
| `HLR-BRG-0005` | A valid reading shall carry exactly the value of the C sample, with no change and no loss, and the conversion shall not overflow or leave the Body_Rate range. | Proof, Test | `To_Rate_Reading` postcondition, fifth clause; GNATprove run-time checks of the body (the result field has type Body_Rate). Checks B-03a to B-03d, B-04a, B-04e. | verified (notes 1, 2) |
| `HLR-BRG-0006` | The bridge shall reject a sample whose value lies outside Body_Rate (plus or minus 8.0 rad/s, raw 524_288), even when the driver accepted it, and shall leave the driver's status unchanged in that case. | Test | Checks B-03b, B-03c (edges accepted), B-03e to B-03h (one beyond each edge and the extremes rejected), B-04c and B-04d (the real driver accepts 600_000, the bridge rejects it, status stays OK). The helper configures the driver with the widest legal range (note 3). | verified (notes 1, 3) |

## 4. Notes

**Note 1: what "verified" means here.** The contract was proved and the check passed in the run recorded in `PSecAC.md` section 6.1. It does not mean the statement is the right requirement.

**Note 2: the postcondition is not independent of the body's decision table.** `Classify` is an expression function used both as the specification and inside the postcondition. The proof shows the body obeys it. It does not show the table is the right one; the tests at B-03 give the table's rows an independent example each.

**Note 3: B-04 depends on a helper configuration.** The comment above `Test_End_To_End` says the C helper configures the driver with the widest legal range. That is what lets 600_000 reach the bridge. The helper was not read, so the comment is the only evidence for it. This also bears on finding F-HSI-1: the plus or minus 8 rad/s premise holds in the end-to-end path because of this bridge, not because of the driver.

**Note 4: row 4 over row 5.** Group B-03 never tries a sample with valid 1, an error status and an out-of-range value. If rows 4 and 5 were swapped in the body, no check here would fail. Finding F-BRG-1.

**Note 5: the C side of the mixed-language test.** The checks B-01, B-02 and B-04 call helpers (`fsac_test_sizeof_sample`, `fsac_test_fill`, `fsac_test_pipeline` and others) that live in a C file not read. A helper that returned the Ada values back would make B-01 pass for the wrong reason; that cannot be excluded without reading it.

**Note 6: status codes.** Only codes 0 and 5 travel through the real driver in a test (B-04b, B-04f). Codes 1 to 4 and 6 to 9 are compared with the C header by reading only. Finding F-BRG-3.

**Note 7: the bridge covers one measurement.** `To_Rate_Reading` converts a Body_Rate. The C driver handles six measurements (three rates, load factor, angle of attack, dynamic pressure). Statements here say nothing about the other three types. Finding F-BRG-2.

## 5. Obligations with no statement yet

| Obligation | Where it comes from | Evidence today |
| :--- | :--- | :--- |
| Bridge functions for Nz, alpha and qbar | Note 7 | None exist |
| The call sites establish the Valid and Reserved rules before calling | Specification, "Two defences" | Not built (P1 and P2 partitions) |
| The C and Ada sides use the same build flags and ABI on the target | "Layout contract with C" | Host only; no target |

## 6. Findings

| ID | Finding | Suggested action |
| :-: | :--- | :--- |
| F-BRG-1 | Row 4 over row 5 has no test (note 4). | Add one check: valid 1, error status, value above the range, expect Inconsistent_Sample |
| F-BRG-2 | Only a rate bridge exists (note 7). | Decide whether V1 needs the others |
| F-BRG-3 | Eight of ten status constants are never compared with the real driver (note 6). | Add a loop over codes in the C helper, or accept reading as evidence |
| F-BRG-4 | The specification says the C scale function is exposed so tests can compare it with `Mul_Q`. `test_bridge.adb` has no such comparison. This settles F-HSI-3 of `HLR_HSI.md`: the comparison is in neither file I have read. | Add it, or reword the header of `fsac_hsi_sensor.h` |

## 7. What this document does not cover

1. **The body and the C helper.** Neither was read.
2. **Timing and target behaviour.** Host tests only.
3. **Whether Body_Rate plus or minus 8.0 is the right limit.** It is a placeholder (`HLR_NUM.md`, note 6).
4. **Independent review.** None.

## 8. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version: statements 0001 to 0006, derived from `fsac-platform_ports.ads` and `test_bridge.adb`. |