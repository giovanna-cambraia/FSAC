--  ===========================================================================
--  FSAC - Flight Stability Augmentation Computer
--  ===========================================================================
--  File        : software/core_spark/src/actuator/fsac-actuator.ads
--  Package     : Fsac.Actuator  (specification only, no body yet)
--  Language    : Ada 2012 / SPARK 2014
--  Assurance   : DO-178C Software Level A (target), DO-333 formal supplement
--  SPARK_Mode  : On
--  Requirements: HLR-ACT-0001 .. HLR-ACT-0008 (placeholder IDs)
--  Decision    : ADR-014 (actuator side, v1)

--  PURPOSE
   -- three pieces that sit between the LRU consensus and the surface:
   --   Vote      one surface command from the commands of the usable LRUs
   --   Drives    whether an LRU is allowed to drive (a Failed LRU is silent)
   --   Monitor   decides Actuator_Degraded, which Fsac.Modes takes as an input

--  THE VOTE
   -- usable = Healthy (after this frame's consensus update) and Fresh
   --   3 usable   the median of the three commands
   --   2 usable   the midpoint of the two, truncated toward zero
   --   1 usable   that command
   --   0 usable   no valid command; the caller holds the last one
   -- with two usable LRUs the midpoint can be wrong by half their gap: nothing
   -- latches a miscompare below three LRUs (ADR-001, ADR-014 finding F-ACT-1)

--  THE MONITOR
   -- a frame is bad when the feedback is invalid, or the commanded and the
   -- fed-back positions differ by more than Track_Threshold. Track_Limit bad
   -- frames in a row latch Degraded. A hardware fault flag latches it at once.
   -- Degraded never returns during a flight; only Reset does (ground only)

--  PROPERTIES PROVED (when the body exists and GNATprove has run)
   --    A1  Vote counts its sources exactly, and is valid exactly when any exist.
   --    A2  With three sources the vote is the median.
   --    A3  The tracking counter counts consecutive bad frames and saturates.
   --    A4  Degraded is latched, set by a hardware fault at once, and set by
   --        Track_Limit bad frames in a row.

--  CHECKED BY TESTS (to be written with the body)
   --    the two-source and one-source values, no source, which LRU is usable
   --    in each combination, one bad frame latches nothing, the threshold edge

--  WHAT THIS DOES NOT COVER
   -- the actuator, its feedback sensor and dynamics, summing at the surface,
   -- the output-enable register, and the LRUs agreeing on Degraded.
   -- All numeric values are placeholders (ADR-014)

with Fsac.Types; use Fsac.Types;
with Fsac.Modes;
with Fsac.Consensus;

package Fsac.Actuator
  with SPARK_Mode => On
is

   use type Consensus.Lru_Health;

   --  Placeholders: the real values need the actuator lag (finding F-ACT-3)

   Track_Threshold : constant Q16 := 13_107;   --  0.20 of full travel
   Track_Limit     : constant := 10;           --  50 ms of bad tracking

   pragma Compile_Time_Error
     (Track_Limit > Modes.Lost_Limit,
      "A latched actuator fault must not arrive after the passive reversion");

   --  The vote

   subtype Source_Count is Natural range 0 .. Num_Lrus;

   type Voted_Command is record
      Valid   : Boolean;        --  False: no usable LRU, hold the last command
      Sources : Source_Count;   --  how many commands the value rests on
      Cmd     : Surface_Cmd;    --  0 when not Valid
   end record;

   function Usable
     (H : Consensus.Lru_Health;
      R : Consensus.Lru_Report) return Boolean is
     (H = Consensus.Healthy and then R.Fresh)
     with Global => null;

   function Usable_Count
     (H       : Consensus.Health_Array;
      Reports : Consensus.Report_Set) return Source_Count is
     ((if Usable (H (1), Reports (1)) then 1 else 0)
      + (if Usable (H (2), Reports (2)) then 1 else 0)
      + (if Usable (H (3), Reports (3)) then 1 else 0))
     with Global => null;
   --  Written out for three LRUs (Fsac.Consensus checks Num_Lrus = 3)

   function Vote
     (H       : Consensus.Health_Array;
      Reports : Consensus.Report_Set) return Voted_Command
     with
       Global => null,
       Post   =>
         --  A1: the sources are counted exactly, valid when there is one
         Vote'Result.Sources = Usable_Count (H, Reports)
         and then Vote'Result.Valid = (Vote'Result.Sources > 0)
         and then (if Vote'Result.Sources = 0 then Vote'Result.Cmd = 0)

         --  A2: with three sources the vote is the median
         and then
           (if Vote'Result.Sources = 3 then
              Vote'Result.Cmd =
                Consensus.Median
                  (Reports (1).Cmd, Reports (2).Cmd, Reports (3).Cmd));
   --  The two-source and one-source values are stated in the header and
   --  checked by tests, like the miscompare rule of Fsac.Consensus

   function Drives
     (H : Consensus.Health_Array;
      I : Consensus.Lru_Id) return Boolean is
     (H (I) = Consensus.Healthy)
     with Global => null;
   --  A Failed LRU is fail-silent: its output enable is off (fsac.adc).
   --  The register behind this belongs to the BSP, which does not exist

   --  The monitor

   type Monitor_Input is record
      Commanded      : Surface_Cmd;   --  the command issued to the surface
      Feedback       : Surface_Cmd;   --  the measured surface position
      Feedback_Valid : Boolean;       --  False: the feedback is not trusted
      Hw_Fault       : Boolean;       --  a fault flag from the actuator
   end record;

   type Monitor_State is record
      Track_Frames : Modes.Frame_Run;   --  consecutive bad frames
      Degraded     : Boolean;           --  latched for the flight
   end record;

   Initial_Monitor : constant Monitor_State :=
     (Track_Frames => 0,
      Degraded     => False);

   function Tracking_Bad (I : Monitor_Input) return Boolean is
     (not I.Feedback_Valid
      or else abs (Wide (I.Commanded) - Wide (I.Feedback))
                > Wide (Track_Threshold))
     with Global => null;
   --  True when this frame counts as bad tracking

   procedure Monitor_Update
     (State : in out Monitor_State;
      I     : Monitor_Input)
     with
       Global  => null,
       Depends => (State => (State, I)),
       Post    =>
         --  A3: the tracking counter
         State.Track_Frames =
           Modes.Next_Run (State'Old.Track_Frames, Tracking_Bad (I))

         --  A4: Degraded is latched, and set by a fault or a long bad run
         and then (if State'Old.Degraded then State.Degraded)
         and then (if I.Hw_Fault then State.Degraded)
         and then (if State.Track_Frames >= Track_Limit then State.Degraded);

   procedure Monitor_Reset (State : out Monitor_State)
     with
       Global => null,
       Post   => State = Initial_Monitor;
   --  Ground maintenance action only. The only way back from Degraded

end Fsac.Actuator;