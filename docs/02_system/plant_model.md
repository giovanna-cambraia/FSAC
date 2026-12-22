# FSAC: Plant Model (pitch-rate, placeholder)

| Item | Value |
| :--- | :--- |
| File | `docs/02_system/plant_model.md` |
| Revision | 4 |
| Purpose | A small integer plant that lets the real damper be run in a closed loop, to give first numbers for FC-16 (lower gain margin), F-INT-1 and F-ACT-3 |
| Consumers | `FHA.md` (FHA-OI-1), `known_limits_v1.md` (L-4), `verification/mil/` (not yet written) |
| Status | **Design note. No code exists yet. Every coefficient is invented. Not an airframe model** |

## 1. Why this exists

The campaign shows the damper keeps its contract and matches a model of its own law. It does not show that the loop is stable. FHA-OI-1 says the lower gain margin of the pitch loop is not computed, so the 0.70 and 0.50 mode scales of ADR-012 have no support. This model is the smallest thing that can show a loop diverging or holding.

## 2. States, input, equations

States: angle of attack `alpha` and pitch rate `q`, both Q16.16. Input: the surface command `delta` from the damper (`Surface_Cmd`, +-1.0 full travel). Frame period `dt` = 5 ms.

```
alpha[k+1] = alpha[k] + dt * ( q[k]  -  Za * alpha[k] )
q[k+1]     = q[k]     + dt * ( Ma * alpha[k] + Mq * q[k] + Md * delta[k-1] )
```

`delta[k-1]` is the command issued one frame earlier (the one-frame lag the integration tests already use). The damper's measurement input is `q[k]`.

**Sign convention.** A positive command increases `q` (Md > 0). With the damper's error e = q_cmd - q_meas, that is negative feedback. The conversion to a real elevator sign is outside this model, as in the damper header.

## 3. Placeholders (all invented)

| Symbol | Value | Meaning |
| :-: | :-: | :--- |
| Za | 1.0 /s | angle-of-attack damping |
| Mq | -1.0 /s | pitch damping |
| Ma | +4.0 /s^2 | static instability (positive = unstable) |
| Md | +8.0 /s^2 per unit command | control effectiveness |
| dt | 328 raw | 5 ms. The exact value is 327.68, so dt is 0.098 percent long |

Open loop, the continuous poles are +1 and -3 /s: one unstable pole, doubling time about 0.69 s. The values come from no aircraft and no source.

## 4. Integer rules

1. Every product is `Mul_Q`: product in 64 bits, divided by 65536, truncated toward zero, saturated to +-(2^31 - 1). Every sum is `Add_Sat`. The semantics are copied from `reference_model.py`, which matches the Ada on 24 000 frames.
2. A state that saturates is a finding, not a result. The run reports it and stops.
3. Runs are deterministic. A run is identified by its parameters, its input file and the sha256 of its output trace.

## 5. Runs this model is for

| # | Run | Shows |
| :-: | :--- | :--- |
| P-1 | Open loop, command zero, `alpha0` = 6554 raw, 400 frames (`verification/mil/plant_model.py`) | the unstable mode grows. Pass: the integer run is within 2 percent of the same recursion in floats at frames 100, 200, 280 and 400, and the float run within 1 percent of the analytic mix of section 6. **Run, passed.** Trace sha256 `ce4df66a5e112e284a18f0f27d2d8579e16e7bd44b45d917a1c265fd46003615`. Gaps found: 0.08 to 1.28 percent (integer against float), 0.19 to 0.31 percent (float against analytic) |
| P-2 | The real damper in the loop, nominal Kq, via a vector file | the loop holds, and the surface stays inside the damper limits |
| P-3 | Kq scaled down until the loop diverges | a first lower gain margin (FC-16), to compare with the mode scales 0.70 and 0.50 |
| P-4 | A mode change as in `test_chain` | the response to the 9831 and 6553 raw surface steps (F-INT-1) |
| P-5 | A tracking-threshold run with a lagged feedback | how often the monitor threshold of 13 107 raw would trip (F-ACT-3) |

### 5.1 Results of P-2 to P-4 (read, not margins)

All with the placeholders of section 3, the one-frame lag, and `alpha0` = 6554 unless stated. Programs: `test_plant_loop.adb` (P-2, P-3), `test_plant_modes.adb` (P-4). Neither is in the campaign yet.

