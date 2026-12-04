# FSAC: High-Level Requirements, Root Package and Language Subset (HLR-SYS, HLR-SUB, SYS-TIM, SYS-SAF)

| Item | Value |
| :--- | :--- |
| File | `docs/03_requirements/HLR/HLR_SYS.md` |
| Revision | 1 |
| IDs | `HLR-SYS-0001 .. 0004`, `HLR-SUB-0001 .. 0008`, `SYS-TIM-0001 .. 0003`, `SYS-SAF-0001` |
| Derived from | `software/core_spark/src/fsac.ads`, `software/core_spark/fsac.adc`, `requirements_index.md` |
| Not read | `fsac_core.gpr` (does it apply `fsac.adc`?), `FDIR_timing_analysis.md`, `ci/gates.yaml`, ADR-001, ADR-003, ADR-005, the schedule and WCET documents, `trace_check.py` |
| Status | **Statements derived from as-built files. Not independent requirements.** The `SYS-*` statements come from comments in `fsac.ads`, not from a system requirements document. |

## 1. How this file was made

`fsac.ads` cites `HLR-SYS-0001 .. 0004` as a range and maps four constants to `SYS-*` IDs in its TRACEABILITY comment. It does not say which `HLR-SYS` ID covers which property. `fsac.adc` cites `HLR-SUB-0001 .. 0008` as "placeholder IDs". **Both splits are my assignment**, and nothing outside this file confirms them. Per rule I-7 of `requirements_index.md`, `HLR-SYS-0001` is level HLR and area SYS, while `SYS-TIM-0001` is level SYS and area TIM.

The `SYS-*` statements restate the comments of `fsac.ads` ("`>= 200 Hz loop`", "`<= 1.8 ms WCET`", "`<= 25 us`", "`< 120 ms`"). Nothing here is a verified system requirement.

## 2. Statements

