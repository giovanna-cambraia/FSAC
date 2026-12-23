# FSAC: High-Level Requirements, Control Laws (HLR-CTL)

| Item | Value |
| :--- | :--- |
| File | `docs/03_requirements/HLR/HLR_CTL.md` |
| Area | CTL: the control laws of the SPARK core |
| Blocks written | `0001 .. 0003` (`fsac-control.ads`, the parent), `0004 .. 0012` (`fsac-control-params.ads`), `0013 .. 0019` (`fsac-control-gain_schedule.ads`), `0020 .. 0034` (`fsac-control-pitch_rate_damper.ads`). That is the whole `HLR-CTL-0001 .. 0034` range |
| Sources read | The four specifications (header, types and contracts), `software/core_spark/tests/test_core.adb`, `fsac-types.ads`, `fsac-modes.ads` and `fsac-modes.adb`, and the integration campaign (`Campaign`, `Test_Integration`) of `test_signal_mgmt.adb` |
| Sources not read | The bodies (`.adb`) of the four control units, the other groups of `test_signal_mgmt.adb`, `fsac-fixed_math` |
| Status | **Derived from the as-built specifications and tests, not written before them.** The statements describe what the code does and what was proved and tested. That is useful, but it is not independent of the code (section 1). |

## 1. How these statements were made

Each specification cites its range as one block ("placeholder IDs"). The code ties **one** ID to specific content: `HLR-CTL-0005`, the limit of 30 percent of full travel on the integrator, cited in three places in `fsac-control-params.ads`. Every other assignment below was made when this file was written, so any assignment is consistent with the code.

Four consequences a reviewer should know:

1. **The statements follow the contracts and the tests, so neither is an independent check of its statement.** A proof shows the code keeps its contract. A test shows the code gives the expected number. Whether the statement is the right requirement for the aircraft is a review question, and it has not been reviewed.
2. **The control bodies were not read.** Nothing here says what a body does beyond what its specification and tests show.
3. **The test values were derived by hand** (note 6), so they are not independent evidence of the law.
4. **Statement numbering is final once saved** (rule I-1 of the requirements index). Changing the meaning of an ID later means withdrawing it and adding a new one.

## 2. Where each block came from

| Block | Source | Statements |
| :--- | :--- | :--- |
| Parent: shared vocabulary | `Loop_Status`, `Hold_Count` and the three paragraphs of the header | 0001 to 0003 |
| Parameters | The predicate of `Pitch_Rate_Params`, the predicate `Well_Formed` of the gain schedule, the header's "caller" and loader rules | 0004 to 0012 (0005 fixed by the code) |
| Gain schedule | Layers `Find_Segment`, `Blend_Factor`, `Interpolate`, `Schedule_Gain`, and the header's properties P1 to P4 | 0013 to 0019 |
| Damper | The control law in the header, properties C1 to C8, `Make_Params`, `Rebase` | 0020 to 0034 |

Inside the damper block: the law in order is 0020, the integral term 0021, anti-windup 0022; C1 to C3 are 0023 to 0025; C4 is 0026 (hold) and 0027 (reporting); C5 is 0028; C6 is 0029 (Saturated) and 0030 (Rate_Limited); C7 is 0031; C8 is 0032; `Make_Params` is 0033; `Rebase` is 0034.

## 3. Statements

Method vocabulary is that of the requirements index (rule I-4). The test group names (`D-01`, `G-03` and so on) are the labels in `test_core.adb`; the `IT-` names are in `test_signal_mgmt.adb`. States:

- **verified**: the evidence is a proof or a test that passed on the owner's machine (GNATprove: 218 checks proved; `test_core`: 127 passed, 0 failed), within the limits of the notes.
- **partly verified**: the evidence covers only part of the statement. The note says which part.
- **stated**: the statement exists and its evidence is an inspection, or is missing.
- **placeholder**: the statement exists and nothing can support it yet.

