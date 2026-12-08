# ADR-001: Three LRUs and the v1 consensus on LRU health

| Item | Value |
| :--- | :--- |
| File | `docs/02_system/architecture/adr/ADR-001-lru-redundancy-and-consensus-v1.md` |
| Status | **Proposed.** Written late: other files already cite ADR-001 and it did not exist |
| Requirements | `HLR-CON-0001 .. HLR-CON-0008` (placeholder IDs; no HLR file exists yet) |
| Cited by | `fsac.ads` (`Num_Lrus`), `fsac.adc` (fail-silent LRU), `fsac-types.ads` (`Lane_Id`) |

## 1. Context

What the repository already says (read from the files, not decided here):
- The FSAC has three LRUs, A, B and C, each with a command lane and a monitor lane (handoff, section 1).
- `Num_Lrus` is 3 (`fsac.ads`), `Lane_Id` has three literals (`fsac-types.ads`), and the last-chance handler must make a lane fail silent (`fsac.adc`).
- `Fsac.Modes` takes `Healthy_Lrus` (0 to 3) as an input and maps it: 3 healthy gives no demand, 2 gives Degraded_1, 1 gives Direct, 0 gives Fail_Passive.
- **Nothing produces `Healthy_Lrus`.** Every test passes the constant 3.

## 2. Decision (v1, taken on the owner's delegation: "whatever fits best for a v1")

| # | Decision |
| :-: | :--- |
| D1 | An LRU is **Healthy** or **Failed**. Failed is latched for the flight, like a sensor and like the mode (one-way). Only a ground reset returns it |
| D2 | Each frame every LRU publishes one report over the CCDL: a freshness flag (a valid frame arrived) and its surface command |
| D3 | **Silence.** An LRU whose report is not fresh for `Silent_Limit` consecutive frames becomes Failed |
| D4 | **Miscompare.** With all three LRUs Healthy and fresh, the median of the three commands is the reference. An LRU whose command differs from it by more than `Cmd_Threshold` for `Diverge_Limit` consecutive frames becomes Failed. With fewer than three fresh Healthy LRUs there is no reference, and no LRU is latched by miscompare |
| D5 | `Healthy_Lrus` is the number of LRUs that are not Failed. It feeds `Mode_Inputs` unchanged |
| D6 | The consensus is **Ada/SPARK**, in `Fsac.Consensus`, with the same contract style as `Fsac.Modes` and the cross-check. The CCDL driver that delivers the reports is a separate C unit, not written |
| D7 | Both persistence limits are at most `Modes.Lost_Limit`, checked at compile time, so a latched failure cannot arrive later than the passive reversion |

All numeric values are placeholders: `Silent_Limit` 4 frames (20 ms), `Diverge_Limit` 8 frames (40 ms), `Cmd_Threshold` 0.05 of full travel (3277 raw, the same as the placeholder rate limit).

## 3. Consequences

- **The latch has no way back.** One bad moment never degrades the aircraft for a flight, only a persistent one (D3, D4), as with sensors.
- **After one LRU fails there is no miscompare latching** (D4). Two commands cannot say which one is wrong. This matches `Unresolved` in the sensor cross-check. A second silent LRU is still caught.
- **A common-mode fault is invisible.** Three LRUs running the same wrong software agree with each other. No consensus can catch it. It needs dissimilar monitors, which this project does not have.
- **The chain from consensus to mode is short and testable.** `Healthy_Count` feeds `Mode_Inputs`, and the existing unit tests of `Demand` and the latch apply unchanged.
- **The report content is an assumption.** The real CCDL frame (what is sent, how it is authenticated) is `ICD_ccdl.md`, which does not exist. D2 may change.

## 4. What this decision does not cover

1. The CCDL link, its timing, its authentication, and what happens to a frame lost in transit.
2. Which of the three LRUs drives the surface. Output voting, the actuator side and fail-silent shutdown of a Failed LRU are not designed.
3. Monitor-lane comparison inside one LRU.
4. Whether the placeholder limits are right.
5. Any claim beyond a learning project.

## 5. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version: records the existing facts and the v1 decisions D1 to D7. |