### 2.1 The root package (`HLR-SYS`)

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-SYS-0001` | `Fsac` shall be a pure package that holds no state and no executable code, so that every child package can depend on it without a dependency cycle. | Inspection | `with Pure, SPARK_Mode => On` in `fsac.ads`; the unit contains only named numbers and pragmas. Also `No_Elaboration_Code` in `fsac.adc` (`HLR-SUB-0007`). | stated |
| `HLR-SYS-0002` | The timing constants shall be consistent with one another, and an edit that breaks the consistency shall fail the build: rate times period equals one second; the major frame is a whole number of minor frames; the WCET budget does not exceed the frame period; the jitter allowance does not exceed 1 percent of the frame period. | Analysis | Four `pragma Compile_Time_Error` in `fsac.ads`. `fsac.o` and `fsac.ali` are in the tests folder, so the unit was compiled and the pragmas did not fire. | verified (notes 1, 2) |
| `HLR-SYS-0003` | The bound on consecutive frames without a valid control output shall be derived from the structural breakup limit and the frame period, and shall be at least one frame. | Analysis | `Max_Uncorrected_Frames` expression and the pragma "Breakup limit shorter than one frame". Result: 24 frames (120 ms / 5 ms). | verified (notes 1, 3) |
| `HLR-SYS-0004` | The redundancy structure shall be declared once, as `Num_Lrus` (3) and `Sensors_Per_Measurement` (3). | Inspection | Both constants in `fsac.ads`. **`Fsac.Types` declares `Sensors_Per_Measurement` a second time** (F-SYS-2). | partly verified |

### 2.2 System requirements cited by `fsac.ads` (`SYS-TIM`, `SYS-SAF`)

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `SYS-TIM-0001` | The inner control loop shall run at a rate of at least 200 Hz, one minor frame per iteration. | Inspection, Test | `Frame_Rate_Hz` and `Frame_Period_Us` and their consistency pragma. **No scheduler, schedule table or timing measurement exists in the repository**, so the constants state the requirement but no run shows it. | stated |
| `SYS-TIM-0002` | The whole sensor-to-actuator chain shall execute within 1.8 ms inside one minor frame. | Analysis, Test | `Inner_Loop_WCET_Budget_Us` and the pragma that keeps it at most one frame. The comment says "static WCET analysis plus on-target measurement"; **neither exists** (HANDOFF caveat 5). | placeholder |
| `SYS-TIM-0003` | The variation of the frame start instant shall not exceed 25 us. | Test | `Max_Jitter_Us`. The pragma bounds the allowance at 1 percent of the period (50 us), not at 25 (F-SYS-3). **No measurement exists.** | placeholder |
| `SYS-SAF-0001` | Uncorrected divergence shall not be allowed to last as long as the structural breakup limit of 120 ms. | Analysis | `Structural_Breakup_Limit_Ms` and `Max_Uncorrected_Frames`. The comment says "< 120 ms"; the derived bound is 24 frames, which equals 120 ms (F-SYS-1). `FDIR_timing_analysis.md` also cites this ID and was not read. | stated |

### 2.3 The language subset (`HLR-SUB`)

Each ID covers one group of restrictions of `fsac.adc`. The grouping is mine.

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-SUB-0001` | Flight code shall not use dynamic memory: no allocators, no hidden heap use, no secondary stack, no deallocation. | Inspection | `No_Allocators`, `No_Implicit_Heap_Allocations`, `No_Secondary_Stack`, `No_Unchecked_Deallocation`. | stated |
| `HLR-SUB-0002` | Flight code shall not use recursion. | Inspection | `No_Recursion`. | stated |
| `HLR-SUB-0003` | Flight code shall not use tasking or asynchronous control: no tasks, no protected objects, no abort, no asynchronous transfer, no delay, no select. | Inspection | `No_Tasking`, `No_Local_Protected_Objects`, `No_Abort_Statements`, `No_Asynchronous_Control`, `No_Delay`, `No_Select_Statements`. | stated |
| `HLR-SUB-0004` | Every call target in flight code shall be known statically: no finalization, no dispatching, no access to subprograms. | Inspection | `No_Finalization`, `No_Dispatch`, `No_Access_Subprograms`. | stated |
| `HLR-SUB-0005` | Flight code shall not use floating point. | Inspection | `No_Floating_Point` (arithmetic is Q16, ADR-005). | stated |
| `HLR-SUB-0006` | The flight image shall not contain input-output, stream, wide-character or enumeration-name machinery. | Inspection | `No_Streams`, `No_IO`, `No_Wide_Characters`, `Discard_Names`. | stated |
| `HLR-SUB-0007` | No code shall run at program start. All initial values shall be static data. | Inspection | `No_Elaboration_Code`. | stated |
| `HLR-SUB-0008` | A failed run-time check shall not raise or propagate an exception: no exception handlers, no propagation. Control goes to the last-chance handler, which must fail the lane silent. | Inspection, Test | `No_Exception_Handlers`, `No_Exception_Propagation`. **The target last-chance handler is not written** (note 5), so the fail-silent half has no implementation. | placeholder |

## 3. Notes

1. **Compile-time evidence.** A pragma that did not fire shows that the present values are consistent. It does not show the values are right. All are placeholders for a safety analysis that does not exist.
2. **Pragmas and the tests folder.** The presence of `fsac.o` shows that the unit compiled. I do not know with which flags.
3. **24 frames.** `Max_Uncorrected_Frames` is used by `Fsac.Modes` (`Frame_Run`, the `Lost_Limit` pragma: 12 times 2 = 24, which just fits). The value 24 therefore appears in the saturation of every mode counter.
4. **A `HLR-SUB` statement is not evidence by itself.** A restriction is enforced only for units compiled with the file (F-SUB-1, F-SUB-2). No negative test exists, that is, no unit that violates a restriction and is shown to be refused.
5. **Last-chance handler.** The header says the host build uses the default handler and the target handler is "written in the BSP phase". `software/os/bsp` was not read and is not built.

## 4. Findings