- **P-2.** The Ada plant reproduces the P-1 trace bit for bit (alpha 23838, q 47676 at frame 400). The real damper at Kq 2.0 holds: alpha falls to 1011 at frame 400, peak command 2828 raw, so no limit was reached.
- **P-3 (full ADR-012 profile scaled by s: Kq, Ki_Dt, Out_Limit, Rate_Limit).** At 400 frames every scale from 100% to 10% looked stable and 5% diverged. The 2000-frame run corrected that: 20% and 15% keep falling (alpha 469 and 1651 at frame 2000), 10% fell then rose slightly (4701 at 1000, 4758 at 2000, **unresolved**), 5% diverges (12335, 162576, 23297064 at 400, 1000, 2000). No margin number is recorded. The hand estimate of section 6 (about 19 percent) did not match, and the reason is not established.
- **P-4 (Normal 1..30, Degraded_2 31..60, Direct from 61, 5 kPa, gains from `Schedule_Gain` and `Scaled_Params`).** The command steps at the mode changes are 454 and 389 raw at alpha0 6554, and 1814 and 1550 at alpha0 26214, against 9831 and 6553 in `test_chain`. `Rebase` clamped nothing. The open-loop figures are therefore an upper bound, reached only with the command on the old limit. A disturbance large enough to reach it was not tried. Alpha at frame 400 is 435 and 4355, so Direct converges.
- **P-5 (isolated version: the plant is driven by the unlagged command; a first-order integer lag N frames sits between command and fed-back surface; the real `Monitor_Update` compares them; threshold 13107, limit 10 frames).** Program `test_plant_actuator.adb`. Three initial alphas (6554, 26214, 52428, peak commands 2828, 11313, 22624 raw) and N = 1, 2, 4, 8, 16, 32 (5 ms to 160 ms). The peak gap grows with both the command size and N (N = 32: 1747, 6991, 13981). Degraded latched in one run of 18: alpha0 52428 with N = 32, at frame 22, longest bad run 12 frames. So on these placeholders the monitor tolerates a lag of at least 80 ms (N = 16) for commands up to 22624 raw, and trips at 160 ms with the largest command. The latching boundary was not bracketed. The loop is not physically consistent (the lagged surface does not act on the plant), so a consistent loop would give a different answer. F-ACT-3 stays open.

## 6. Hand estimate, and what P-1 checked

Starting from q = 0 is not the unstable eigenvector (q = 2 alpha). It is an equal mix of the unstable mode (q = 2 alpha, growth e^t) and the stable mode (q = -2 alpha, decay e^-3t), so alpha(t) = (alpha0 / 2) (e^t + e^-3t). Alpha reaches twice alpha0 near frame 280, not 138. P-1 checked this formula against the integer plant (section 5).

The Kq of 2.0 below is the `Params` value of `test_core.adb` (131 072 raw).


Ignoring the lag, the rate limit and the position limit, with u = Kq * e the closed-loop matrix is [[-Za, 1], [Ma, Mq - Md*Kq]]. It is stable when Za*(Md*Kq - Mq) > Ma. With these placeholders that is Kq > 0.375. The nominal test Kq of 2.0 would give a ratio of about 5, and the scales 0.70 and 0.50 would still be above the limit. The floor Min_Proportional_Gain (0.10) would be below it. The lag and the limits shrink the true margin, and this is why P-3 must be simulated. These figures are predictions to check, not results.

## 7. What this does not cover

1. Any real airframe. The coefficients are invented, so the margins say nothing about an aircraft.
2. Roll, yaw, coupling between axes, outer loops.
3. Actuator dynamics, sensor delay, noise, quantisation of the sensor, and flexible modes.
4. The gain schedule. Coefficients here do not vary with dynamic pressure or Mach number, so Kq is a constant.
5. Time-varying or nonlinear aerodynamics.
6. The 120 ms breakup limit. The model has no structure.
7. The plant and the damper model share an author.
8. **Truncation bias.** `Mul_Q` truncates toward zero, so every product loses up to 1 raw. At alpha0 = 656 the integer run fell 12.5 percent below the float run at frame 400; at 6554 the gap was 1.3 percent. Small states give a biased plant, so runs must use a state scale large enough that this stays small, and the gap must be reported with the result.

## 8. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version: two-state integer short-period model, placeholders, planned runs P-1 to P-5. |
| 2 | P-1 run and passed at alpha0 = 6554. Mode mix corrected (the doubling is near frame 280). Truncation bias added as limit 8. Source of Kq = 2.0 stated. |
| 3 | Results of P-2, P-3 (with the 2000-frame run) and P-4 recorded in section 5.1. 10 percent left unresolved. No margin recorded. |
| 4 | P-5 (isolated actuator lag) run and recorded in section 5.1. F-ACT-3 still open. The consistent version (lagged surface acting on the plant) is left for v3. |