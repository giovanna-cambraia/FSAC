# FSAC: High-Level Requirements, Signal Management (HLR-SIG)

| Item | Value |
| :--- | :--- |
| File | `docs/03_requirements/HLR/HLR_SIG.md` |
| Area | SIG: turning redundant sensors into one trusted value (`Fsac.Signal_Mgmt` and its children) |
| Blocks written | `0001 .. 0004` (`fsac-signal_mgmt.ads`), `0005 .. 0012` (`mid_value_select.ads`), `0013 .. 0024` (`cross_check.ads`), `0025 .. 0034` (`observer.ads`), `0035 .. 0048` (`voter.ads`). That is the whole `HLR-SIG-0001 .. 0048` range |
| Sources read | The five specifications above and `software/core_spark/tests/test_signal_mgmt.adb` |
| Sources not read | All bodies, `fsac-modes.ads`, `fsac.ads`, ADR-009, ADR-010, ADR-011 |
| Status | **Derived from the as-built specifications and tests, not written before them.** Not independent of the code (section 1). |

## 1. How these statements were made

Each specification cites its range as one block ("placeholder IDs") and ties no ID to a declaration or function. Every assignment below was made when this file was written. The splits of each block are mine (note 5).

1. **The statements follow the declarations, contracts and tests, so none is an independent check of its statement.**
2. **No body was read.** Proofs cover the bodies, but nothing here says what a body does beyond its postcondition.
3. **The parent has no tests of its own.** Its types and functions are exercised through the child units.
4. **Statement numbering is final once saved** (rule I-1 of the requirements index).

## 2. Where each block came from

| Statement | Source |
| :--- | :--- |
| 0001 | `Reading`, `Reading_Set` |
| 0002 | `Sensor_Health`, `Health_Set`, header text on Healthy, Suspect, Failed |
| 0003 | `Usable`, "Design principle: validity is decided before voting" |
| 0004 | `Usable_Count`, `Redundancy_Level`, `To_Level`, the compile-time check |
| 0005 | `Median3` |
| 0006 | `Midpoint` |
| 0007 | `Count_Usable` and property M5 of `Vote` |
| 0008 | Property M1 of `Vote` (fault masking) |
| 0009 | Property M2 of `Vote` |
| 0010 | Property M3 of `Vote` |
| 0011 | Property M4 of `Vote` |
| 0012 | Property M6 (the leak check, tests only) |
| 0013 | `Rate_Threshold`, `Persistence_Frames`, `Check_Params`, defaults, `Differ` |
| 0014 | Algorithm step 2, three usable sensors |
| 0015 | Algorithm step 2, two usable sensors, and "The reference" |
| 0016 | Property X6 |
| 0017 | Property X5, "Why Unresolved changes nothing" |
| 0018 | Algorithm step 3, the leaky bucket |
| 0019 | Algorithm step 4, `Consistent`, property X1 |
| 0020 | Property X2 |
| 0021 | Property X3 |
| 0022 | Property X4 |
| 0023 | Property X7 |
| 0024 | `Health_Of`, "Connection to the voter" |
| 0025 | `Model_Coeff`, `Unit_Gain`, `Age_Frames`, `Max_Age_Frames`, `Observer_Params`, `Default_Params` |
| 0026 | `Predict` and "The model" (prediction line) |
| 0027 | Property O1 |
| 0028 | "The model" (correction line), "The correction cannot overshoot" |
| 0029 | Property O2, estimate part |
| 0030 | Property O2, age and initialisation part |
| 0031 | Guard G1, `Reference_Valid` |
| 0032 | `Reference_Of` |
| 0033 | Property O3, guards G2 and G3 |
| 0034 | "Steady-state bias" |
| 0035 | `Voter_Params` predicate, "A coupling rule that the type enforces" (ADR-011) |
| 0036 | `Default_Params`, `Initial_State`, `Voted` record |
| 0037 | "One frame, in order", `Global => null`, `Depends` of `Step` |
| 0038 | Property V1 |
| 0039 | Property V2 |
| 0040 | "The reference-aided case", property V3 |
| 0041 | Exclusion of the outlier from the health set after the aided frames |
| 0042 | Property V4, first part (the trust rule) |
| 0043 | "In particular a reference-aided frame is NOT trusted" |
| 0044 | Property V4, second part, and the anchoring of the observer |
| 0045 | Property V5 |
| 0046 | "Not covered here": duplex, unresolved |
| 0047 | Nothing usable: the lost case, as a behaviour |
| 0048 | `Voted.Check` and `Voted.Level`: the published evidence |

## 3. Statements

