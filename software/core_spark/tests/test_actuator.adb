--  ===========================================================================
--  FSAC - Flight Stability Augmentation Computer
--  ===========================================================================
--  File        : software/core_spark/tests/test_actuator.adb
--  Unit        : Test_Actuator (main program, host only)
--  Language    : Ada 2012
--  Purpose     : Requirements-based tests of Fsac.Actuator (ADR-014)
--  Requirements: HLR-ACT-0001 .. HLR-ACT-0008 (placeholder IDs)

--  HOW THE EXPECTED VALUES WERE OBTAINED
   -- by hand from ADR-014 (threshold 13_107 raw, limit 10 frames). Placeholders: a change of a limit changes the frame
   -- counts below. A disagreement is a finding for review, not a reason to edit the test

--  HOW TO BUILD AND RUN (from software/core_spark/tests/)
   -- gnatmake -gnat2012 -gnata -gnato -o test_actuator test_actuator.adb \
   --   -I../src -I../src/types -I../src/math -I../src/params -I../src/control \
   --   -I../src/signal_mgmt -I../src/modes -I../src/consensus -I../src/actuator
   -- ./test_actuator
   -- -gnata is required. The program uses Ada.Text_IO, so it is built without fsac.adc

--  TEST IDS
   --    AC-01 Usable and Usable_Count   AC-02 Vote, by case          AC-03 Drives
   --    AC-04 Tracking_Bad              AC-05 the monitor            AC-06 a stuck surface
   --    AC-07 an LRU goes silent        AC-08 an outlier LRU         AC-09 a hardware fault flag
   --    AC-10 Vote against a model      AC-11 the monitor against a model

--  WHAT THIS DOES NOT COVER
   -- a real actuator, a real feedback sensor, the three LRUs agreeing on Degraded, summing at the surface, and the connection
   -- to Modes.Update (a later integration test)

with Ada.Text_IO;      use Ada.Text_IO;
with Ada.Command_Line;
with Interfaces;       use Interfaces;

with Fsac.Types;      use Fsac.Types;
with Fsac.Consensus;
with Fsac.Actuator;

