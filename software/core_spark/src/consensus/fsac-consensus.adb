--  ===========================================================================
--  FSAC - Flight Stability Augmentation Computer
--  ===========================================================================
--  File        : software/core_spark/src/consensus/fsac-consensus.adb
--  Package     : Fsac.Consensus  (body)
--  Language    : Ada 2012 / SPARK 2014
--  SPARK_Mode  : On
--
--  PURPOSE
--    Implements Update (silence counters, then the miscompare counters, then
--    the one-way latch) and Reset.
--
--  ORDER OF WORK IN ONE FRAME
--    1  silence: each counter counts consecutive frames without a fresh report
--    2  miscompare: only when all three LRUs were Healthy before the frame AND
--       all three reported fresh. The reference is the median of the three
--       commands. With no reference, every divergence counter goes to zero,
--       so persistence always means consecutive frames WITH a reference
--    3  latch: an LRU is Failed if it was, or its silence counter reached
--       Silent_Limit, or its divergence counter reached Diverge_Limit
--
--  KNOWN CONSEQUENCE (ADR-001, finding F-CON-4)
--    When all three commands differ from each other by more than the
--    threshold, the middle one is the median, and the two outer LRUs both
--    diverge from it. Both are latched in the same frame. The rule cannot say
--    which of the outer two is the wrong one, and it latches both.


package body Fsac.Consensus
  with SPARK_Mode => On
is

   --  Median of three commands (written out; the median is always one of them)
   function Median (A, B, C : Surface_Cmd) return Surface_Cmd is
      Lo : constant Q16 := Q16'Min (A, B);
      Hi : constant Q16 := Q16'Max (A, B);
   begin
      return Surface_Cmd (Q16'Max (Lo, Q16'Min (Hi, C)));
   end Median;

   --  The latch for one LRU: never better than before
   function Next_Health
     (Old      : Lru_Health;
      Silent   : Modes.Frame_Run;
      Diverged : Modes.Frame_Run) return Lru_Health is
     (if Old = Failed
        or else Silent >= Silent_Limit
        or else Diverged >= Diverge_Limit
      then Failed
      else Healthy);

   procedure Update
     (State   : in out Consensus_State;
      Reports : Report_Set)
   is
      All_Fresh   : constant Boolean :=
        Reports (1).Fresh and then Reports (2).Fresh and then Reports (3).Fresh;

      All_Healthy : constant Boolean :=
        State.Health (1) = Healthy
        and then State.Health (2) = Healthy
        and then State.Health (3) = Healthy;

      Has_Reference : constant Boolean := All_Fresh and then All_Healthy;

      Med : constant Surface_Cmd :=
        Median (Reports (1).Cmd, Reports (2).Cmd, Reports (3).Cmd);

      New_Silent : constant Run_Array :=
        (1 => Modes.Next_Run (State.Silent (1), not Reports (1).Fresh),
         2 => Modes.Next_Run (State.Silent (2), not Reports (2).Fresh),
         3 => Modes.Next_Run (State.Silent (3), not Reports (3).Fresh));

      New_Diverged : constant Run_Array :=
        (1 => (if Has_Reference
               then Modes.Next_Run (State.Diverged (1),
                                    Differs (Reports (1).Cmd, Med))
               else 0),
         2 => (if Has_Reference
               then Modes.Next_Run (State.Diverged (2),
                                    Differs (Reports (2).Cmd, Med))
               else 0),
         3 => (if Has_Reference
               then Modes.Next_Run (State.Diverged (3),
                                    Differs (Reports (3).Cmd, Med))
               else 0));

      New_Health : constant Health_Array :=
        (1 => Next_Health (State.Health (1), New_Silent (1), New_Diverged (1)),
         2 => Next_Health (State.Health (2), New_Silent (2), New_Diverged (2)),
         3 => Next_Health (State.Health (3), New_Silent (3), New_Diverged (3)));
   begin
      State := (Health   => New_Health,
                Silent   => New_Silent,
                Diverged => New_Diverged);
   end Update;

   procedure Reset (State : out Consensus_State) is
   begin
      State := Initial_State;
   end Reset;

end Fsac.Consensus;