### 3.1 Parent package (`Fsac.Control`)

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-CTL-0001` | Every control law shall report its condition with each command as one of four values: Nominal, Rate_Limited, Saturated or Input_Invalid. | Inspection | Type `Loop_Status` in `fsac-control.ads`. The damper's `Damper_Output.Status` has that type, so the compiler enforces it for the one law that exists. No test. | stated |
| `HLR-CTL-0002` | The count of consecutive frames in which a control law has held its output shall never exceed Max_Uncorrected_Frames (24 frames, 120 ms). | Proof, Test | Subtype `Hold_Count` (range `0 .. Max_Uncorrected_Frames`); for the damper, clause C5 of the `Step` postcondition (see 0028); `test_core.adb`, group D-03, check D-03g. | verified (notes 1, 5, 9) |
| `HLR-CTL-0003` | A control law with invalid input shall hold its last output, leave its integrator unchanged and report Input_Invalid. | Proof, Test | For the damper, see 0026 and 0027. Group D-03. The other control laws do not exist. | partly verified (notes 1, 9) |

### 3.2 Parameters (`Fsac.Control.Params`)

The validity of a parameter set is a `Dynamic_Predicate`. The header says it is checked at build and in debug runs (`-gnata`) and proved by GNATprove where sets are built. The sets in `test_core.adb` (`Params`, `Tight`, and the sets built in group D-05) satisfy it, which is shown by the tests passing under `-gnata`. **No test builds a set that violates it** (note 10), and the proof at the construction sites was not read.

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-CTL-0004` | A damper parameter set shall have a positive proportional gain Kq. | Analysis, Review | First clause of the predicate of `Pitch_Rate_Params`. The header also lists Ki_Dt >= 0; the predicate does not check it, and it holds because the subtype `Gain` is `0 .. 16.0` (note 12). | partly verified (note 10) |
| `HLR-CTL-0005` | The integrator limit of a damper parameter set shall not exceed Max_Integrator_Authority, 0.30 of full travel (19_660 raw, rounded down). | Analysis, Review | Predicate clause and the constant `Max_Integrator_Authority`. This is the ID that the code cites by number. | partly verified (note 10) |
| `HLR-CTL-0006` | A damper parameter set shall have a positive output limit Out_Limit. | Analysis, Review | Predicate clause. | partly verified (note 10) |
| `HLR-CTL-0007` | A damper parameter set shall have a positive rate limit Rate_Limit. | Analysis, Review | Predicate clause. | partly verified (note 10) |
| `HLR-CTL-0008` | The integrator limit of a damper parameter set shall not exceed its output limit. | Analysis, Review | Predicate clause. | partly verified (note 10) |
| `HLR-CTL-0009` | The breakpoints of a gain schedule shall be at least 1 kPa apart. | Analysis, Review | First clause of `Well_Formed` (`Span` at least `Min_Span_Raw`). The test schedule `Sched` (segments of 10, 10, 10, 15, 15, 30 and 30 kPa) is a `Valid_Gain_Schedule` under `-gnata`. | partly verified (note 10) |
| `HLR-CTL-0010` | Each stored inverse span of a gain schedule shall equal one over its span, to within one least-significant bit of the stored inverse. | Analysis, Review | Second clause of `Well_Formed`. `Sched` satisfies it (for example 6_554 for a 10 kPa span). | partly verified (note 10) |
| `HLR-CTL-0011` | The gain lookup shall accept only a schedule that satisfies the validity predicate, and shall not validate it at run time. | Analysis, Review | Parameter subtype `Valid_Gain_Schedule` of `Find_Segment` and `Schedule_Gain`, and the header's "Caller responsibility". Not tested. | stated |
| `HLR-CTL-0012` | The software loader shall reject a parameter set that violates the validity predicates. | Test | **No evidence.** The loader and the code generator (`tools/codegen/`) do not exist. The header cites this rule as `HLR-CTL-002`, which is not a valid ID (finding F-1). | placeholder |

