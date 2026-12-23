# FSAC: High-Level Requirements, Numeric Kernel (HLR-NUM)

| Item | Value |
| :--- | :--- |
| File | `docs/03_requirements/HLR/HLR_NUM.md` |
| Area | NUM: the Q16.16 types and the numeric kernel of the SPARK core |
| Blocks written | `0001 .. 0006` (`fsac-types.ads`), `0010 .. 0018` (`fsac-fixed_math.ads`). `0007 .. 0009` are cited nowhere and are not assigned |
| Sources read | `software/core_spark/src/types/fsac-types.ads`, `software/core_spark/src/math/fsac-fixed_math.ads`, and group N of `software/core_spark/tests/test_core.adb` |
| Sources not read | The body (`fsac-fixed_math.adb`), `fsac.ads` |
| Status | **Derived from the as-built specifications and tests, not written before them.** The statements describe what the declarations, contracts and tests show. That is useful, but it is not independent of the code (section 1). |

## 1. How these statements were made

Both specifications cite their range as one block ("placeholder IDs") and tie no ID to a declaration or a function. Every assignment below was made when this file was written, so any assignment is consistent with the code.

Four consequences a reviewer should know:

1. **The statements follow the declarations, contracts and tests, so none of them is an independent check of its statement.** A proof shows the body keeps its postcondition. A test shows a number. Whether the statement is the right requirement is a review question, and it has not been reviewed.
2. **The body of `Fixed_Math` was not read.** Nothing here says what it does beyond what its specification and the tests show.
3. **The expected values in group N are hand-derived** (note 4).
4. **Statement numbering is final once saved** (rule I-1 of the requirements index).

## 2. Where each block came from

| Statement | Source |
| :--- | :--- |
| 0001 | `fsac-types.ads`: type `Q16`, `Q16_One_Raw`, the header "Number representation" |
| 0002 | `fsac-types.ads`: the range of `Q16` and the header "Why the range is symmetric" |
| 0003 | `fsac-types.ads`: type `Wide` and the first compile-time check |
| 0004 | `fsac-types.ads`: the physical subtypes and the second compile-time check |
| 0005 | `fsac-types.ads`: subtype `Gain` and the third compile-time check |
| 0006 | `fsac-types.ads`: `Axis`, `Lane_Id`, `Sensors_Per_Measurement`, `Sensor_Id`, `Frame_Count` |
| 0010 | `fsac-fixed_math.ads`: `Saturate` |
| 0011 | `Clamp` |
| 0012, 0013 | `Add_Sat`, `Sub_Sat` |
| 0014 | `Mul_Q`, value |
| 0015 | `Mul_Q`, rounding policy |
| 0016 | `Neg`, `Abs_Q` |
| 0017 | `To_Body_Rate`, `To_Rate_Error`, `To_Surface_Cmd` |
| 0018 | Saturation policy and the rule "only place where Q16 arithmetic is performed" |

## 3. Statements