Method vocabulary and states are those of `HLR_CTL.md`. Evidence: GNATprove, 218 checks proved; `test_signal_mgmt`, 201 passed, 0 failed (owner's machine, `PSecAC.md` section 6.1). Test labels are check names in `test_signal_mgmt.adb`.

### 3.1 Parent package (`Fsac.Signal_Mgmt`)

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-SIG-0001` | A measurement shall be a Body_Rate value with a validity flag, and the readings of one measurement shall form a set with one entry per redundant sensor. The value shall be meaningful only when the flag is set. | Inspection, Test | Types `Reading`, `Reading_Set` (indexed by `Sensor_Id`, three sensors). MV-08 shows an invalid reading's value has no influence on the vote. | partly verified (notes 1, 2) |
| `HLR-SIG-0002` | A sensor shall be in exactly one of three health states: Healthy, Suspect or Failed. Suspect shall still be used. Failed shall be excluded for the rest of the flight; only a ground maintenance reset clears it. | Inspection, Proof, Test | Type `Sensor_Health`. MV-07, MV-06. The latch is proved in Cross_Check (0020) and run in XC-11, XC-13b. The ground-only reset has no ground/air state to test against (MD-06 tests `Reset` only). | partly verified (notes 1, 3) |
| `HLR-SIG-0003` | A sensor shall be usable only if its reading is valid and its health is not Failed. Voting shall be given usable sensors only and shall not judge whether a value is believable. | Inspection, Proof, Test | Expression function `Usable`. `Count_Usable` and every clause of the `Vote` postcondition are written in terms of `Usable`, and GNATprove proved them. MV-06a to MV-06c, MV-08. | verified (notes 1, 2) |
| `HLR-SIG-0004` | The redundancy level shall be Triplex for three usable sensors, Duplex for two, Simplex for one and Lost for none, ordered Lost below Simplex below Duplex below Triplex. The build shall fail if the number of sensors per measurement is not three. | Inspection, Proof, Test | `To_Level`, `Redundancy_Level`, `Compile_Time_Error`. Property M5 ties the level to `To_Level` (proved). MV-05a to MV-05h. The ordering comes from the literal order and is compared by no test in group MV (note 4). | partly verified (notes 1, 4) |

### 3.2 Mid-value select (`Fsac.Signal_Mgmt.Mid_Value_Select`)

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-SIG-0005` | The median of three readings shall be one of the three and shall lie between every pair of them. | Proof, Test | `Median3` postcondition. MV-01a to MV-01f, MV-02a to MV-02d, MV-03a to MV-03c. | verified (note 1) |
| `HLR-SIG-0006` | The midpoint of two readings shall lie between them, be their sum divided by two truncated toward zero, be the same for either order of arguments, and equal the common value when the inputs are equal. No overflow shall be possible. | Proof, Test | `Midpoint` postcondition states only "between". Truncation, symmetry and equal inputs are shown by MV-04a to MV-04i. The absence of overflow is a run-time check proved with the body. | partly verified (notes 1, 6) |
| `HLR-SIG-0007` | The vote shall report the number of usable sensors and the redundancy level that goes with it. A sensor that is valid and Suspect shall count; a sensor that is invalid or Failed shall not. | Proof, Test | Property M5. MV-05a to MV-05h, MV-06a to MV-06c, MV-07. | verified (notes 1, 7) |
| `HLR-SIG-0008` | With two or more usable sensors, for every pair of usable sensors the voted value shall lie between their two readings. | Proof, Test | Property M1. MV-09 (2744 cases). MV-05b to MV-05d show the duplex values 250, 200, 150. The contract does not say the duplex value is the midpoint; only the tests do (note 8). | verified (notes 1, 8) |
| `HLR-SIG-0009` | With three usable sensors the voted value shall be exactly one of the three readings. | Proof, Test | Property M2. MV-01, MV-05a, and the three-reading check of MV-09. | verified (note 1) |
| `HLR-SIG-0010` | With exactly one usable sensor the voted value shall be that sensor's reading. | Proof, Test | Property M3. MV-05e, MV-05f, MV-05g, MV-06c. | verified (note 1) |
| `HLR-SIG-0011` | With no usable sensor the voted value shall be 0 and the level Lost, and the caller shall not use the value. | Proof, Test | Properties M4 and M5. MV-05h. "The caller shall not use the value" is shown for the Voter by 0038 and 0047. | verified (notes 1, 9) |
| `HLR-SIG-0012` | The value of a sensor that is not usable shall have no influence on the vote, whatever the cause and wherever the sensor sits. | Test | Property M6. MV-08: 3 positions, 2 causes, 5 garbage values. Not a contract clause. | verified (notes 1, 10) |

### 3.3 Cross-check (`Fsac.Signal_Mgmt.Cross_Check`)

Proofs of the `Update` clauses are conditional on the precondition `Consistent (State, Params)` (note 11).

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-SIG-0013` | Two readings shall agree when they differ by no more than Threshold, and disagree otherwise. Threshold shall lie between 1 raw and the Body_Rate limit. Persistence shall lie between 1 and Max_Uncorrected_Frames (24). The difference shall be formed so that it cannot overflow. | Inspection, Proof, Test | Subtypes `Rate_Threshold`, `Persistence_Frames`; function `Differ` (run-time checks proved). XC-03a, XC-03b, XC-10a, XC-10c. **Default values 0.10 rad/s and 8 frames are placeholders** (ADR-009, not read). | partly verified (notes 1, 6, 12) |
| `HLR-SIG-0014` | With three usable sensors the decision shall be All_Agree when all three pairs agree, Located (that sensor) when exactly one sensor disagrees with both others and those two agree with each other, and Unresolved for any other pattern. | Test | XC-02, XC-03b, XC-04a to XC-04c (6 hard-over cases), XC-06a, XC-06b, XC-12. X4 says a located outlier disagrees with every other usable sensor, but **not that the other two agree with each other** (note 13). | partly verified (notes 1, 13) |
| `HLR-SIG-0015` | With two usable sensors the decision shall be All_Agree when they agree. When they disagree and the reference is valid and exactly one of them is close to it, the decision shall be Located (the other sensor). In every other case it shall be Unresolved. The reference shall be ignored when the pair agrees. | Test | XC-05a to XC-05f. The meaning of "close" is not stated in the specification (note 14). | partly verified (notes 1, 14) |
| `HLR-SIG-0016` | The decision shall be Insufficient exactly when fewer than two sensors are usable. A reading that is not valid shall take no part in the comparison, whatever its value. | Proof, Test | Property X6. XC-07, XC-08a, XC-08b. | verified (note 1) |
| `HLR-SIG-0017` | When the decision is Insufficient or Unresolved, the whole state shall be unchanged, including a partly filled counter. | Proof, Test | Property X5. XC-05c to XC-05e, XC-06a, XC-06b, XC-08a, XC-08b, XC-12. | verified (note 1) |
| `HLR-SIG-0018` | On All_Agree every usable sensor's disagreement counter shall go down by 1, with a floor of 0. On Located the outlier's counter shall go up by 1 and the other usable sensors' counters shall go down by 1. A sensor wrong more than half of the time shall be caught; a single glitch shall drain away. | Test | XC-04a, XC-09a, XC-09c, XC-09d. XC-09b shows the **documented limit**: a sensor wrong exactly half of the time is not caught. **No contract clause states the counter arithmetic** (note 15). | partly verified (notes 1, 15) |
| `HLR-SIG-0019` | A sensor shall be Healthy when its counter is 0, Suspect when it is above 0 and below Persistence, and Failed when it reaches Persistence. The state shall stay consistent after every update. | Proof, Test | `Consistent_One`, property X1. XC-01a, XC-04a, XC-04b, XC-10a to XC-10c, XC-13a. | verified (notes 1, 11) |
| `HLR-SIG-0020` | A sensor that is Failed shall be Failed in the next frame. A Failed sensor shall take no part in later comparisons. | Proof, Test | Property X2. XC-11a, XC-11b, XC-13b. | verified (note 1) |
| `HLR-SIG-0021` | A sensor shall become Failed only when the decision is Located, it is the located outlier, and its counter has reached Persistence. | Proof, Test | Property X3. XC-04b, XC-10a to XC-10c. | verified (note 1) |
| `HLR-SIG-0022` | A located outlier shall have been usable, and shall differ by more than Threshold from every other usable sensor. No sensor that agrees with another usable sensor shall be blamed. | Proof, Test | Property X4. XC-03b, XC-04a, XC-05a, XC-05b. | verified (note 1) |
| `HLR-SIG-0023` | The report shall flag a newly failed sensor exactly when some sensor changed to Failed in this frame. | Proof, Test | Property X7. XC-04a to XC-04c, XC-10a, XC-10c. | verified (note 1) |
| `HLR-SIG-0024` | The health values shall be available to the voter as a Health_Set, so that an exclusion decided in a frame takes effect in the same frame. | Inspection, Test | `Health_Of`. XC-01b. The same-frame exclusion through the Voter is 0037 (VT-03a, VT-03b). | partly verified (notes 1, 16) |

### 3.4 Observer (`Fsac.Signal_Mgmt.Observer`)

The proofs of O1 and O2 are stated **in terms of `Predict`**, whose own postcondition (P1 to P3) restates its body (note 17). They show how the update uses the prediction, not that the prediction is right.

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-SIG-0025` | The model coefficients A and B shall lie within plus or minus 2.0, the correction gain L between 0.0 and 1.0, and the maximum reference age between 1 and Max_Uncorrected_Frames (24) frames. | Inspection, Test | Subtypes `Model_Coeff`, `Unit_Gain`, `Max_Age_Frames`, record `Observer_Params`. OB-08 uses A = 2.0, OB-10 uses L = 1.0, OB-09 uses L = 0. **A, B, L and Max_Age 8 are placeholders** (note 12). | partly verified (notes 1, 12) |
| `HLR-SIG-0026` | The prediction shall be A times the estimate plus B times the previous surface command, in Q16 arithmetic, saturated and clamped to the Body_Rate range. | Test | `Predict`. OB-03, OB-04, OB-08, OB-12. **Also proof after v1.7:** the `Predict` postcondition, clauses P1 (the formula restated), P2 and P3 (sign from a zero estimate when B >= 0), 267 checks. P1 protects against edits, not against a wrong formula (note 17). | partly verified (notes 1, 17) |
| `HLR-SIG-0027` | When the measurement is trusted, the update shall mark the observer initialised, set the age to 0, and give an estimate that lies between the prediction and the measurement. | Proof, Test | Property O1. OB-02, OB-07c, OB-09, OB-10, OB-12a. | verified (notes 1, 17) |
| `HLR-SIG-0028` | When the measurement is trusted, the new estimate shall be the prediction plus L times (measurement minus prediction). With L = 0 the measurement shall not move the estimate; with L = 1 the estimate shall copy the measurement. | Test | OB-09, OB-10, OB-05. The contract says only "between" (0027) (note 18). | partly verified (notes 1, 18) |
| `HLR-SIG-0029` | When the measurement is not trusted, the new estimate shall be exactly the prediction, and the measurement shall have no influence. | Proof, Test | Property O2, estimate clause. OB-03, OB-06, OB-12b. | verified (notes 1, 17) |
| `HLR-SIG-0030` | When the measurement is not trusted, the initialisation flag shall be unchanged and the age shall go up by 1, stopping at its maximum of 24. | Proof, Test | Property O2, flag and age clauses. OB-03, OB-06a, OB-07a, OB-07b. | verified (note 1) |
| `HLR-SIG-0031` | The reference shall be valid only while the observer is initialised and its age is at most Max_Age. It shall become invalid exactly Max_Age + 1 untrusted frames after the last trusted one, and a trusted frame shall revive it. | Inspection, Test | `Reference_Valid`. OB-01a, OB-06a, OB-06b, OB-07b, OB-07c. Tested with **Max_Age = 8 only** (7 in VT-12); with Max_Age = 24 the age cap makes the reference valid forever (F-SIG-14, note 19). | partly verified (notes 1, 19) |
| `HLR-SIG-0032` | The estimate shall be available to the cross-check as a reference with a value and a validity flag. | Inspection, Test | `Reference_Of`. OB-11a, OB-11b. | verified (note 1) |
| `HLR-SIG-0033` | The estimate shall always lie inside the Body_Rate range, and the model shall hold no accumulating state besides the estimate, its age and its flag. | Proof, Inspection, Test | Property O3 (by the type of `Estimate`). Record `Observer_State`. OB-08. | verified (notes 1, 20) |
| `HLR-SIG-0034` | For a constant trusted measurement m the estimate shall settle at L times m divided by (1 minus (1 minus L) times A). With the placeholder values this is about 1.024 times m. | Analysis, Test | OB-05 (estimate between 20_300 and 20_700 for m = 20_000). | partly verified (notes 1, 21) |

### 3.5 Voter (`Fsac.Signal_Mgmt.Voter`)

Proofs of the `Step` clauses are conditional on `Cross_Check.Consistent (State.Check, Params.Check)` (note 11). The clauses call `Vote`, `Count_Usable` and `Health_Of`, whose own contracts are in 0007 to 0011 and 0024.

| ID | Statement | Method | Evidence | State |
| :--- | :--- | :-: | :--- | :-: |
| `HLR-SIG-0035` | A voter parameter set shall satisfy Persistence minus 1 not above Max_Age, so that the observer's reference outlives the time needed to exclude a sensor. A set that breaks it shall not be constructible. | Proof, Test | Dynamic predicate of `Voter_Params` (ADR-011). VT-13a to VT-13f (8/8, 8/7, 24/23, 1/1 accepted; 8/6 and 24/22 rejected), VT-12 (tightest legal set still excludes a sensor). The tests need `-gnata`. **The rule allows Max_Age = 24**, which defeats the age guard (note 19). | partly verified (notes 1, 19, 22) |
| `HLR-SIG-0036` | The voter shall provide a default parameter set and an initial state that are valid, and shall publish for each frame the value, the effective redundancy level, a validity flag, a trusted flag, an aided flag and the cross-check report. | Inspection, Test | `Default_Params`, `Initial_State` (expression functions), record `Voted`. Every VT test starts from them. VT-13a accepts the default set. | verified (note 1) |
| `HLR-SIG-0037` | In each frame the voter shall run in this order: the reference from the observer, the cross-check, the vote on the updated health, the duplex refinement, the trust decision with observer update, and publication. A health change shall take effect in the frame it is decided. The step shall read and write nothing but its arguments. | Proof, Test | `Global => null` and `Depends` of `Step` (proved). Property V2 is stated with `Health_Of (State.Check)`, the health **after** the update. VT-03a, VT-03b (sensor 3 fails at the 8th located frame and the value is already the midpoint of the other two), VT-05b, IT-02. The order of the six steps is not a clause (note 23). | partly verified (notes 1, 23) |
| `HLR-SIG-0038` | The published validity shall be true exactly when the level is not Lost, and a Lost level shall carry the value 0. | Proof, Test | Property V1. VT-08, VT-01a. | verified (note 1) |
| `HLR-SIG-0039` | When the reference did not choose the value, the published level and value shall be exactly those of the vote on the updated health. | Proof, Test | Property V2. VT-01a, VT-02 (frames 1 to 7), VT-03b, VT-04, VT-07, VT-09. | verified (notes 1, 24) |
| `HLR-SIG-0040` | When the cross-check has located an outlier among two usable sensors with the help of the reference, and the outlier is still usable, the voter shall publish the other sensor's reading at once, with level Simplex and the aided flag set, without waiting for the persistence time. | Proof, Test | Property V3 states the consequence: if aided, the level is Simplex, the decision was Located, and the value is the reading of a usable sensor other than the outlier. VT-05 (seven aided frames), VT-05b, VT-11 (6 position cases). **Also proof after v1.8:** property V6 says when the aided flag is set, in terms of the published report (note 24). | partly verified (notes 1, 24) |
| `HLR-SIG-0041` | The outlier of an aided frame shall be excluded from the health set when its counter fills, after Persistence located frames, and it shall stay excluded. | Proof, Test | Cross-check properties X2, X3 (0020, 0021) and V5. VT-05b (excluded at the 8th located frame), VT-06 (afterwards one source, not aided), VT-11, VT-12. | verified (note 1) |
| `HLR-SIG-0042` | A frame shall be trusted only when three sensors were usable before the frame and the decision is All_Agree or Located, or when two sensors were usable before the frame and the decision is All_Agree. Every other frame shall be untrusted. | Proof, Test | Property V4, first part, counted on the health **before** the update. VT-01a, VT-02, VT-09a (three usable, unresolved: not trusted), VT-09b (one usable), VT-09c (two agreeing: trusted). | verified (note 1) |
| `HLR-SIG-0043` | A reference-aided frame shall not be trusted, and a duplex miscompare shall not be trusted, so that the observer is never corrected by evidence that depends on itself. | Proof, Test | Follows from V4 (the aided case is two usable sensors with decision Located, which V4 does not trust). VT-05 (trusted false in seven aided frames), VT-07. | verified (note 1) |
| `HLR-SIG-0044` | A trusted frame shall leave the observer initialised with age 0. An untrusted frame shall let the observer age. A bad sensor shall not drag the observer toward it. | Proof, Test | Property V4, second part. VT-01b, VT-10a to VT-10c (age 0, then 1, then reset), VT-02b (the estimate stays below 2_000 while sensor 3 reads 40_000). The ageing on untrusted frames is the Observer's property (0030), shown here by VT-10b only. | verified (notes 1, 25) |
| `HLR-SIG-0045` | After every frame the cross-check state shall be consistent, and a sensor that was Failed before the frame shall be Failed after it. | Proof, Test | Property V5. VT-03a, VT-05b, VT-06; the underlying properties are 0019 and 0020 (XC-13a, XC-13b over 3000 random frames). No random test runs through the Voter. | verified (note 1) |
| `HLR-SIG-0046` | With two usable sensors that disagree and no usable reference, or a reference far from both, the voter shall publish the midpoint, report the cross-check decision Unresolved, and mark the frame untrusted and not aided. | Test | VT-07 (values 1000 and 21_000, observer never initialised: value 11_000, Duplex, Unresolved, not aided, not trusted). The contract only says it is published with `Check.Result` as given (header "Not covered here"). The case of a reference far from both has no test in group VT. | partly verified (notes 1, 26) |
| `HLR-SIG-0047` | With no usable sensor the voter shall publish the value 0, the level Lost, an invalid result, the decision Insufficient and an untrusted frame. | Proof, Test | VT-08. Properties V1 and V4 (a count of 0 is never trusted). The decision Insufficient is the cross-check property X6 (0016). | verified (note 1) |
| `HLR-SIG-0048` | The published level shall be the number of independent sources the value rests on, and the cross-check report of the frame shall be published with it, so that the mode logic can react. | Inspection, Test | Record `Voted` (Level, Check). VT-05 (Simplex in an aided frame although two sensors are usable), VT-02 (Check.Result Located, level Triplex), IT-02b (the mode latches Degraded_1), IT-04 (Fail_Passive from Lost frames). The mode logic that consumes it is `HLR-MOD`, not yet written. | partly verified (notes 1, 27) |

## 4. Notes

**Note 1: what "verified" and "tested" mean here.** The contract was proved and the check passed in the run of `PSecAC.md` section 6.1. It does not mean the statement is the right requirement.

**Note 2: what was read.** `Vote`, `Count_Usable` and `To_Level` are seen together in a specification, so 0003 and 0007 rest on a proof, not only on tests. No body was read.

**Note 3: where the latch is.** The parent does not enforce the latch. It is enforced and proved in `Cross_Check` (0020). 0002 stays partly verified only for the ground-only reset.

**Note 4: the ordering.** It follows from the literal order. No test in group MV compares two levels with `<`. The mode logic that uses it was not read.

**Note 5: how the IDs were split.** The headers give one block per package. I split each block among the properties and algorithm steps (section 2). If an ADR or the compliance record numbers them differently, the statements must be withdrawn and replaced (rule I-1).

**Note 6: under-specified postconditions.** `Midpoint` says only "between". `Differ` is exact, but the tests reach it only through `Update`.

**Note 7: written for three.** `Count_Usable` sums three terms. The parent's compile-time check keeps it consistent with `Sensors_Per_Measurement`.

**Note 8: duplex.** Property M1 allows any value between the two. "Midpoint" is test-only.

**Note 9: "the caller must not use it".** `Vote` cannot enforce it. The value 0 and level Lost are the signal, and the Voter publishes an invalid result (0038, 0047).

**Note 10: M6 rests on 30 executions.** The proof does not cover it.

**Note 11: the precondition.** Every proof of an `Update` or `Step` clause assumes `Consistent`. If the caller changes Persistence between frames, the state may stop being consistent. Nothing re-bases it, unlike `Rebase` in the damper. Finding F-SIG-9.

**Note 12: placeholders.** Threshold (6_554), Persistence (8), A, B, L and Max_Age are starting values. The Observer header says to replace A, B and L with values from `models/plant_6dof/`, which does not exist. The limit 24 comes from `Max_Uncorrected_Frames`, declared outside the files I have read.

**Note 13: the three-sensor decision is mostly test-only.** A body that returned Located for the pattern (0, 20000, 40000) would break only XC-06b.

**Note 14: "close to the reference".** The specification does not define "close". The tests are consistent with Threshold, but I infer that from the numbers.

**Note 15: the bucket is not in the contract.** A body that never decremented would pass the proof and be caught by XC-09. No test isolates "the others go down on Located" (F-SIG-10).

**Note 16: the voter link.** The same-frame exclusion is a Voter property (0037).

**Note 17: what the `Predict` contract shows.** O1 and O2 say the update follows `Predict`. They do not say `Predict` computes A times the estimate plus B times the command. **[rev 6]** `Predict` now has a postcondition (P1 to P3, proved, 267 checks), so a `Predict` that always returned 0 now fails the proof. P1 restates the body and shares its author, so it does not show the formula is the right airframe model. Finding F-SIG-12, closed in part.

**Note 18: the correction formula is test-only.** The contract allows any estimate between the prediction and the measurement. OB-09 and OB-10 pin the ends of L, and OB-05 the middle with a wide tolerance.

**Note 19: validity at the age cap.** `Age` saturates at `Age_Frames'Last` (24). `Max_Age` may be up to 24. With `Max_Age = 24` the test `Age <= Max_Age` is true after any number of untrusted frames, so the reference never expires. Reading the Voter confirms nothing prevents it: its predicate is `Persistence - 1 <= Max_Age`, and 24 satisfies it for every Persistence from 1 to 24. This is a reading of the specifications, not a test result. Tests use Max_Age 8 and 7 and the predicate tests stop at 24/23. Finding F-SIG-14.

**Note 20: what "no accumulating state" shows.** `Observer_State` has three fields. The age is a counter, not a model state. G3 holds by reading the record.

**Note 21: the bias formula.** From the update, with a constant trusted measurement m, E = L*m / (1 - (1 - L)*A). For A = 1.01 and L = 0.3 this gives 1.0239 times m, about 20_478 for m = 20_000. The test accepts 20_300 to 20_700, about 1 percent either side. Truncation adds a small error that the analysis ignores.

**Note 22: the predicate and `-gnata`.** VT-13 builds a record with an illegal combination and expects an assertion failure. That happens only when the build uses `-gnata` (the header of the test file says so). In a build without it, the rule is enforced only by GNATprove at the construction sites, which were not read.

**Note 23: order of the six steps.** The header lists six steps. The contract fixes only their effects: the vote uses the updated health (V2) and the trust rule uses the health before (V4). A body that swapped, say, steps 4 and 5 would pass the proof if the effects stayed the same. Tests VT-03 and VT-05 show the effects.

**Note 24: when the value is aided.** Property V3 constrains an aided output. **[rev 7]** Property V6 (proved, 267 checks) says the output is aided exactly when two sensors are usable after the update, the decision is Located and the located outlier is still usable. A body that never aided now fails the proof (tried once with aiding disabled: the postcondition was not proved). V6 is stated on the published report: the Voter's postcondition does not say that `Output.Check` is what `Cross_Check.Update` found, so a body that reported Unresolved and did not aid could still pass, and only tests would fail. Nothing here shows that the reference picks the right sensor. Finding F-SIG-16, closed in part.

**Note 25: what VT-10 shows.** The ageing of the observer is the Observer's property, proved in 0030. VT-10 shows the Voter feeds it correctly in sequence.

**Note 26: the unresolved duplex.** The header says this case "may be wrong by half the gap" and leaves it to the mode logic. 0046 states what the Voter does. Whether the mode logic reacts is an `HLR-MOD` matter (MD-02b, MD-04c, not yet written up).

**Note 27: the effective level.** The Voter publishes the number of independent sources, not the number of sensors that are not Failed. Mode logic depends on that distinction. VT-05 is the only test where the two differ.

## 5. Obligations with no statement yet

| Obligation | Where it comes from | Evidence today |
| :--- | :--- | :--- |
| No loops; a fixed number of comparisons; WCET independent of data | MVS and Cross_Check headers, "Timing shape" | Bodies not read; not measured (`FHA.md`, FHA-OI-4). The Observer and Voter headers have no timing section |
| Building blocks reused by the cross-lane consensus of the three LRUs | MVS header | The consensus (CCDL) does not exist |
| The data flow Platform_Ports, Cross_Check, Mid_Value_Select, Damper holds in the integrated build | Parent header diagram | IT-01 to IT-04 exercise Voter, Modes and Damper; Platform_Ports is not in the campaign |
| A maintenance reset clears a Failed latch only on the ground | Parent header, Failed | No ground/air state exists |
| A wrong observer can never exclude a sensor on its own | Cross_Check and Observer headers | Follows from 0015 and 0022; tested with a wrong reference against a good pair only in XC-05f |
| Persistence and Threshold values come from the sensor error budget and FDIR timing analysis | Cross_Check header, ADR-009 | `FDIR_timing_analysis.md` exists (per the handoff); not read |
| A, B and L come from the plant identification | Observer header | `models/plant_6dof/` does not exist |
| The command passed to the voter is the one of the previous frame | Observer `Update` comment, Voter `Cmd_Prev` | A caller rule; the campaign passes `DS.Last_Cmd` |
| The mode logic treats an unresolved duplex as a degradation event | Voter header, "Not covered here" | `HLR-MOD`, not yet written |
| The voter is called once per frame, after the sensor bridge and before the damper | Voter header | A partition schedule matter (P2); not built |

## 6. Findings

| ID | Finding | Suggested action |
| :-: | :--- | :--- |
| F-SIG-1 | The parent has no direct test of `Usable` or `To_Level`. | Add checks for the four `(Valid, Health)` cases and `To_Level` for 0 to 3 |
| F-SIG-2 | The headers cite `HLR-SIG-0001 .. 0004`, `0005 .. 0012`, `0013 .. 0024`, `0025 .. 0034` and `0035 .. 0048` as ranges; the IDs now exist individually. | Cite them one by one when the files are next edited |
| F-SIG-3 | The header of `test_signal_mgmt.adb` cites `HLR-SIG-0005 .. 0048` and `HLR-MOD-0001 .. 0016` as ranges. Group IT cites `HLR-SIG-0035`. In this file 0035 is the coupling predicate; the campaign shows 0037, 0040 and 0048 (finding F-SIG-17). | Review when the headers are edited |
| F-SIG-4 | `Reading.Value` is "meaningful only when Valid", but nothing prevents reading it when invalid. | Keep MV-08 as the evidence; consider a contract on consumers |
| F-SIG-5 | The check name of MV-06b says "invalid 2 handled by health only", but sensor 2 is valid and Healthy in that call. It checks only the level. | Rename it, or add the value 944 as an expected result |
| F-SIG-6 | `Midpoint` is under-specified and the duplex midpoint is test-only. | Strengthen the postcondition, or say in the header that tests are the evidence |
| F-SIG-7 | MV-08 checks 30 combinations; M6 is not in the contract. | Leave, or add a clause and rerun GNATprove |
| F-SIG-8 | The three-sensor decision, the two-sensor reference rule and the bucket arithmetic have no contract clause (notes 13, 14, 15). | Add postcondition clauses and rerun GNATprove, or accept tests as the evidence |
| F-SIG-9 | The precondition `Consistent` can be broken by changing Persistence between frames (note 11). | Decide whether Persistence is fixed per flight; or add a re-base procedure |
| F-SIG-10 | No test isolates "the other sensors' counters go down on Located" (note 15). | Add one: sensor 3 Suspect at count 2, sensor 2 located for one frame, expect sensor 3 at count 1 |
| F-SIG-11 | `Persistence_Frames` and `Age_Frames` both rely on `Max_Uncorrected_Frames`, declared in a file I have not read. | Cite its location when `fsac.ads` is read |
| F-SIG-12 | `Predict` has no postcondition (note 17). | **Closed in part after v1.7:** `Predict` has clauses P1 to P3 (proved). Remaining: the formula is the body restated, and the header comment should be updated to cite them |
| F-SIG-13 | The header says the tests pin the 1.024 bias. OB-05 pins it to about 1 percent (note 21). | Tighten the bounds around 20_478, or reword the header |
| F-SIG-14 | With `Max_Age = 24` the reference never expires, and the Voter's coupling rule allows it (note 19). No test uses it. | Restrict `Max_Age_Frames` to 1 .. 23, or let the age saturate at 25; add a test with the largest legal Max_Age |
| F-SIG-15 | The header comment on `Predict` writes "a * estimate" in lower case. | Change to "A * estimate" when the file is next edited |
| F-SIG-16 | No clause said when `Aided` shall be true (note 24). | **Closed in part after v1.8:** V6 added and proved. Remaining: the postcondition does not tie `Output.Check` to the cross-check result |
| F-SIG-17 | Group IT cites `HLR-SIG-0035` and `HLR-CTL-0020` in its header (F-SIG-3). Under this file IT shows 0037, 0040, 0048 and the damper law. | Change the header citation after saving |
| F-SIG-18 | No random test runs through the Voter (note 25 on VT-10, and 0045). XC-13 randomises the Cross_Check only. | Add a randomised Voter test over arbitrary readings and health, checking V1 and V5 |
| F-SIG-19 | VT-02 and VT-03 do not check the aided flag; they rely on the level being Triplex to show it was not aided. | Add `not O.Aided` to VT-02 and VT-03b |
| F-SIG-20 | The Voter header says "the mode logic treats that as a degradation event". The Voter test file checks nothing about that; the mode tests are in MD. | Cite the MD checks when `HLR_MOD` is written |

## 7. What this document does not cover

1. **The mode logic that consumes the Voter's output.** `fsac-modes.ads` was not read (`HLR-MOD`).
2. **Whether the median, the midpoint, the threshold, the persistence, the observer model and the coupling rule are right.** ADR-003, ADR-009, ADR-010 and ADR-011 are the decisions; this file did not read them.
3. **Timing.** Not measured.
4. **The bodies and target behaviour.** Host tests only.
5. **Independent review.** None.

## 8. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version: statements 0001 to 0004 from `fsac-signal_mgmt.ads`. |
| 2 | Statements 0005 to 0012 added from `fsac-signal_mgmt-mid_value_select.ads` and group MV. |
| 3 | Statements 0013 to 0024 added from `fsac-signal_mgmt-cross_check.ads` and group XC. |
| 4 | Statements 0025 to 0034 added from `fsac-signal_mgmt-observer.ads` and group OB. |
| 5 | Statements 0035 to 0048 added from `fsac-signal_mgmt-voter.ads` and groups VT and IT. The SIG range is complete. 0011 now verified (Voter evidence); 0024 points to 0037. Notes 19 and 22 to 27 added or rewritten; findings F-SIG-16 to F-SIG-20 added; F-SIG-3 and F-SIG-14 updated. |
| 6 | F-SIG-12 closed in part: `Predict` has a proved postcondition (P1 to P3). Evidence of 0026 updated; note 17 updated. No statement changed meaning. Text that still said `Predict` has no contract corrected. |
| 7 | F-SIG-16 closed in part: Voter property V6 (proved). Evidence of 0040, note 24 and F-SIG-16 updated. No statement changed meaning. |