### 3.3 Gain schedule (`Fsac.Control.Gain_Schedule`)

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-CTL-0013` | The segment lookup shall return a segment whose lower breakpoint is at or below the dynamic pressure and whose upper breakpoint is above it; below the table it shall return the first segment, and at or above the last breakpoint the last segment. | Proof | `Find_Segment` postcondition. GNATprove: postcondition proved. Tests exercise it only through `Schedule_Gain` (groups G-01 to G-05). | verified (note 1) |
| `HLR-CTL-0014` | The position inside a segment shall be zero at or below the lower breakpoint and exactly 1.0 at or above the upper breakpoint. | Proof | `Blend_Factor` postcondition. GNATprove: postcondition proved. Exercised through the clamped-end tests (G-01). | verified (note 1) |
| `HLR-CTL-0015` | Between two breakpoints the gain shall be Lo plus t times the difference Hi minus Lo, where t is the dynamic pressure above the lower breakpoint times the stored inverse span. | Test | Group G-03 (rising segment: t = 32_770, Kq = 49_153, Ki_Dt = 750) and group G-04 (falling segment: Kq = 163_841), against hand-derived values one least-significant bit from the ideal line. **Not stated by any contract clause**, and tested in two segments of seven (finding F-5). | partly verified (notes 1, 6) |
| `HLR-CTL-0016` | The scheduled gain shall lie between the two table values of its segment, for both Kq and Ki_Dt. | Proof | `Schedule_Gain` postcondition (P1) and the `Between` clause of `Interpolate`. GNATprove: postconditions proved. Group G-05a checks the table-wide bounds, which is weaker than per segment. | verified (note 1) |
| `HLR-CTL-0017` | At a breakpoint the scheduled gain shall be exactly the table value at that breakpoint. | Test | Groups G-01 and G-02. **Not a contract clause** (the header says P2 follows from the exact ends of `Blend_Factor`, covered by tests and by the proof of the body, which was not read). Tested at **five of eight** breakpoints: 0, 10, 30, 60 and 120 kPa; not at 20, 45 or 90 kPa. | partly verified (notes 1, 6) |
| `HLR-CTL-0018` | Below the first breakpoint the scheduled gain shall be the first table value, and above the last breakpoint the last table value, with no extrapolation. | Proof, Test | `Schedule_Gain` postcondition (P3). Group G-01 (0 kPa, 120 kPa, and 128 kPa as the maximum pressure). | verified (notes 1, 6) |
| `HLR-CTL-0019` | The gain lookup shall execute no loop other than the segment search, which runs at most seven iterations. | Analysis | GNATprove proves that `Find_Segment` terminates. The bound of seven comes from the range of `Segment_Index`; it is not a contract clause. The WCET is not measured (`FHA.md`, FHA-OI-4). | partly verified |

### 3.4 Pitch-rate damper (`Fsac.Control.Pitch_Rate_Damper`)

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-CTL-0020` | The damper shall evaluate the control law, on every frame with valid input, in this order: rate error, proportional term, integral term, position limit, surface-rate limit. | Test, Review | Group D-01 (step response: proportional term 13_108, integral step 65, command per frame) and group D-04 (mirror input). **No contract clause states the formula** (note 3). The integration campaign `IT-02` and `IT-03` run the damper in a loop, but compare traces; they do not check the formula. | verified (notes 1, 3, 6) |
| `HLR-CTL-0021` | On a frame with valid input, the damper shall add the product of Ki_Dt and the rate error to the integrator. | Test | Group D-01 (check "integrator after frame 5": 325, five steps of 65) and group D-03 (130 after two frames). Not stated by any contract clause. | verified (notes 1, 3, 6) |
| `HLR-CTL-0022` | On a frame with valid input, the damper shall form the demand P + I', where I' is this frame's integrator after the Ki_Dt step and the clamp to Integrator_Limit. If the magnitude of that demand is strictly greater than Out_Limit, and the rate error is not zero and has the same sign as the demand, the integrator shall keep its previous value. Otherwise it shall become I'. | Test, Review | Vector comparison `test_damper_vectors` against `reference_model.py`, reading B: seed 1, 300 sequences, 18 000 frames, 0 frames differing (reading A: 627 differing). The frozen-integrator case occurs in 9 843 frames of the model's reading A; the same count under reading B was not printed. Group D-02 (positive side). Not stated by any contract clause. Demand exactly equal to Out_Limit: updated, not frozen (strict `>`), shown by the edge vectors (V-26: 200 sequences, 6000 frames, 0 differing under reading B; only the first frame of each sequence is at the limit, from the initial state). **Not covered:** the equality case mid-sequence with a non-zero integrator, one seed only, and the split of frozen frames by sign was not printed. | partly verified (notes 1, 3, 6, 7) |
| `HLR-CTL-0023` | The damper shall limit the magnitude of the command to Out_Limit on every frame. | Proof, Test | `Step` postcondition, clause C1. Group D-02 (the command reaches 32_768 and stays there). Also `IT-02d` (40 frames of the integration campaign stay within 32_768). | verified (notes 1, 2, 11) |
| `HLR-CTL-0024` | The damper shall limit the change of the command from one frame to the next to Rate_Limit. | Proof, Test | `Step` postcondition, clause C2. Groups D-01 and D-02 (steps of 3_277 per frame). Also `IT-02e` (no step above 3_277 in the campaign). | verified (notes 1, 2, 11) |
| `HLR-CTL-0025` | The damper shall keep the magnitude of the integrator within Integrator_Limit after every frame. | Proof | `Step` postcondition, clause C3. **No test drives the integrator to its limit** (note 8). | verified (notes 1, 2, 8) |
| `HLR-CTL-0026` | On a frame with invalid input, the damper shall repeat the previous command and leave the integrator unchanged. | Proof, Test | `Step` postcondition, clause C4. Group D-03 (checks D-03c, D-03d). Also `IT-04c`, for the frames before the mode logic stops the law (note 11). | verified (notes 1, 2, 11) |
| `HLR-CTL-0027` | The damper shall report Input_Invalid on every frame with invalid input, and on no frame with valid input. | Proof, Test | `Step` postcondition, clause C4. Group D-03 (checks D-03e, D-03j). | verified (notes 1, 2) |
| `HLR-CTL-0028` | The damper shall count consecutive frames with invalid input: zero after a frame with valid input, one more after each frame with invalid input, never above Hold_Count'Last. | Proof, Test | `Step` postcondition, clause C5. Group D-03 (checks D-03f, D-03g, D-03i). | verified (notes 1, 2, 5) |
| `HLR-CTL-0029` | The damper shall report Saturated only when the magnitude of the command equals Out_Limit. | Proof, Test | `Step` postcondition, clause C6. Group D-02 (Saturated at frame 10 and after). At a demand exactly equal to Out_Limit the body reports Nominal, not Saturated (edge vectors, V-26; F-12). The statement and C6 give only the "only when" direction. | verified (notes 1, 2) |
| `HLR-CTL-0030` | The damper shall report Rate_Limited when the surface-rate limiter changed the command. | Test | Groups D-01 (frames 1 to 4 Rate_Limited, frame 5 Nominal) and D-02 (frames 1 to 9 Rate_Limited). **Not in the postcondition**, which states only the Saturated half (note 4). | verified (notes 1, 4, 6) |
| `HLR-CTL-0031` | If the damper state is consistent with the parameters before a frame, the damper shall leave it consistent after the frame. | Proof, Test | `Step` postcondition, clause C7. Group D-01 (consistency checked every frame) and D-05d. | verified (notes 1, 2) |
| `HLR-CTL-0032` | The damper shall compute its outputs from its arguments only, and shall read and write no package variable. | Proof | `Global => null` and `Depends` on `Step`. GNATprove: data dependencies and flow dependencies proved. | verified (note 1) |
| `HLR-CTL-0033` | The parameter set for a frame shall take Kq as the larger of the scheduled Kq and Min_Proportional_Gain, and every other gain and limit unchanged from the schedule and the limit set. | Proof, Test | `Make_Params` postcondition. GNATprove: postcondition proved. Group D-05 (checks D-05e, D-05f, D-05g). Min_Proportional_Gain (0.10) is a **placeholder**. See also F-9. | verified (notes 1, 6) |
| `HLR-CTL-0034` | When the parameter set changes, the damper shall bring the integrator and the previous command inside the new limits, and shall leave the hold counter unchanged. | Proof, Test | `Rebase` postcondition. GNATprove: postcondition proved. Group D-05 (checks D-05a to D-05d). The integration campaign calls `Rebase` on every active frame with the mode's parameters (note 11). | verified (notes 1, 2, 11) |