Method vocabulary and states are those of `HLR_CTL.md`. Evidence: GNATprove, 218 checks proved; `test_core`, 127 passed, 0 failed (owner's machine, `PSecAC.md` section 6.1). The compile-time checks are evidence only in the sense that the units that contain them were built in those runs (note 7). Test labels are the check names in `test_core.adb`.

### 3.1 Types (`Fsac.Types`)

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-NUM-0001` | A Q16 value shall be a 32-bit signed integer that holds the real value times 2**16, so that real 1.0 is raw 65_536 and the resolution is 2**-16. Run-time arithmetic on it shall be integer arithmetic only. | Inspection, Test | Type `Q16`, representation clause `Q16'Size use 32`, constant `Q16_One_Raw`. Checks N-03a and N-03b use raw 65_536 as 1.0. The "integer arithmetic only" part is a property of the code, not checked by any tool here (note 8). | partly verified (notes 1, 8) |
| `HLR-NUM-0002` | The range of Q16 shall be symmetric, excluding -2**31, so that negation and absolute value of any Q16 value cannot overflow. | Inspection, Proof, Test | Range declaration of `Q16`. The postconditions of `Neg` and `Abs_Q` (0016) are proved over this range. Checks N-04a to N-04c at the extremes. | verified (notes 1, 3) |
| `HLR-NUM-0003` | The wide type shall be a 64-bit signed integer, and the product of any two Q16 values shall fit in it with margin (below 2**62). | Analysis, Proof | Type `Wide` and the first `Compile_Time_Error` of `Fsac.Types`. The proof of `Mul_Q` (0014) relies on it. | verified (notes 1, 7) |
| `HLR-NUM-0004` | Each physical signal shall have its own subtype with the range given in the header of `Fsac.Types` (Body_Rate +-8.0 rad/s, Rate_Error +-16.0 rad/s, Angle_Of_Attack +-1.0 rad, Load_Factor +-16.0 g, Dyn_Pressure 0.0 to 128.0 kPa, Mach_Number 0.0 to 4.0, Surface_Cmd +-1.0). Rate_Error shall cover the difference of any two Body_Rate values. | Inspection, Analysis | The subtype declarations. The second `Compile_Time_Error` covers the Rate_Error rule only. Tests touch Body_Rate, Surface_Cmd (N-06) and the top of Dyn_Pressure (G-01d). **The ranges are placeholders** from the type table, not derived from the aircraft (note 6). | partly verified (notes 1, 6, 7) |
| `HLR-NUM-0005` | A controller gain shall be non-negative and at most 16.0, and the product of the largest gain and the largest rate error shall fit in the wide type. | Inspection, Analysis | Subtype `Gain` (`0 .. Gain_Max_Raw`) and the third `Compile_Time_Error`. Whether a given gain field is declared as `Gain` is not shown here (note 9). | partly verified (notes 1, 7, 9) |
| `HLR-NUM-0006` | The core shall identify its axes (Pitch, Roll, Yaw), its lanes (A, B, C, one per LRU) and its redundant sensors (three per measurement) with the enumerations and index subtype of `Fsac.Types`, and shall count minor frames in a 32-bit modular counter that is compared only by differences. | Inspection | Declarations of `Axis`, `Lane_Id`, `Sensors_Per_Measurement`, `Sensor_Id`, `Frame_Count`. The "differences only" rule is a usage rule that no tool checks (note 8). The wrap time (about 248 days at 5 ms) is arithmetic from the header. | stated (note 8) |

### 3.2 Numeric kernel (`Fsac.Fixed_Math`)

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-NUM-0010` | Narrowing a wide value to Q16 shall return the value itself when it is representable, Q16'Last when it is above Q16'Last, and Q16'First when it is below Q16'First. | Proof, Test | `Saturate` postcondition. Checks N-01a, N-01b, N-01c. | verified (notes 1, 3) |
| `HLR-NUM-0011` | Clamping shall require Lo not above Hi, shall return a value inside [Lo, Hi], and shall return the input unchanged when it is already inside. Below Lo it shall return Lo and above Hi it shall return Hi. | Proof, Test | `Clamp` precondition and postcondition. Checks N-05a to N-05e. No test calls it with Lo above Hi (note 5). | verified (notes 1, 3, 5) |
| `HLR-NUM-0012` | Addition shall return the sum saturated as in 0010, computed without overflow. | Proof, Test | `Add_Sat` postcondition. Checks N-02a, N-02b, N-02c. | verified (notes 1, 3) |
| `HLR-NUM-0013` | Subtraction shall return the difference saturated as in 0010, computed without overflow. | Proof, Test | `Sub_Sat` postcondition. Checks N-02d, N-02e. Saturation upward is not tested (note 3). | verified (notes 1, 3) |
| `HLR-NUM-0014` | Multiplication shall return the product of the two Q16 values divided by 2**16, saturated as in 0010. | Proof, Test | `Mul_Q` postcondition. Checks N-03a to N-03d, N-03i, N-03j. Overflow-freedom of the wide product rests on 0003. | verified (notes 1, 3) |
| `HLR-NUM-0015` | The division by 2**16 in multiplication shall truncate toward zero, so that mirrored inputs give mirrored results and the error of one product is less than one least-significant bit (2**-16) before saturation. | Proof, Test, Analysis | The postcondition uses Ada "/" on Wide, which truncates toward zero. Checks N-03e, N-03f, N-03g, N-03h. The error bound is arithmetic, not a contract clause. | verified (notes 1, 3) |
| `HLR-NUM-0016` | Negation and absolute value shall be exact for every Q16 input, including Q16'First. | Proof, Test | `Neg` and `Abs_Q` postconditions, over the range of 0002. Checks N-04a to N-04d. | verified (notes 1, 3) |
| `HLR-NUM-0017` | A conversion into a physical subtype (Body_Rate, Rate_Error, Surface_Cmd) shall return the input when it is inside the subtype's range and the nearest bound otherwise. | Proof, Test | Postconditions of the three `To_*` functions. Checks N-06a to N-06d: only `To_Body_Rate` (three cases) and `To_Surface_Cmd` (high side). **`To_Rate_Error` has no test**, and the low side of `To_Surface_Cmd` has none (note 3). | partly verified (notes 1, 3) |
| `HLR-NUM-0018` | Every numeric operation shall be a function of its arguments only, shall raise no exception, and shall take a data-independent number of instructions. All Q16 arithmetic in the core shall be performed by these functions and not by the raw operators. | Proof, Review | `Global => null` on every function. GNATprove: absence of run-time errors in the body. The constant execution time is a claim of the header, **not measured** (`FHA.md`, FHA-OI-4). The "no raw operators" rule is a coding rule that no tool here checks (note 8). | partly verified (notes 1, 8) |

## 4. Notes

**Note 1: what "verified" means here.** The contract was proved by GNATprove in the run recorded in `PSecAC.md` section 6.1, and the tests passed in `test_core`. It does not mean the statement is the right requirement. Most function statements are proved in full: the postconditions are exact statements of the value.

**Note 2: what was and was not read.** `fsac-types.ads` was read for this revision, so the facts that 0014 and 0016 depend on (the symmetric range, the 64-bit `Wide`, the compile-time checks) are now confirmed from the source. The body of `Fixed_Math` and `fsac.ads` were not read.

**Note 3: corner coverage is thinner than the header says.** The header of `fsac-fixed_math.ads` lists the corners that are tested: Q16'First, Q16'Last, 0, plus or minus 1, plus or minus One, and the values next to each limit. The tests do not do that. Missing, among others: `Saturate` exactly at Q16'Last and Q16'First; `Add_Sat` and `Sub_Sat` one step inside a limit; `Sub_Sat` saturating upward; `Mul_Q` with zero; every `To_Rate_Error` case; `To_Surface_Cmd` below its range. Finding F-NUM-2.

**Note 4: the expected values are hand-derived.** The header of `fsac-fixed_math.ads` says they come from an independent Python reference model. That model (`verification/requirements_tests/reference_model.py`) is **not written**, and the tests live in `software/core_spark/tests/test_core.adb`. Finding F-NUM-1.

**Note 5: precondition of `Clamp`.** The proof makes every caller establish Lo <= Hi. The proof at the call sites is not part of this file, and no test shows what happens when it is violated.

**Note 6: the physical ranges are placeholders.** The ranges of the subtypes (for example +-8.0 rad/s for Body_Rate) are chosen in `fsac-types.ads` and are not derived from the airframe or the sensors. Changing one is a DAL-A change that invalidates saved proofs (the header's change policy).

**Note 7: what a compile-time check shows.** A `Compile_Time_Error` pragma stops the build if its condition is true. The three checks of `Fsac.Types` did not stop the builds recorded in `PSecAC.md` section 6.1. That shows the condition is false for the values in the file. It is neither a proof of the whole numeric model nor a test.

**Note 8: usage rules that no tool checks.** Three rules are stated in comments and enforced by nothing: Q16 arithmetic only through `Fixed_Math` (0018), integer-only arithmetic (0001), and `Wide` used only inside `Fixed_Math` (`fsac-types.ads`, "Wide type"). `fsac.adc` holds 21 restrictions, but I have not seen one that bans these. A search of the core sources would be an inspection; none has been recorded. Finding F-NUM-4.

**Note 9: the type of each gain field.** Statement 0005 says a gain is non-negative because the subtype `Gain` starts at 0. That helps a field only if the field is declared as `Gain`. `fsac-control-params.ads` was not read for this revision.

## 5. Obligations with no statement yet

| Obligation | Where it comes from | Evidence today |
| :--- | :--- | :--- |
| The effect of truncation on loop behaviour near zero error (limit cycles) | Rounding policy | `verification/mil/` does not exist |
| The body contains intermediate assertions that guide the solver for `Mul_Q` | Proof expectations | Body not read |
| Saved proof sessions of every unit that uses a type are invalidated by a range change | `fsac-types.ads`, "Change policy" | A process rule; no record |
| IDs `HLR-NUM-0007 .. 0009` | Cited nowhere | Not assigned |

## 6. Findings in the specifications and tests

| ID | Finding | Suggested action |
| :-: | :--- | :--- |
| F-NUM-1 | The "Test notes" of `fsac-fixed_math.ads` say the expected values come from an independent Python reference model in `verification/requirements_tests/`. The model does not exist, and the tests are in `test_core.adb` with hand-derived values. | **Partly closed after v1.2:** `verification/requirements_tests/reference_model.py` now exists and agrees with the Ada damper on 24 000 frames. It models `Mul_Q`, `Add_Sat` and `Sub_Sat` (from tests N-01 to N-05), not `Saturate`, `Clamp`, `Neg`, `Abs_Q` or the `To_*` conversions, and it shares an author with the code. Reword the header to name it and its scope, or write a `Fixed_Math` model (same item as F-8 of `HLR_CTL.md`) |
| F-NUM-2 | The same notes promise corner coverage that the tests do not give (note 3). | Add the missing checks to group N, or reword the note |
| F-NUM-3 | `To_Rate_Error` has no test at all. | Add three checks (inside, below, above) |
| F-NUM-4 | Three usage rules are stated in comments and checked by nothing (note 8). | Record a search of the core sources as an inspection, or add a restriction if one can express it |
| F-NUM-5 | `fsac-types.ads` names the three ranges `HLR-NUM-0001 .. 0006` as one block. After this revision the individual IDs exist, but the comment still cites the range. | Leave as is, or cite the IDs one by one when the file is next edited |

Link to `HLR_CTL.md`: finding F-4 there (Ki_Dt >= 0 in the header, not in the predicate) is explained only if `Ki_Dt` is declared as `Gain` (note 9). It stays open until `fsac-control-params.ads` is read.

## 7. What this document does not cover

1. **Whether Q16.16 is the right format and whether its resolution is enough for the loop.** That is ADR-005 and the MIL work.
2. **The body of `Fixed_Math` and `fsac.ads`.** Neither was read.
3. **Timing.** The constant execution time is not measured.
4. **Whether the physical ranges are right.** They are placeholders (note 6).
5. **Independent review.** None.

## 8. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version: statements 0010 to 0018, derived from `fsac-fixed_math.ads` and group N of `test_core.adb`. 0001 to 0006 left open. |
| 2 | Statements 0001 to 0006 added from `fsac-types.ads`. Header, section 2 and sections 5 and 7 updated. Note 2 rewritten (types now read); notes 6 to 9 added. Findings F-NUM-4 and F-NUM-5 added. Evidence of 0014 and 0016 now cites 0003 and 0002. |
| 3 | F-NUM-1 updated: the damper reference model now exists, with limited scope. No statement changed meaning. |