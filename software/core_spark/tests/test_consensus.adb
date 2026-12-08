--  ===========================================================================
--  FSAC - Flight Stability Augmentation Computer
--  ===========================================================================
--  File        : software/core_spark/tests/test_consensus.adb
--  Unit        : Test_Consensus (main program, host only)
--  Language    : Ada 2012
--  Purpose     : Requirements-based tests of Fsac.Consensus (ADR-001)
--  Requirements: HLR-CON-0001 .. HLR-CON-0008 (placeholder IDs)

--  HOW THE EXPECTED VALUES WERE OBTAINED
   -- by hand from ADR-001 (silence limit 4, divergence limit 8, threshold 3277 raw, median of three). Placeholders:
   -- a change of any limit changes the frame counts below. A disagreement is a finding for review, not a reason to edit the test

--  HOW TO BUILD AND RUN (from software/core_spark/tests/)
   -- gnatmake -gnat2012 -gnata -gnato -o test_consensus test_consensus.adb \
   --   -I../src -I../src/types -I../src/math -I../src/params -I../src/control \
   --   -I../src/signal_mgmt -I../src/modes -I../src/consensus
   -- ./test_consensus
   -- -gnata is required. The program uses Ada.Text_IO, so it is built without fsac.adc

--  TEST IDS
   --    CS-01 Healthy_Count        CS-02 Differs (the threshold)   CS-03 initial state
   --    CS-04 silence              CS-05 miscompare                CS-06 Reset
   --    CS-07 randomized: the latch, the counters and the bounds

--  WHAT THIS DOES NOT COVER
   -- the connection to Modes.Update (the Mode_Inputs record needs a Cross_Check decision, not read yet), the CCDL link,
   -- output voting, and the real producers of the reports

with Ada.Text_IO;      use Ada.Text_IO;
with Ada.Command_Line;
with Interfaces;       use Interfaces;

with Fsac.Types;      use Fsac.Types;
with Fsac.Modes;
with Fsac.Consensus;