## 4. Notes

**Note 1: what "verified" means here.** The contract was proved by GNATprove in the run recorded in `PSecAC.md`, section 6.1 (218 checks, all proved), and the tests passed in `test_core` (127 passed, 0 failed). It does not mean the statement is the right requirement, and it does not mean it is complete. The proofs rest on the placeholder parameters and on the contracts of `Fixed_Math` and `Control.Params`.

**Note 2: the precondition.** `Step` has the precondition that the state is consistent with the parameters, and every proof of a `Step` clause is conditional on it. `Rebase` and `Initial_State` establish it. A caller that skips them breaks the proof's assumption. The proof of the call sites is not part of this file.

**Note 3: the contract does not pin the law.** A controller that repeated its previous command on every frame would satisfy every clause of the `Step` postcondition, yet it would control nothing. So statements 0020, 0021 and 0022, which make the damper an actual controller, rest on unit tests, not on proof. The header says the proof "implements the law above"; the contracts do not support that wording.

**Note 4: Rate_Limited is not in the contract.** The header lists "Rate_Limited means the rate limiter acted" under C6, but only the Saturated half is in the postcondition. Statement 0030 is test-only. Adding a clause needs a new GNATprove run, and it may or may not prove; that is a later decision.

**Note 5: Hold_Count'Last.** `fsac-control.ads` declares `Hold_Count` as `0 .. Max_Uncorrected_Frames` and says that is 24 frames, 120 ms. The question left open in the first revision is closed: the postcondition's Hold_Count'Last is that limit.

