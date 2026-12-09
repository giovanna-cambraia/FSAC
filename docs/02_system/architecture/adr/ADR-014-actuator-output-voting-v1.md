# ADR-014: Actuator side, output voting and tracking monitor (v1)

| Item | Value |
| :--- | :--- |
| File | `docs/02_system/architecture/adr/ADR-014-actuator-output-voting-v1.md` |
| Status | **Proposed.** v1, taken on the owner's delegation: "whatever fits best for v1, but leave room for real behavior" |
| Requirements | `HLR-ACT-0001 .. HLR-ACT-0008` (placeholder IDs; no HLR file exists yet) |
| Builds on | ADR-001 (LRU consensus), ADR-012 (mode logic), `ICD_ccdl.md` |

## 1. Context

What the repository already says:
- `Fsac.Consensus` yields `Healthy_Count` and a health per LRU, from the reports `{Fresh, Cmd}` of ICD_ccdl.
- `Fsac.Modes` takes `Actuator_Degraded` as an input. It is False in every test, and nothing produces it.
- `fsac.adc` says a failed lane must fail silent through the FPGA output-enable register.
- Nothing combines the three LRU commands into one surface command.

## 2. Decision (v1)

| # | Decision |
| :-: | :--- |
| D1 | A **usable** command is one from an LRU that is Healthy (after this frame's consensus update) and whose report is Fresh |
| D2 | Voting: 3 usable gives the median; 2 usable gives the midpoint (truncated toward zero); 1 usable gives that command; 0 usable gives no valid command, and the caller holds the last one |
| D3 | Every LRU computes the vote itself. The voted value is what each healthy LRU would drive |
| D4 | `Drives (Health, I)` is True only for a Healthy LRU. A Failed LRU is fail-silent: its output enable is off |
| D5 | **Actuator monitor.** The tracking error is `|commanded - feedback|`. A frame is bad if the feedback is invalid or the error exceeds `Track_Threshold`. `Track_Limit` consecutive bad frames latch `Degraded` |
| D6 | A hardware fault flag from the actuator latches `Degraded` at once. v1 has no source for it, so it is an input that tests set by hand |
| D7 | `Degraded` is latched one-way for the flight, like a sensor, an LRU and the mode. Only a ground reset clears it |
| D8 | `Track_Limit` is at most `Modes.Lost_Limit`, checked at compile time |
| D9 | The order inside one frame is: consensus update, vote, command to the damper, monitor update with the previous feedback, then `Modes.Update` |

Placeholders: `Track_Threshold` 0.20 of full travel (13 107 raw), `Track_Limit` 10 frames (50 ms).

## 3. Consequences

- **The vote reuses the consensus.** After F-CON-4 (a three-way split latches both outer LRUs) only the middle LRU is usable, so the vote follows it.
- **With two usable LRUs the midpoint can be wrong by half their gap.** Nothing latches a miscompare below three LRUs (F-CON-2). The midpoint is the least bad v1 rule and the one place a real policy would change (F-ACT-1).
- **The three LRUs may vote on different inputs.** If a CCDL frame is lost on one link only, two LRUs can compute different votes and drive different values. This design does not fix that. A real aircraft sums or votes at the actuator (F-ACT-2).
- **The threshold must be above the normal lag.** The command moves at most `Rate_Limit` per frame, and a real actuator lags it. With no plant model, 0.20 is a guess and a real value needs the lag (F-ACT-3).
- **Invalid feedback counts as bad tracking.** A feedback sensor that fails would degrade the mode after 10 frames, which is conservative.

## 4. What this decision does not cover

1. The physical actuator, its feedback sensor, its dynamics and its rate limit.
2. Summing or voting at the actuator, and what a surface does when the LRUs disagree.
3. The output-enable register and the BSP.
4. A second feedback channel, and the three LRUs' monitors agreeing on `Degraded`.
5. Whether the placeholders are right.

## 5. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version: decisions D1 to D9. |