procedure Test_Actuator is

   package CS renames Fsac.Consensus;
   package AC renames Fsac.Actuator;

   use type CS.Lru_Health;
   use type AC.Monitor_State;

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

   Hs : constant CS.Health_Array := (others => CS.Healthy);

   function Hl (A, B, C : CS.Lru_Health) return CS.Health_Array is
     ((A, B, C));

   --  Three reports; every LRU fresh unless told otherwise
   function Reps
     (C1, C2, C3 : Surface_Cmd;
      F1, F2, F3 : Boolean := True) return CS.Report_Set
   is ((F1, C1), (F2, C2), (F3, C3));

   function MI
     (C, F : Surface_Cmd;
      V    : Boolean := True;
      Hw   : Boolean := False) return AC.Monitor_Input
   is ((C, F, V, Hw));

   procedure Run (M : in out AC.Monitor_State; N : Natural; I : AC.Monitor_Input) is
   begin
      for K in 1 .. N loop
         AC.Monitor_Update (M, I);
      end loop;
   end Run;

   --  AC-01 usable
   procedure Test_Usable is
      Fresh : constant CS.Lru_Report := (True, 100);
      Stale : constant CS.Lru_Report := (False, 100);
   begin
      Check ("AC-01a a healthy LRU with a fresh report is usable",
             AC.Usable (CS.Healthy, Fresh));
      Check ("AC-01b a failed LRU is not usable", not AC.Usable (CS.Failed, Fresh));
      Check ("AC-01c a stale report is not usable", not AC.Usable (CS.Healthy, Stale));
      Check ("AC-01d failed and stale is not usable", not AC.Usable (CS.Failed, Stale));
      Check ("AC-01e three usable", AC.Usable_Count (Hs, Reps (1, 2, 3)) = 3);
      Check ("AC-01f one failed LRU",
             AC.Usable_Count (Hl (CS.Healthy, CS.Failed, CS.Healthy), Reps (1, 2, 3)) = 2);
      Check ("AC-01g one failed and one stale",
             AC.Usable_Count (Hl (CS.Healthy, CS.Failed, CS.Healthy),
                              Reps (1, 2, 3, F1 => False)) = 1);
      Check ("AC-01h all failed",
             AC.Usable_Count (Hl (CS.Failed, CS.Failed, CS.Failed), Reps (1, 2, 3)) = 0);
   end Test_Usable;

   --  AC-02 vote
   procedure Test_Vote is
      V : AC.Voted_Command;
   begin
      V := AC.Vote (Hs, Reps (1_000, 3_000, 2_000));
      Check ("AC-02a three usable: the median",
             V.Valid and then V.Sources = 3 and then V.Cmd = 2_000);

      V := AC.Vote (Hs, Reps (2_000, 1_000, 3_000));
      Check ("AC-02b the median does not depend on the order",
             V.Valid and then V.Sources = 3 and then V.Cmd = 2_000);

      V := AC.Vote (Hs, Reps (30_000, 1_000, 2_000, F1 => False));
      Check ("AC-02c LRU 1 stale: its command is ignored, midpoint of the others",
             V.Valid and then V.Sources = 2 and then V.Cmd = 1_500);

      V := AC.Vote (Hl (CS.Healthy, CS.Failed, CS.Healthy), Reps (1_000, 40_000, 3_000));
      Check ("AC-02d LRU 2 failed though fresh: its command is ignored",
             V.Valid and then V.Sources = 2 and then V.Cmd = 2_000);

      V := AC.Vote (Hs, Reps (1_000, 3_000, 50_000, F3 => False));
      Check ("AC-02e LRU 3 stale: its command is ignored",
             V.Valid and then V.Sources = 2 and then V.Cmd = 2_000);

      V := AC.Vote (Hs, Reps (-3, 0, 99, F3 => False));
      Check ("AC-02f the midpoint truncates toward zero on the negative side (-3 and 0 give -1)",
             V.Sources = 2 and then V.Cmd = -1);

      V := AC.Vote (Hs, Reps (3, 0, 99, F3 => False));
      Check ("AC-02g the midpoint truncates toward zero on the positive side (3 and 0 give 1)",
             V.Sources = 2 and then V.Cmd = 1);

      V := AC.Vote (Hl (CS.Healthy, CS.Failed, CS.Failed), Reps (777, 9, 9));
      Check ("AC-02h only LRU 1 usable",
             V.Valid and then V.Sources = 1 and then V.Cmd = 777);

      V := AC.Vote (Hs, Reps (9, -555, 9, F1 => False, F3 => False));
      Check ("AC-02i only LRU 2 usable",
             V.Valid and then V.Sources = 1 and then V.Cmd = -555);

      V := AC.Vote (Hl (CS.Failed, CS.Failed, CS.Healthy), Reps (9, 9, 4_000));
      Check ("AC-02j only LRU 3 usable",
             V.Valid and then V.Sources = 1 and then V.Cmd = 4_000);

      V := AC.Vote (Hl (CS.Failed, CS.Failed, CS.Failed), Reps (1_000, 2_000, 3_000));
      Check ("AC-02k all failed: no valid command, command 0",
             (not V.Valid) and then V.Sources = 0 and then V.Cmd = 0);

      V := AC.Vote (Hs, Reps (1_000, 2_000, 3_000, False, False, False));
      Check ("AC-02l all stale: no valid command, command 0",
             (not V.Valid) and then V.Sources = 0 and then V.Cmd = 0);
   end Test_Vote;

   --  AC-03 drives
   procedure Test_Drives is
      H : constant CS.Health_Array := Hl (CS.Healthy, CS.Failed, CS.Healthy);
   begin
      Check ("AC-03a a healthy LRU drives", AC.Drives (H, 1));
      Check ("AC-03b a failed LRU is fail-silent", not AC.Drives (H, 2));
      Check ("AC-03c another healthy LRU drives", AC.Drives (H, 3));
   end Test_Drives;

   --  AC-04 tracking
   procedure Test_Tracking is
   begin
      Check ("AC-04a a difference of exactly the threshold is not bad",
             not AC.Tracking_Bad (MI (0, 13_107)));
      Check ("AC-04b one above the threshold is bad",
             AC.Tracking_Bad (MI (0, 13_108)));
      Check ("AC-04c exactly the threshold on the negative side is not bad",
             not AC.Tracking_Bad (MI (0, -13_107)));
      Check ("AC-04d one above the threshold on the negative side is bad",
             AC.Tracking_Bad (MI (0, -13_108)));
      Check ("AC-04e invalid feedback is bad even when it equals the command",
             AC.Tracking_Bad (MI (100, 100, False)));
      Check ("AC-04f equal and valid is not bad", not AC.Tracking_Bad (MI (100, 100)));
      Check ("AC-04g the extremes of the range do not overflow",
             AC.Tracking_Bad (MI (Surface_Cmd'Last, Surface_Cmd'First)));
   end Test_Tracking;

   --  AC-05 monitor
   procedure Test_Monitor is
      M    : AC.Monitor_State := AC.Initial_Monitor;
      Bad  : constant AC.Monitor_Input := MI (0, 20_000);
      Good : constant AC.Monitor_Input := MI (0, 0);
   begin
      Run (M, 9, Bad);
      Check ("AC-05a nine bad frames: counter 9, not degraded",
             M.Track_Frames = 9 and then not M.Degraded);

      Run (M, 1, Bad);
      Check ("AC-05b the tenth bad frame latches Degraded",
             M.Track_Frames = 10 and then M.Degraded);

      Run (M, 5, Good);
      Check ("AC-05c good frames do not clear Degraded",
             M.Track_Frames = 0 and then M.Degraded);

      AC.Monitor_Reset (M);
      Run (M, 1, Bad);
      Run (M, 1, Good);
      Check ("AC-05d one bad frame is forgotten",
             M.Track_Frames = 0 and then not M.Degraded);

      AC.Monitor_Reset (M);
      Run (M, 9, Bad);
      Run (M, 1, Good);
      Run (M, 9, Bad);
      Check ("AC-05e a good frame restarts the count",
             M.Track_Frames = 9 and then not M.Degraded);

      AC.Monitor_Reset (M);
      Run (M, 1, MI (0, 0, True, True));
      Check ("AC-05f a hardware fault latches at once",
             M.Degraded and then M.Track_Frames = 0);

      AC.Monitor_Reset (M);
      Run (M, 10, MI (0, 0, False));
      Check ("AC-05g ten frames of invalid feedback latch Degraded", M.Degraded);

      AC.Monitor_Reset (M);
      Run (M, 40, Bad);
      Check ("AC-05h the counter saturates at 24", M.Track_Frames = 24);

      AC.Monitor_Reset (M);
      Check ("AC-05i Reset returns to the initial state", M = AC.Initial_Monitor);
   end Test_Monitor;

   --  AC-06 a stuck surface: the command ramps by 3_277 per frame, the feedback stays at 0.
   --  The error 3_277 k passes the threshold at k = 4 (13_108), so the count is 1 at frame 4
   --  and 10 at frame 13
   procedure Test_Stuck is
      M     : AC.Monitor_State := AC.Initial_Monitor;
      C     : Integer;
      First : Natural := 0;
      At_3  : Natural := 99;
      Stay  : Boolean := True;
   begin
      for K in 1 .. 40 loop
         C := Integer'Min (3_277 * K, 65_536);
         AC.Monitor_Update (M, MI (Surface_Cmd (C), 0));

         if M.Degraded and then First = 0 then
            First := K;
         end if;
         if K = 3 then
            At_3 := M.Track_Frames;
         end if;
         if First /= 0 and then not M.Degraded then
            Stay := False;
         end if;
      end loop;

      Check ("AC-06a the stuck surface is latched at frame 13", First = 13);
      Check ("AC-06b the tracking error is still within the threshold at frame 3", At_3 = 0);
      Check ("AC-06c Degraded stays latched to the end", Stay);
   end Test_Stuck;

   --  AC-07 LRU 3 goes silent from frame 6 (silence limit 4: failed at frame 9). Its stale report
   --  carries a wild command that must never reach the vote
   procedure Test_Lru_Silent is
      CSS          : CS.Consensus_State := CS.Initial_State;
      R            : CS.Report_Set;
      V            : AC.Voted_Command;
      First_Silent : Natural := 0;
      Early_OK     : Boolean := True;
      Late_OK      : Boolean := True;
      Cmd_OK       : Boolean := True;
      Others_OK    : Boolean := True;
   begin
      for K in 1 .. 20 loop
         R := Reps (1_000, 1_000, (if K >= 6 then 50_000 else 1_000), F3 => K < 6);
         CS.Update (CSS, R);
         V := AC.Vote (CSS.Health, R);

         if K <= 5 and then V.Sources /= 3 then
            Early_OK := False;
         end if;
         if K >= 6 and then V.Sources /= 2 then
            Late_OK := False;
         end if;
         if (not V.Valid) or else V.Cmd /= 1_000 then
            Cmd_OK := False;
         end if;
         if (not AC.Drives (CSS.Health, 3)) and then First_Silent = 0 then
            First_Silent := K;
         end if;
         if (not AC.Drives (CSS.Health, 1)) or else (not AC.Drives (CSS.Health, 2)) then
            Others_OK := False;
         end if;
      end loop;

      Check ("AC-07a three sources until the LRU goes silent", Early_OK);
      Check ("AC-07b two sources from the first silent frame, before the latch", Late_OK);
      Check ("AC-07c the LRU stops driving at frame 9", First_Silent = 9);
      Check ("AC-07d the vote stays at 1000 although the stale command is wild", Cmd_OK);
      Check ("AC-07e the other two LRUs keep driving", Others_OK);
   end Test_Lru_Silent;

   --  AC-08 LRU 3 reports 5000 above the others from frame 6 (divergence limit 8: failed at 13).
   --  The median of 1000, 1000 and 6000 is 1000, so the outlier never moves the vote
   procedure Test_Lru_Outlier is
      CSS        : CS.Consensus_State := CS.Initial_State;
      R          : CS.Report_Set;
      V          : AC.Voted_Command;
      First_Fail : Natural := 0;
      Cmd_OK     : Boolean := True;
      Src_OK     : Boolean := True;
   begin
      for K in 1 .. 20 loop
         R := Reps (1_000, 1_000, (if K >= 6 then 6_000 else 1_000));
         CS.Update (CSS, R);
         V := AC.Vote (CSS.Health, R);

         if (not V.Valid) or else V.Cmd /= 1_000 then
            Cmd_OK := False;
         end if;
         if (K <= 12 and then V.Sources /= 3) or else (K >= 13 and then V.Sources /= 2) then
            Src_OK := False;
         end if;
         if (not AC.Drives (CSS.Health, 3)) and then First_Fail = 0 then
            First_Fail := K;
         end if;
      end loop;

      Check ("AC-08a the outlier never moves the vote", Cmd_OK);
      Check ("AC-08b three sources until the outlier is latched, two after", Src_OK);
      Check ("AC-08c the outlier LRU stops driving at frame 13", First_Fail = 13);
   end Test_Lru_Outlier;

   --  AC-09 a hardware fault flag at frame 7 with perfect tracking
   procedure Test_Hw_Flag is
      M     : AC.Monitor_State := AC.Initial_Monitor;
      First : Natural := 0;
      Track : Natural := 99;
   begin
      for K in 1 .. 20 loop
         AC.Monitor_Update (M, MI (500, 500, True, K = 7));
         if M.Degraded and then First = 0 then
            First := K;
            Track := M.Track_Frames;
         end if;
      end loop;

      Check ("AC-09a the flag latches Degraded in the frame it appears", First = 7);
      Check ("AC-09b the tracking counter was not involved", Track = 0);
   end Test_Hw_Flag;

   --  AC-10 Vote against a model written with a sort of the usable commands
   procedure Test_Vote_Model is
      type Int_Array is array (1 .. 3) of Integer;

      H        : CS.Health_Array;
      R        : CS.Report_Set;
      V        : AC.Voted_Command;
      Arr      : Int_Array;
      Cnt      : Natural;
      Exp      : Integer;
      T        : Integer;
      Seen     : array (0 .. 3) of Natural := (others => 0);
      Count_OK : Boolean := True;
      Value_OK : Boolean := True;
   begin
      for Iter in 1 .. 20_000 loop
         Cnt := 0;
         Arr := (others => 0);

         for I in CS.Lru_Id loop
            H (I) := (if Random_Below (3) = 0 then CS.Failed else CS.Healthy);
            R (I) := (Fresh => Random_Below (4) /= 0,
                      Cmd   => Surface_Cmd (Random_Below (131_073) - 65_536));
            if H (I) = CS.Healthy and then R (I).Fresh then
               Cnt := Cnt + 1;
               Arr (Cnt) := Integer (R (I).Cmd);
            end if;
         end loop;

         if Cnt = 3 then
            if Arr (1) > Arr (2) then T := Arr (1); Arr (1) := Arr (2); Arr (2) := T; end if;
            if Arr (2) > Arr (3) then T := Arr (2); Arr (2) := Arr (3); Arr (3) := T; end if;
            if Arr (1) > Arr (2) then T := Arr (1); Arr (1) := Arr (2); Arr (2) := T; end if;
            Exp := Arr (2);
         elsif Cnt = 2 then
            Exp := (Arr (1) + Arr (2)) / 2;
         elsif Cnt = 1 then
            Exp := Arr (1);
         else
            Exp := 0;
         end if;

         V := AC.Vote (H, R);
         Seen (Cnt) := Seen (Cnt) + 1;

         if V.Sources /= Cnt or else V.Valid /= (Cnt > 0) then
            Count_OK := False;
         end if;
         if Integer (V.Cmd) /= Exp then
            Value_OK := False;
         end if;
      end loop;

      Check ("AC-10a the source count and validity equal the model", Count_OK);
      Check ("AC-10b the voted command equals the model", Value_OK);
      Check ("AC-10c every source count from 0 to 3 occurred",
             Seen (0) > 0 and then Seen (1) > 0 and then Seen (2) > 0 and then Seen (3) > 0);
   end Test_Vote_Model;

   --  AC-11 the monitor against a model written with plain integers
   procedure Test_Monitor_Model is
      M         : AC.Monitor_State;
      Old       : AC.Monitor_State;
      M_Run     : Natural;
      M_Deg     : Boolean;
      Off       : Integer;
      C, F      : Integer;
      Valid     : Boolean;
      Hw        : Boolean;
      Bad       : Boolean;
      Deg_OK    : Boolean := True;
      Run_OK    : Boolean := True;
      Hw_Latch  : Natural := 0;
      Trk_Latch : Natural := 0;
   begin
      for Run_No in 1 .. 200 loop
         AC.Monitor_Reset (M);
         M_Run := 0;
         M_Deg := False;
         Off := (case Random_Below (6) is
                   when 0 => 13_107,
                   when 1 => 13_108,
                   when 2 => 30_000,
                   when 3 => -13_108,
                   when others => 0);

         for K in 1 .. 300 loop
            C     := Random_Below (40_001) - 20_000;
            F     := (if Random_Below (10) = 0 then C else C - Off);
            Valid := Random_Below (25) /= 0;
            Hw    := Random_Below (400) = 0;

            Bad := (not Valid) or else abs (C - F) > 13_107;
            if Bad then
               M_Run := Natural'Min (M_Run + 1, 24);
            else
               M_Run := 0;
            end if;
            M_Deg := M_Deg or else Hw or else M_Run >= 10;

            Old := M;
            AC.Monitor_Update
              (M, (Commanded      => Surface_Cmd (C),
                   Feedback       => Surface_Cmd (F),
                   Feedback_Valid => Valid,
                   Hw_Fault       => Hw));

            if M.Degraded /= M_Deg then
               Deg_OK := False;
            end if;
            if M.Track_Frames /= M_Run then
               Run_OK := False;
            end if;
            if (not Old.Degraded) and then M.Degraded then
               if Hw then
                  Hw_Latch := Hw_Latch + 1;
               else
                  Trk_Latch := Trk_Latch + 1;
               end if;
            end if;
         end loop;
      end loop;

      Check ("AC-11a Degraded equals the model on every frame", Deg_OK);
      Check ("AC-11b the tracking counter equals the model on every frame", Run_OK);
      Check ("AC-11c the runs latched Degraded by a hardware fault", Hw_Latch > 0);
      Check ("AC-11d the runs latched Degraded by tracking", Trk_Latch > 0);

      Put_Line ("  model runs: latched by hardware fault" & Natural'Image (Hw_Latch)
                & ", by tracking" & Natural'Image (Trk_Latch));
   end Test_Monitor_Model;

begin
   Put_Line ("FSAC actuator tests");

   Test_Usable;
   Test_Vote;
   Test_Drives;
   Test_Tracking;
   Test_Monitor;
   Test_Stuck;
   Test_Lru_Silent;
   Test_Lru_Outlier;
   Test_Hw_Flag;
   Test_Vote_Model;
   Test_Monitor_Model;

   New_Line;
   Put_Line ("passed:" & Natural'Image (Passed));
   Put_Line ("failed:" & Natural'Image (Failures));

   if Failures > 0 then
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Test_Actuator;