**Note 6: the tests' expected values are hand-derived, and one independent model now exists.** The values in `test_core.adb` were derived by hand. `verification/requirements_tests/reference_model.py` was written from the header text and these statements, without reading the damper body. Its self-test reproduces the hand-derived constants (152 checks, 0 failed), and `test_damper_vectors` shows the Ada `Step` agrees with it, under reading B of statement 0022, on 18 000 randomized frames (seed 1). The independence is of reading, not of author: the model and the tests share an author. Rebase, Make_Params and the gain schedule are not covered by the model.

**Note 7: anti-windup, negative side.** Group D-02 drives a positive error into positive saturation only. The randomized vectors draw errors of both signs, and the model's freeze rule is sign-symmetric, so the negative side is exercised by the vector comparison. The count of frozen frames by sign was not printed, so this is not yet shown by a named check. A hand-written negative-saturation test is still open (F-6).

**Note 8: the integrator clamp is never reached by a test.** In `test_core.adb` the integrator peaks at 325 (D-01) against a limit of 6_554. Statement 0025 rests on proof alone. The integration campaign does not change this: its command is 3000 against a measurement near 1000, so the integrator grows slowly in 40 frames. (That last point is my estimate from the values; the campaign does not print the integrator.)

**Note 9: there is one control law.** Statements 0001 to 0003 say "every control law". The roll and yaw dampers and the outer loops do not exist, so each is evidenced by one instance.

**Note 10: valid sets are tested, invalid sets are not.** Every parameter set and schedule in the tests satisfies the predicates, because the tests pass under `-gnata`. No test builds a set or a schedule that violates one and checks that it is rejected.

**Note 11: what the integration campaign adds, and what it does not.** `Campaign` in `test_signal_mgmt.adb` runs Voter, Modes and damper for 40 frames. It uses a fixed base set (`Kq` 131_072) passed through `Modes.Scaled_Params`, then `Rebase`, then `Step`. It does **not** call `Schedule_Gain` or `Make_Params`, so the chain from gain schedule to damper is not exercised end to end. In `IT-04c`, the command is held from frame 10 to 40. For frames 10 to 20 the hold is the damper's (invalid input, statement 0026). From frame 21 (Fail_Passive) the harness itself returns `DS.Last_Cmd` and does not call the damper, so those frames are evidence about the harness, not about statement 0026.

**Note 12: Ki_Dt >= 0.** The header of `fsac-control-params.ads` lists `Ki_Dt >= 0` as part of the predicate. The `Dynamic_Predicate` does not check it. It holds because `Ki_Dt` has the type `Gain`, a subtype of `Q16` with range `0 .. Gain_Max_Raw` (16.0) in `fsac-types.ads`. The property is therefore enforced by the subtype, and the header attributes it to the wrong place. No ID in the block `0004 .. 0012` states it (section 5).

## 5. Obligations in the specifications with no statement yet

These sit outside the range `0001 .. 0034`, or belong to another area. Giving them IDs means extending a cited range or writing the area's statements.