procedure Test_Consensus is

   package CS renames Fsac.Consensus;

   use type CS.Lru_Health;
   use type CS.Consensus_State;
   use type CS.Run_Array;

   Passed   : Natural := 0;
   Failures : Natural := 0;

   procedure Check (Name : String; Condition : Boolean) is
   begin
      if Condition then
         Passed := Passed + 1;
      else
         Failures := Failures + 1;
         Put_Line ("FAIL  " & Name);
      end if;
   end Check;

   --  Deterministic pseudo-random numbers (fixed seed, repeatable)
   Seed : Unsigned_32 := 12_345;

   function Next_Random return Unsigned_32 is
   begin
      Seed := Seed * 1_664_525 + 1_013_904_223;   --  modular arithmetic
      return Shift_Right (Seed, 8);
   end Next_Random;

   function Random_Below (N : Positive) return Natural is
   begin
      return Natural (Next_Random mod Unsigned_32 (N));
   end Random_Below;

   --  Three reports; every LRU fresh unless told otherwise
   function Reps
     (C1, C2, C3 : Surface_Cmd;
      F1 : Boolean := True;
      F2 : Boolean := True;
      F3 : Boolean := True) return CS.Report_Set
   is ((F1, C1), (F2, C2), (F3, C3));

   --  N frames with the same reports
   procedure Frames
     (S : in out CS.Consensus_State;
      N : Natural;
      R : CS.Report_Set)
   is
   begin
      for K in 1 .. N loop
         CS.Update (S, R);
      end loop;
   end Frames;

   S : CS.Consensus_State := CS.Initial_State;

   procedure Test_Count is
   begin
      Check ("CS-01a three healthy",
             CS.Healthy_Count ((CS.Healthy, CS.Healthy, CS.Healthy)) = 3);
      Check ("CS-01b one failed",
             CS.Healthy_Count ((CS.Healthy, CS.Failed, CS.Healthy)) = 2);
      Check ("CS-01c two failed",
             CS.Healthy_Count ((CS.Failed, CS.Healthy, CS.Failed)) = 1);
      Check ("CS-01d three failed",
             CS.Healthy_Count ((CS.Failed, CS.Failed, CS.Failed)) = 0);
   end Test_Count;

   procedure Test_Differs is
   begin
      Check ("CS-02a a difference of exactly the threshold does not differ",
             not CS.Differs (0, 3_277));
      Check ("CS-02b one above the threshold differs", CS.Differs (0, 3_278));
      Check ("CS-02c it is symmetric", CS.Differs (3_278, 0));
      Check ("CS-02d negative side, exactly the threshold",
             not CS.Differs (-3_277, 0));
      Check ("CS-02e negative side, one above", CS.Differs (-3_278, 0));
   end Test_Differs;

   procedure Test_Initial is
   begin
      S := CS.Initial_State;
      Check ("CS-03a initially all three LRUs are healthy",
             CS.Healthy_Count (S.Health) = 3);
      Check ("CS-03b initially every counter is zero",
             S.Silent = (0, 0, 0) and then S.Diverged = (0, 0, 0));
   end Test_Initial;

   procedure Test_Silence is
   begin
      --  LRU 2 stops reporting
      S := CS.Initial_State;
      Frames (S, 3, Reps (1_000, 1_000, 1_000, F2 => False));
      Check ("CS-04a three silent frames: counter 3, still three healthy",
             S.Silent (2) = 3 and then CS.Healthy_Count (S.Health) = 3);

      Frames (S, 1, Reps (1_000, 1_000, 1_000, F2 => False));
      Check ("CS-04b the fourth silent frame fails the LRU",
             S.Health (2) = CS.Failed and then S.Silent (2) = 4);
      Check ("CS-04c two LRUs are healthy", CS.Healthy_Count (S.Health) = 2);

      Frames (S, 5, Reps (1_000, 1_000, 1_000));
      Check ("CS-04d Failed is not undone by fresh reports",
             S.Health (2) = CS.Failed and then S.Silent (2) = 0);
      Check ("CS-04e the other two LRUs stay healthy",
             S.Health (1) = CS.Healthy and then S.Health (3) = CS.Healthy);

      --  a gap shorter than the limit is forgotten
      S := CS.Initial_State;
      Frames (S, 3, Reps (1_000, 1_000, 1_000, F3 => False));
      Frames (S, 1, Reps (1_000, 1_000, 1_000));
      Check ("CS-04f a fresh report resets the silence counter", S.Silent (3) = 0);
      Check ("CS-04g and the LRU stays healthy", S.Health (3) = CS.Healthy);

      --  the counter saturates
      S := CS.Initial_State;
      Frames (S, 40, Reps (1_000, 1_000, 1_000, F1 => False));
      Check ("CS-04h the silence counter saturates at 24", S.Silent (1) = 24);
      Check ("CS-04i the LRU is Failed", S.Health (1) = CS.Failed);
   end Test_Silence;

   procedure Test_Miscompare is
   begin
      --  LRU 3 is 4000 raw away from the other two (threshold 3277)
      S := CS.Initial_State;
      Frames (S, 7, Reps (1_000, 1_000, 5_000));
      Check ("CS-05a seven divergent frames: counter 7, still three healthy",
             S.Diverged (3) = 7 and then CS.Healthy_Count (S.Health) = 3);

      Frames (S, 1, Reps (1_000, 1_000, 5_000));
      Check ("CS-05b the eighth divergent frame fails the LRU",
             S.Health (3) = CS.Failed);
      Check ("CS-05c two LRUs are healthy", CS.Healthy_Count (S.Health) = 2);
      Check ("CS-05d the two that agree stay healthy",
             S.Health (1) = CS.Healthy and then S.Health (2) = CS.Healthy);

      --  one bad frame latches nothing
      S := CS.Initial_State;
      Frames (S, 1, Reps (1_000, 1_000, 5_000));
      Frames (S, 1, Reps (1_000, 1_000, 1_000));
      Check ("CS-05e one bad frame is forgotten",
             S.Diverged (3) = 0 and then S.Health (3) = CS.Healthy);

      --  exactly at the threshold: 4277 - 1000 = 3277
      S := CS.Initial_State;
      Frames (S, 20, Reps (1_000, 1_000, 4_277));
      Check ("CS-05f a difference of exactly the threshold is never latched",
             CS.Healthy_Count (S.Health) = 3 and then S.Diverged (3) = 0);

      --  with two healthy LRUs nobody is latched by miscompare
      S := CS.Initial_State;
      Frames (S, 8, Reps (1_000, 1_000, 5_000));
      Frames (S, 30, Reps (1_000, 9_000, 5_000));
      Check ("CS-05g two healthy LRUs that disagree are both kept",
             S.Health (1) = CS.Healthy and then S.Health (2) = CS.Healthy);
      Check ("CS-05h and the divergence counters stay at zero",
             S.Diverged (1) = 0 and then S.Diverged (2) = 0);

      --  the odd one can be the first LRU
      S := CS.Initial_State;
      Frames (S, 8, Reps (-5_000, 1_000, 1_000));
      Check ("CS-05i a low outlier is found",
             S.Health (1) = CS.Failed and then S.Health (2) = CS.Healthy
             and then S.Health (3) = CS.Healthy);

      --  three different commands: the median stays, the two outer LRUs go
      S := CS.Initial_State;
      Frames (S, 8, Reps (1_000, 5_000, 9_000));
      Check ("CS-05j a three-way split fails both outer LRUs (finding F-CON-4)",
             S.Health (1) = CS.Failed and then S.Health (2) = CS.Healthy
             and then S.Health (3) = CS.Failed
             and then CS.Healthy_Count (S.Health) = 1);

      --  persistence means consecutive frames WITH a reference
      S := CS.Initial_State;
      Frames (S, 5, Reps (1_000, 1_000, 5_000));
      Frames (S, 1, Reps (1_000, 1_000, 5_000, F2 => False));
      Frames (S, 7, Reps (1_000, 1_000, 5_000));
      Check ("CS-05k a frame without reference restarts the count",
             S.Health (3) = CS.Healthy and then S.Diverged (3) = 7);
      Frames (S, 1, Reps (1_000, 1_000, 5_000));
      Check ("CS-05l the eighth consecutive frame fails the LRU",
             S.Health (3) = CS.Failed);
   end Test_Miscompare;

   procedure Test_Reset is
   begin
      S := CS.Initial_State;
      Frames (S, 8, Reps (1_000, 1_000, 5_000));
      CS.Reset (S);
      Check ("CS-06 Reset returns to the initial state", S = CS.Initial_State);
   end Test_Reset;

   --  CS-07 randomized
   procedure Test_Random is
      Count_OK  : Boolean := True;
      Stay_OK   : Boolean := True;
      Silent_OK : Boolean := True;
      Fail_OK   : Boolean := True;
      Bound_OK  : Boolean := True;
      Old : CS.Consensus_State;
      R   : CS.Report_Set;
   begin
      for Run in 1 .. 40 loop
         CS.Reset (S);
         for K in 1 .. 300 loop
            for I in CS.Lru_Id loop
               R (I) := (Fresh => Random_Below (16) /= 0,
                         Cmd   => (if Random_Below (40) = 0 then 11_000 else 2_000));
            end loop;

            Old := S;
            CS.Update (S, R);

            if CS.Healthy_Count (S.Health) > CS.Healthy_Count (Old.Health) then
               Count_OK := False;
            end if;

            for I in CS.Lru_Id loop
               if Old.Health (I) = CS.Failed and then S.Health (I) /= CS.Failed then
                  Stay_OK := False;
               end if;
               if S.Silent (I) /= Fsac.Modes.Next_Run (Old.Silent (I), not R (I).Fresh) then
                  Silent_OK := False;
               end if;
               if S.Silent (I) >= CS.Silent_Limit and then S.Health (I) /= CS.Failed then
                  Fail_OK := False;
               end if;
               if S.Silent (I) > 24 or else S.Diverged (I) > 24 then
                  Bound_OK := False;
               end if;
            end loop;
         end loop;
      end loop;

      Check ("CS-07a the number of healthy LRUs never increases", Count_OK);
      Check ("CS-07b a Failed LRU stays Failed", Stay_OK);
      Check ("CS-07c each silence counter is exactly Next_Run of the old one", Silent_OK);
      Check ("CS-07d a long silence always ends in Failed", Fail_OK);
      Check ("CS-07e counters stay within 24", Bound_OK);
   end Test_Random;

begin
   Put_Line ("FSAC consensus tests");

   Test_Count;
   Test_Differs;
   Test_Initial;
   Test_Silence;
   Test_Miscompare;
   Test_Reset;
   Test_Random;

   New_Line;
   Put_Line ("passed:" & Natural'Image (Passed));
   Put_Line ("failed:" & Natural'Image (Failures));

   if Failures > 0 then
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Test_Consensus;