| ID | Finding | Action |
| :-: | :--- | :--- |
| F-SYS-1 | `Max_Uncorrected_Frames` is 24, which is exactly 120 ms. The comments say breakup limit is "after which" divergence can break the airframe, and the trace line says "< 120 ms". A run of 24 uncorrected frames reaches the limit and does not stay below it. | Decide on the wording ("at most" versus "less than"), then on whether the bound should be 23. This is a requirement-text question first. |
| F-SYS-2 | `Sensors_Per_Measurement` is declared in `Fsac` and again in `Fsac.Types`, both as 3. The header of `fsac.ads` says each number exists "in exactly one place". Nothing checks that the two are equal. `Lane_Id` in `Fsac.Types` has three literals and nothing ties it to `Num_Lrus`. | Remove one declaration, or add a `Compile_Time_Error` that compares them. Add one for `Lane_Id'Pos (Lane_C) + 1 = Num_Lrus`. |
| F-SYS-3 | The jitter pragma checks `Max_Jitter_Us * 100 > Frame_Period_Us`, which allows any value up to 50 us. `SYS-TIM-0003` says 25 us. Setting the constant to 40 would build. | Pin 25 in a pragma or restate the requirement at 1 percent. |
| F-SYS-4 | `SYS-TIM-0001 .. 0003` have constants and consistency checks only. The comments claim WCET analysis, on-target measurement and a window schedule (W1 to W6); none exists in the repository. | Keep these as `placeholder` or `stated` until a schedule and a WCET analysis exist. |
| F-SYS-5 | The header of `fsac.ads` calls a fourth LRU a "growth option". Changing `Num_Lrus` to 4 would build: `Demand` reads `Healthy_Lrus = 1` and `= 2` only, so three healthy LRUs out of four would give Normal. `Count_Failed` is written out for three sensors with no check against `Sensors_Per_Measurement`. This **updates F-MOD-8**: `Num_Lrus` is now seen, and it is 3. | Add compile-time checks that fix the three-LRU and three-sensor assumptions, or generalize `Demand`. |
| F-SYS-6 | `fsac.ads` maps constants to `SYS-*` IDs but cites `HLR-SYS-0001 .. 0004` only as a range. Under this file those four IDs have no trace line in the header. | Add the four IDs to the TRACEABILITY comment. |
| F-SUB-1 | The HOW TO ENABLE comment in `fsac.adc` reads `Global_Configuraion_Pragmas`, with a misspelling. Copying it into a `.gpr` gives a wrong attribute name. `fsac_core.gpr` was not read, so I do not know whether it uses the right spelling. | Read `fsac_core.gpr`. Fix the comment. |
| F-SUB-2 | `test_signal_mgmt.adb` uses `Put_Line`, `Ada.Command_Line` and an exception handler for `Assertion_Error` (MD-10). `No_IO` and `No_Exception_Handlers` would reject that file, so the test program is not built under `fsac.adc`. MD-10 also passed, and a failed precondition can reach the test only if exceptions propagate in the unit raising it; `No_Exception_Propagation` would route it to the last-chance handler. So the test build very likely compiled the core **without** this file. No evidence in the repository shows the core compiled with it. | Read `fsac_core.gpr`. If the file is applied to the core only, record which build shows it (a `gprbuild` or GNATprove run), and say so in `PSecAC.md`. |
| F-SUB-3 | `No_Exception_Propagation` makes a failed run-time check end in a handler that does not exist for the target. A latent defect that only the proofs rule out. | Keep `HLR-SUB-0008` as `placeholder` until the BSP phase. |

## 5. Obligations without a statement

| Obligation | Where it appears | Why there is no ID |
| :--- | :--- | :--- |
| Any change to `fsac.ads` is a DAL-A change with independent review and a full regression run. | `fsac.ads` CHANGE POLICY; `ci/gates.yaml` (not read) | A process rule, not a product requirement. |
| Any change to a range type invalidates saved proofs. | `fsac-types.ads` CHANGE POLICY | A process rule. |
| `Normalize_Scalars` is not used in the release image; `Profile (Ravenscar)` is not used. | `fsac.adc`, "deliberately not here" | A negative decision, not a restriction. |
| Dynamic pressure in kilopascals so that Q16 can hold it. | `fsac-types.ads` | Belongs to `HLR_NUM.md`. |

## 6. What this file does not cover

1. The build files (`fsac_core.gpr`, test build commands), and so whether the restrictions are enforced anywhere.
2. Any timing result: no schedule, no WCET analysis, no measurement, no jitter figure.
3. The correctness of the placeholder values (200 Hz, 1.8 ms, 25 us, 120 ms).
4. The target last-chance handler.
5. Any claim of certification.

## 7. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First saved version: 4 + 8 + 3 + 1 statements, 9 findings, 4 unassigned obligations. Updates F-MOD-8. |