| Obligation | Where it comes from | Evidence today |
| :--- | :--- | :--- |
| `Initial_State` is consistent with every valid parameter set | Comment on `Consistent` (damper) | An argument by reading (all limits are positive); no test or contract known |
| Ki_Dt is never negative | Header of `fsac-control-params.ads` | Holds by the subtype `Gain` (note 12). No ID is free in the block `0004 .. 0012` |
| Straight-line code with a constant execution time, inside the 0.60 ms window W4 | Damper header, "Timing shape" | Not measured (`FHA.md`, FHA-OI-4) |
| The damper never guesses a measurement | Damper header, "Input validity rule" | Follows from 0026 and 0027 |
| One state instance per lane, in the lane's own partition memory | Damper header, "State and reuse" | A partition and memory-map matter; the memory map does not exist |
| Conversion to the physical surface sign and actuator units is done elsewhere | Damper header | An allocation boundary with partition P4, not built |
| The mode logic reverts long before the hold counter reaches its bound | `fsac-control.ads`, "Hold_Count" | `HLR-MOD-0011` (Fail_Passive after 12 lost frames) and `HLR-MOD-0013` (the limit is at most half of 24, checked at compile time). See `HLR_MOD.md`. The trigger is the redundancy level `Lost`, not the damper's hold counter (F-10) |
| Persistent saturation is a reversion trigger | `fsac-control.ads` cites it as `HLR-MOD-xxxx` | `HLR-MOD-0005` (Saturated for 10 frames gives Degraded_2). See `HLR_MOD.md` |
| The quantised schedule is compared with the real-valued design | `fsac-control-params.ads`, "Resolution note" | `verification/mil/` does not exist; no such test is written |
| Gains are produced by the control-law design, turned into an Ada constant by a code generator, and loaded with the image | `fsac-control-params.ads`, "Why parameters are a safety item" | `models/control_laws/` and `tools/codegen/` do not exist |

## 6. Findings in the specifications and tests

Found while reading the files. A suggested action is given for each. F-1 and F-2 are comment edits in `fsac-control-params.ads` and do not affect the proof.

| ID | Finding | Suggested action |
| :-: | :--- | :--- |
| F-1 | `fsac-control-params.ads` says a parameter set is rejected "by the loader's consistency test (HLR-CTL-002)". `HLR-CTL-002` has three digits and is not an ID. The rule belongs to the parameters block, so it is statement 0012. | Change the comment to `HLR-CTL-0012` |
| F-2 | The comment on `Max_Integrator_Authority` says "0.30 * 6553 = 19660.8". That product is 1965.9. The intended arithmetic is 0.30 times 65 536, which is 19 660.8 (the constant 19_660 is right). | Change `6553` to `65536` in the comment |
| F-3 | **Closed except for the edit.** `fsac-control.ads` cites `HLR-MOD-xxxx` for the persistent-saturation trigger. Under `HLR_MOD.md` that is `HLR-MOD-0005`. | Change the comment in `fsac-control.ads` to `HLR-MOD-0005` |
| F-4 | **Closed.** The header of `fsac-control-params.ads` credits the predicate with `Ki_Dt >= 0`. It holds by the subtype `Gain` (note 12), so the property is true, and the header misplaces it. | Comment edit in the params header: say that `Ki_Dt >= 0` comes from the subtype `Gain` |
| F-5 | The test note in `fsac-control-gain_schedule.ads` says each breakpoint exactly and each midpoint within one bit. `test_core.adb` checks five of eight breakpoints (not 20, 45 or 90 kPa) and two midpoints (segments 1 and 5). | Add tests for the other breakpoints and segments, or reword the note |
| F-6 | No test drives the integrator to its clamp or tests negative saturation (notes 7 and 8). | Add damper tests with a large negative error and with a long saturated run, expected values derived by hand |
| F-7 | No test builds an invalid parameter set or schedule (note 10). | Add tests that expect the predicate failure |
| F-8 | **Closed in part.** The reference model exists and agrees with the Ada on seed 1 (note 6). Still open: a second seed, and a model of Rebase and Make_Params. | Run another seed when the campaign changes. Model Rebase later. |
| F-9 | Two separate floors act on `Kq`, both 0.10 in raw terms: `Min_Proportional_Gain` in `Make_Params` (statement 0033) and `Gain_Floor` in `Fsac.Modes` (`HLR-MOD-0015`, F-MOD-6). They are declared in different packages and nothing ties them. The campaign does not run both in series (note 11), so their combined effect is not tested. | Decide whether the floors are one concept. If so, declare it once. If not, say why in both headers. |
| F-10 | The header of `fsac-control.ads` says the mode logic reverts "long before" the hold counter reaches its bound. `Fsac.Modes` does not read the hold counter and the damper's `Input_Invalid` status does not feed `Mode_Inputs`. The reversion is triggered by the redundancy level `Lost` for 12 frames (`HLR-MOD-0011`). The two counters measure the same events only if invalid input equals `Level = Lost`. The campaign IT-04 has them coincide, because blackout makes every sensor invalid. A frame where the voter returns an invalid value without `Level = Lost` is not in any test seen. | Read the Voter body, or add an integration case where the damper holds with a level above `Lost`. |
| F-11 | The header of `fsac-control-pitch_rate_damper.ads` says the integrator is "not updated if the output is saturated and the error pushes further into the saturation". It does not say which demand is tested: the one before this frame's integrator step (reading A) or after it (reading B). The model implements both and they differ on 627 of 18 000 frames. The body implements B. The case of a demand exactly at Out_Limit is also unspecified and untested. | Comment edit in the damper header: say that the test uses P + I' (after the step), strictly beyond Out_Limit. Decide the equality case, then add vectors for it. **Comment edit done after v1.2:** the header now states P + I', strictly beyond Out_Limit; the equality case stays open. |
| F-12 | At a demand exactly equal to Out_Limit the command sits on the limit and the body reports Nominal; it reports Saturated only when the demand is strictly beyond Out_Limit. The header and clause C6 do not say which side wins. The reference model first said Saturated and had to be changed to follow the body, so on this point the model is **not** independent evidence. The proof does not cover it (C6 is one-directional). | **Decided after v1.5: keep the body.** Saturated needs the demand strictly beyond Out_Limit; Nominal at equality. Stated in clause C6 of the damper header (commit `c114138`, comment only, proof still 265). Locked by V-26. The text of 0029 is not changed (IDs are final); its evidence note carries the rule |

