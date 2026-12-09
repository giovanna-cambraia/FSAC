# FSAC: Interface Control Document, CCDL (cross-channel data link)

| Item | Value |
| :--- | :--- |
| File | `docs/04_interface/ICD_ccdl.md` |
| Revision | 1 (v1 placeholder) |
| Links | LRU A, B and C, each to the other two |
| Used by | `Fsac.Consensus` (`Lru_Report`), ADR-001 |
| Status | **Illustrative placeholder.** The frame, the sizes and the timing are chosen so the consensus can be specified and tested. They are to be replaced by the real link data. The *rules* (sections 3 to 5) do not depend on the field sizes |
| Derived from | `ADR-001`, `fsac-consensus.ads`, `PSecAC.md` (threat IDs only), the sensor CRC rule of `fsac_hsi_sensor.h` |
| Not read | `security_architecture.md`, `TARA.md`, `ICD_mission_bus.md` |

## 1. Purpose

Each LRU computes its own surface command. Every minor frame (5 ms) it sends that command to the other two LRUs and receives theirs. What arrives is turned, per sender, into one `Lru_Report` for `Fsac.Consensus`: a **Fresh** flag and a command. Nothing else crosses this link in v1.

## 2. What is decided and what is not

| Decided here (v1) | Not decided |
| :--- | :--- |
| One frame type, 14 bytes, one per LRU per minor frame | The physical layer, line coding, and the real timing window |
| Fresh is decided by the **receiver**, by the checks of section 4 | Clock synchronisation between LRUs (the frame number check assumes it, section 6) |
| The published command is the one the LRU issued in the **previous** frame (as in the integration tests) | Whether the real exchange gives the current frame |
| A bad frame can only make a report not fresh and move one counter | Authentication of the sender (section 5, finding F-CCDL-1) |

## 3. Frame format (PLACEHOLDER, little endian)

| Offset | Size | Field | Meaning |
| :-: | :-: | :--- | :--- |
| 0 | 1 | `lru_id` | Sender: 1, 2 or 3 (`Lru_Id`) |
| 1 | 1 | `version` | Frame version, 1 |
| 2 | 4 | `frame` | Sender's minor-frame number (`Frame_Count`) |
| 6 | 4 | `cmd` | Surface command, signed Q16 raw, range -65 536 .. +65 536 (`Surface_Cmd`) |
| 10 | 2 | `reserved` | Must be 0 |
| 12 | 2 | `crc16` | CRC-16/CCITT-FALSE over bytes 0 to 11 (the same algorithm as the sensor mailbox; reuse is a placeholder) |

Total length 14 bytes. A frame of any other length is rejected.

## 4. Receiver rules

Each LRU receives from two senders per frame and keeps one report per sender.

| Rule | Statement |
| :-: | :--- |
| R-1 | **Default deny.** A frame becomes a fresh report only if it passes every check below, in this order. The first failure wins, so the reported cause is stable |
| R-2 | Order of checks: (1) length is 14; (2) CRC is correct; (3) `version` is 1; (4) `lru_id` is one of the two other LRUs; (5) `frame` equals the receiver's current minor frame; (6) `reserved` is 0; (7) `cmd` is inside -65 536 .. +65 536 |
| R-3 | A frame that fails any check produces **no** fresh report. The report of that sender for this frame is `Fresh = False`, and its `cmd` is not used |
| R-4 | At most one frame per sender per minor frame is accepted. A second valid frame from the same sender in the same frame is rejected and counted |
| R-5 | A rejection moves exactly one counter (one per check, plus one for R-4). Counters saturate and never wrap |
| R-6 | If no frame from a sender arrives in a frame, its report is `Fresh = False`. This is the silence that `Fsac.Consensus` counts |
| R-7 | The LRU's own report is built locally: `Fresh = True` and `cmd` equal to the command it publishes. It does not travel over the link |
| R-8 | The receiver never reads a frame outside the 14 bytes and never writes outside its report buffer |

## 5. Security notes

| Item | Statement |
| :--- | :--- |
| Governing principle | A security reaction must never reduce the flight-critical function (`PSecAC.md`, section 10). On this link, a bad frame is dropped and counted, and nothing else |
| Threats | `PSecAC.md` lists "authenticated CCDL frame tests" against T-15 and T-16. Their content was not read here |
| Authentication | **None in v1.** The CRC detects corruption, not forgery |

**Finding F-CCDL-1.** The rule "a bad frame only makes a report not fresh" is not harmless here, because silence is itself a latching trigger. Four rejected or missing frames in a row (`Silent_Limit`) latch that LRU as Failed for the rest of the flight. A forged or flooded frame stream that makes the receiver reject the real sender's frames, or that races it, can therefore cause a failure. The latch is the design's rule, not an error, but it means this link is an availability path for the whole mode logic. This is the opposite of the governing principle, and only authentication and a per-sender receive window can close it. v1 does not.

## 6. Assumptions and open items

| ID | Item |
| :-: | :--- |
| OI-1 | Clock synchronisation. R-2 (5) assumes the three LRUs agree on the minor-frame number. No synchronisation protocol exists. A skew of one frame makes every frame from the other LRU fail check 5, and the LRU would be latched silent |
| OI-2 | The real command latency. The tests publish the previous frame's command. If the real link delivers the current frame, `Consensus` compares commands from the same frame and the threshold may be tighter |
| OI-3 | Authentication and anti-replay (F-CCDL-1) |
| OI-4 | The real physical layer, rate and error behaviour. A real link also loses frames, so `Silent_Limit` and the CRC need a loss analysis |
| OI-5 | Whether the link is point to point or a bus. v1 assumes each LRU hears each other directly |
| OI-6 | The log. Rejection counters are kept here, and the log partition (P8) does not exist |

## 7. Requirements and evidence

No requirement IDs are assigned by this document. `ADR-001` cites `HLR-CON-0001 .. 0008`. The rules R-1 to R-8 have **no implementation and no test**: no CCDL driver exists, and `Fsac.Consensus` takes `Lru_Report` as its input. Every rule here is `written`.

## 8. What this document does not cover

1. The driver, the real link and its timing.
2. How the three LRUs agree on the frame number.
3. Output voting and which LRU drives the surface.
4. Any claim of certification.

## 9. Revision history

| Revision | Change |
| :-: | :--- |
| 1 | First version: frame, receiver rules, one finding, six open items. |