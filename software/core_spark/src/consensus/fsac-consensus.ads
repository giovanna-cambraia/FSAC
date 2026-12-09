--  ===========================================================================
--  FSAC - Flight Stability Augmentation Computer
--  ===========================================================================
--  File        : software/core_spark/src/consensus/fsac-consensus.ads
--  Package     : Fsac.Consensus  (specification only, no body yet)
--  Language    : Ada 2012 / SPARK 2014
--  Assurance   : DO-178C Software Level A (target), DO-333 formal supplement
--  SPARK_Mode  : On
--  Requirements: HLR-CON-0001 .. HLR-CON-0008 (placeholder IDs)
--  Decision    : ADR-001 (three LRUs, v1 consensus)

--  PURPOSE
   -- decides which of the three LRUs are still healthy, from what each one
   -- publishes every frame over the CCDL, and gives the number of healthy
   -- LRUs that Fsac.Modes takes as Healthy_Lrus

--  THE DESIGN IN ONE SENTENCE: SILENCE AND MISCOMPARE, THEN LATCH
   -- an LRU is Healthy or Failed. Failed is latched: it never returns during a
   -- flight. Two things latch it: it stopped reporting for Silent_Limit
   -- frames in a row, or, while all three LRUs report, its command stayed more
   -- than Cmd_Threshold away from the median command for Diverge_Limit frames
   -- in a row. One bad frame never latches anything (as with sensors)

--  PROPERTIES PROVED (when the body exists and GNATprove has run)
   --    K1  A Failed LRU stays Failed.
   --    K2  Each silence counter counts consecutive silent frames, resets to
   --        zero on a fresh report, and saturates.
   --    K3  The number of healthy LRUs never increases.
   --    K4  An LRU silent for Silent_Limit frames is Failed.

--  CHECKED BY TESTS (to be written with the body)
   --    the miscompare rule (median, threshold, persistence); one bad frame
   --    latches nothing; with two healthy LRUs nobody is latched by
   --    miscompare; the three-LRU table of Healthy_Count; Healthy_Count feeds
   --    Modes.Update through the existing Mode_Inputs

--  WHAT THIS DOES NOT COVER
   -- the CCDL link and its authentication (no ICD), output voting, the
   -- actuator side, and a common-mode fault in all three LRUs. All numeric
   -- values are placeholders (ADR-001)

with Fsac.Types; use Fsac.Types;
with Fsac.Modes;

package Fsac.Consensus
  with SPARK_Mode => On
is

   --  The three-LRU assumption is written out in Healthy_Count

   pragma Compile_Time_Error
     (Num_Lrus /= 3,
      "Healthy_Count is written out for three LRUs");

   subtype Lru_Id is Positive range 1 .. Num_Lrus;

   type Lru_Health is (Healthy, Failed);

   type Health_Array is array (Lru_Id) of Lru_Health;
   type Run_Array    is array (Lru_Id) of Modes.Frame_Run;

   --  Persistence limits (frames of 5 ms) and threshold: PLACEHOLDERS

   Silent_Limit  : constant := 4;    --  20 ms without a report
   Diverge_Limit : constant := 8;    --  40 ms away from the median

   Cmd_Threshold : constant Q16 := 3_277;   --  0.05 of full travel

   pragma Compile_Time_Error
     (Silent_Limit > Modes.Lost_Limit or else Diverge_Limit > Modes.Lost_Limit,
      "A latched LRU failure must not arrive after the passive reversion");

   --  What each LRU publishes every frame

   type Lru_Report is record
      Fresh : Boolean;       --  a valid CCDL frame arrived in this frame
      Cmd   : Surface_Cmd;   --  the surface command that LRU computed
   end record;

   type Report_Set is array (Lru_Id) of Lru_Report;

   type Consensus_State is record
      Health   : Health_Array;
      Silent   : Run_Array;   --  consecutive frames without a fresh report
      Diverged : Run_Array;   --  consecutive frames away from the median
   end record;

   Initial_State : constant Consensus_State :=
     (Health   => (others => Healthy),
      Silent   => (others => 0),
      Diverged => (others => 0));

   function Healthy_Count (H : Health_Array) return Modes.Lru_Count is
     ((if H (1) = Healthy then 1 else 0)
      + (if H (2) = Healthy then 1 else 0)
      + (if H (3) = Healthy then 1 else 0))
     with Global => null;
   --  The value that Fsac.Modes takes as Healthy_Lrus

   function Differs (A, B : Surface_Cmd) return Boolean is
     (abs (Wide (A) - Wide (B)) > Wide (Cmd_Threshold))
     with Global => null;
   --  True when two commands are further apart than the threshold

   function Median (A, B, C : Surface_Cmd) return Surface_Cmd
     with
       Global => null,
       Post   =>
         (Median'Result = A or else Median'Result = B
          or else Median'Result = C)
         and then
           (if A <= Median'Result then 1 else 0)
           + (if B <= Median'Result then 1 else 0)
           + (if C <= Median'Result then 1 else 0) >= 2
         and then
           (if A >= Median'Result then 1 else 0)
           + (if B >= Median'Result then 1 else 0)
           + (if C >= Median'Result then 1 else 0) >= 2;
   --  The middle of three commands: one of them, with at least two of the
   --  three at or below it and at least two at or above it

   procedure Update
     (State   : in out Consensus_State;
      Reports : Report_Set)
     with
       Global  => null,
       Depends => (State => (State, Reports)),
       Post    =>
         --  K1: a Failed LRU stays Failed
         (for all I in Lru_Id =>
            (if State'Old.Health (I) = Failed then State.Health (I) = Failed))

         --  K2: the silence counters
         and then
           (for all I in Lru_Id =>
              State.Silent (I) =
                Modes.Next_Run (State'Old.Silent (I), not Reports (I).Fresh))

         --  K3: the number of healthy LRUs never increases
         and then
           Healthy_Count (State.Health) <= Healthy_Count (State'Old.Health)

         --  K4: a long silence ends in Failed
         and then
           (for all I in Lru_Id =>
              (if State.Silent (I) >= Silent_Limit then
                 State.Health (I) = Failed));
   --  The miscompare rule (median of three fresh healthy commands, threshold,
   --  persistence, no latching below three) is stated in ADR-001 and the
   --  header, and is checked by tests, like the Demand table of Fsac.Modes

   procedure Reset (State : out Consensus_State)
     with
       Global => null,
       Post   => State = Initial_State;
   --  Ground maintenance action only. The only way back to Healthy

end Fsac.Consensus;