## 7. What this document does not cover

1. **Closed-loop stability, gain and phase margins, behaviour at the actuator limits.** `FHA.md` records the missing lower gain margin as FC-16 and FHA-OI-1.
2. **Whether the gains, limits and table values are right.** All are placeholders, including Min_Proportional_Gain.
3. **Whether these statements are the right requirements.** They were derived from the code (section 1).
4. **The bodies of the control units.** None was read.
5. **Other users of the damper.** Only the integration campaign of `test_signal_mgmt.adb` was read; no other caller is known.
6. **Independent review.** None.

## 8. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version: the pitch-rate damper block, 0020 to 0034, derived from the specification. |
| 2 | The parent (0001 to 0003), parameters (0004 to 0012) and gain-schedule (0013 to 0019) blocks added, from their specifications and from `test_core.adb`. The damper block gained its test evidence: statements 0020, 0021 and 0030 are now verified by test, 0022 is partly verified, and the proof clauses gained their test groups. Note 5 closed. Notes 6 to 10 and findings F-1 to F-8 added. |
| 3 | Header path corrected to `HLR/`. F-3 and F-4 closed (the comment edits remain). Notes 11 and 12 and findings F-9 and F-10 added. Statements 0023, 0024, 0026 and 0034 gained integration evidence. Section 5 now names `HLR-MOD-0005`, `0011` and `0013`. No statement changed meaning. |
| 4 | Statement 0022 now states reading B exactly, with the vector comparison as evidence (state stays partly verified, with the equality case, the single seed and the sign split named). Notes 6 and 7 updated, F-8 closed in part, F-11 added (the header does not say which reading is meant). Sources read now include `reference_model.py` and the damper specification header. The damper body was not read. No other statement changed meaning. After v1.2 the damper header comment was edited to state the reading (comment only, proof still 265). |
| 5 | Equality case tested (V-26, edge vectors): the integrator updates at a demand exactly equal to Out_Limit, and the status there is Nominal (F-12). Statement 0022 and the evidence of 0029 updated. No statement changed meaning. |
| 6 | F-12 decided: the body's rule (Nominal at a demand exactly equal to Out_Limit) is kept and stated in clause C6 of the damper header. No statement changed meaning. |