--  ===========================================================================
--  FSAC - Flight Stability Augmentation Computer
--  ===========================================================================
--  File        : software/integration/tests/test_full_loop.adb
--  Unit        : Test_Full_Loop (main program, host only)
--  Language    : Ada 2012
--  Purpose     : Integration test of the whole v1 loop: voter, LRU consensus,
--                actuator vote and monitor, mode logic and damper
--  Requirements: HLR-CON-0006, HLR-ACT-0002, HLR-ACT-0005, HLR-ACT-0007,
--                HLR-MOD-0004, HLR-MOD-0006

--  PURPOSE
   -- until this file the mode logic always got Healthy_Lrus from a constant or from the consensus alone, and
   -- Actuator_Degraded was False. Here both come from their units, and the surface command is the actuator vote

--  THE LOOP IN ONE FRAME (ADR-014, D9)
   --    1  each LRU publishes the damper's last command (plus the fault of the scenario)
   --    2  consensus update
   --    3  vote of the usable commands = the surface command (held when no command is usable)
   --    4  surface feedback = the previous surface command (one frame of lag), or the runaway position
   --    5  monitor update with this frame's command and feedback
   --    6  voter step on the sensors, then Modes.Update with Healthy_Count and the monitor's Degraded
   --    7  the damper runs with the parameters of the mode in force (held in Fail_Passive)

--  HOW THE EXPECTED VALUES WERE OBTAINED
   -- by hand from ADR-001 and ADR-014: silence limit 4, divergence limit 8, track limit 10, threshold 13_107. The damper
   -- command in this campaign stays near 4000 (my estimate: proportional term 3990 plus a slowly growing integrator),
   -- so a feedback of 20_000 is more than the threshold away. A disagreement is a finding for review, not a reason to edit

--  HOW TO BUILD AND RUN (from software/integration/tests/)
   -- gprbuild -P fsac_integration_tests.gpr
   -- ./test_full_loop

--  TEST IDS (the first six repeated per scenario)
   --    CF-01 healthy LRUs   CF-02 monitor Degraded   CF-03 final mode   CF-04 first frame out of Normal
   --    CF-05 first frame in Direct or worse   CF-06 surface within the output limit
   --    CF-07 F1 surface equals the damper's previous command   CF-08 one lost LRU, an outlier, a runaway and a
   --    hardware fault leave the surface unchanged   CF-09 which LRU stops driving, and when
   --    CF-10 negative control   CF-11 the surface is held   CF-12 sensor fault plus actuator fault

--  WHAT THIS DOES NOT COVER
   -- all three LRUs share one damper, so a failed LRU never changes the damper. The surface is a one-frame lag, not a
   -- plant. Summing at the actuator, the CCDL link and the output-enable register do not exist. The sensors fail only in F8

with Ada.Text_IO;      use Ada.Text_IO;
with Ada.Command_Line;

with Fsac.Types;                 use Fsac.Types;
with Fsac.Control;
with Fsac.Control.Params;
with Fsac.Control.Pitch_Rate_Damper;
with Fsac.Signal_Mgmt;           use Fsac.Signal_Mgmt;
with Fsac.Signal_Mgmt.Cross_Check;
with Fsac.Signal_Mgmt.Voter;
with Fsac.Modes;
with Fsac.Consensus;
with Fsac.Actuator;

procedure Test_Full_Loop is

   package CTL renames Fsac.Control;
   package DMP renames Fsac.Control.Pitch_Rate_Damper;
   package CC  renames Fsac.Signal_Mgmt.Cross_Check;
   package VT  renames Fsac.Signal_Mgmt.Voter;
   package MD  renames Fsac.Modes;
   package CS  renames Fsac.Consensus;
   package AC  renames Fsac.Actuator;

   use type MD.Mode;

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

   Run_Length : constant := 40;
   type Cmd_Trace   is array (1 .. Run_Length) of Surface_Cmd;
   type Frame_From  is array (CS.Lru_Id) of Natural;
   type Offsets     is array (CS.Lru_Id) of Integer;
   type Frame_Array is array (MD.Mode) of Natural;

   Stale_Wild       : constant := 20_000;   --  what a silent LRU's stale command carries
   Runaway_Position : constant := 20_000;   --  where the runaway surface sits

   type Config is record
      Silent_From  : Frame_From;   --  first silent frame of each LRU (0: never)
      Offset       : Offsets;      --  added to the command of each LRU
      Offset_From  : Natural;      --  first frame with the offsets (0: none)
      Sensor_From  : Natural;      --  first frame of the sensor 3 hard-over (0: none)
      Runaway_From : Natural;      --  first frame of the surface runaway (0: none)
      Hw_From      : Natural;      --  frame of the actuator hardware fault (0: none)
   end record;

   No_Fault : constant Config :=
     (Silent_From  => (others => 0),
      Offset       => (others => 0),
      Offset_From  => 0,
      Sensor_From  => 0,
      Runaway_From => 0,
      Hw_From      => 0);

   type Result is record
      Commanded  : Cmd_Trace;     --  the surface command of each frame
      Damper     : Cmd_Trace;     --  the damper's output of each frame
      Final_Mode : MD.Mode;
      Healthy    : Natural;
      Degraded   : Boolean;       --  the monitor at the end
      First      : Frame_Array;   --  first frame in this mode or worse
      Stop       : Frame_From;    --  first frame each LRU no longer drives
   end record;

   function Rd (A, B, C : Body_Rate) return Reading_Set is
     ((A, True), (B, True), (C, True));

   procedure Campaign (Cfg : Config; Res : out Result) is
      Base : constant Fsac.Control.Params.Pitch_Rate_Params :=
        (Kq => 131_072, Ki_Dt => 655, Out_Limit => 32_768,
         Integrator_Limit => 6_554, Rate_Limit => 3_277);

      VS        : VT.Voter_State := VT.Initial_State;
      MS        : MD.Mode_State := MD.Initial_State;
      DS        : DMP.Damper_State := DMP.Initial_State;
      CSS       : CS.Consensus_State := CS.Initial_State;
      MON       : AC.Monitor_State := AC.Initial_Monitor;
      Out_D     : DMP.Damper_Output := (Cmd => 0, Status => CTL.Nominal);
      Vo        : VT.Voted;
      V         : AC.Voted_Command;
      R         : Reading_Set;
      Pr        : Fsac.Control.Params.Pitch_Rate_Params;
      Reports   : CS.Report_Set;
      Commanded : Surface_Cmd := 0;
      Prev      : Surface_Cmd := 0;
      Fb        : Surface_Cmd;
   begin
      Res.First     := (others => 0);
      Res.Stop      := (others => 0);
      Res.Commanded := (others => 0);
      Res.Damper    := (others => 0);

      for K in Cmd_Trace'Range loop

         --  1  what each LRU publishes this frame
         for I in CS.Lru_Id loop
            declare
               Silent : constant Boolean :=
                 Cfg.Silent_From (I) /= 0 and then K >= Cfg.Silent_From (I);
               Wild   : constant Integer :=
                 (if Silent then Stale_Wild else 0)
                 + (if Cfg.Offset_From /= 0 and then K >= Cfg.Offset_From
                    then Cfg.Offset (I) else 0);
            begin
               Reports (I) :=
                 (Fresh => not Silent,
                  Cmd   => Surface_Cmd (Integer (DS.Last_Cmd) + Wild));
            end;
         end loop;

         --  2 and 3  consensus, then the vote is the surface command
         CS.Update (CSS, Reports);
         V := AC.Vote (CSS.Health, Reports);
         Commanded := (if V.Valid then V.Cmd else Prev);

         --  4 and 5  surface feedback and the monitor
         Fb := (if Cfg.Runaway_From /= 0 and then K >= Cfg.Runaway_From
                then Runaway_Position else Prev);
         AC.Monitor_Update
           (MON, (Commanded      => Commanded,
                  Feedback       => Fb,
                  Feedback_Valid => True,
                  Hw_Fault       => Cfg.Hw_From /= 0 and then K = Cfg.Hw_From));

         --  6  sensors and the mode
         R := Rd (1000, 1_010, 1_005);
         if Cfg.Sensor_From /= 0 and then K >= Cfg.Sensor_From then
            R (3).Value := 40_000;
         end if;
         VT.Step (VS, VT.Default_Params, R, DS.Last_Cmd, Vo);

         MD.Update
           (MS,
            (Level             => Vo.Level,
             Check_Result      => Vo.Check.Result,
             Failed_Sensors    => MD.Count_Failed (CC.Health_Of (VS.Check)),
             Loop_Status       => Out_D.Status,
             Healthy_Lrus      => CS.Healthy_Count (CSS.Health),
             Actuator_Degraded => MON.Degraded));

         for M in MD.Mode loop
            if MS.Current >= M and then Res.First (M) = 0 then
               Res.First (M) := K;
            end if;
         end loop;
         for I in CS.Lru_Id loop
            if (not AC.Drives (CSS.Health, I)) and then Res.Stop (I) = 0 then
               Res.Stop (I) := K;
            end if;
         end loop;

         --  7  the damper, with the parameters of the mode in force
         if MD.Profile_Of (MS.Current).Active then
            Pr := MD.Scaled_Params (Base, MD.Profile_Of (MS.Current));
            DMP.Rebase (DS, Pr);
            DMP.Step (DS, Pr,
                      (Q_Cmd => 3_000, Q_Meas => Vo.Value, Valid => Vo.Valid),
                      Out_D);
         else
            --  Fail_Passive: the law is not run, the surface is held
            Out_D := (Cmd => DS.Last_Cmd, Status => CTL.Input_Invalid);
         end if;

         Res.Commanded (K) := Commanded;
         Res.Damper (K)    := Out_D.Cmd;
         Prev := Commanded;
      end loop;

      Res.Final_Mode := MS.Current;
      Res.Healthy    := CS.Healthy_Count (CSS.Health);
      Res.Degraded   := MON.Degraded;
   end Campaign;

   procedure Scenario
     (Tag           : String;
      Cfg           : Config;
      Want_Healthy  : Natural;
      Want_Degraded : Boolean;
      Want_Mode     : MD.Mode;
      Want_First    : Natural;
      Check_First   : Boolean;
      Want_Direct   : Natural;
      Res           : out Result)
   is
      Bound : Boolean := True;
   begin
      Campaign (Cfg, Res);

      for K in Cmd_Trace'Range loop
         if abs (Integer (Res.Commanded (K))) > 32_768 then
            Bound := False;
         end if;
      end loop;

      Check ("CF-01 healthy LRUs at the end, " & Tag, Res.Healthy = Want_Healthy);
      Check ("CF-02 the monitor at the end, " & Tag, Res.Degraded = Want_Degraded);
      Check ("CF-03 final mode, " & Tag, Res.Final_Mode = Want_Mode);
      Check ("CF-04 first frame out of Normal, " & Tag,
             (not Check_First) or else Res.First (MD.Degraded_1) = Want_First);
      Check ("CF-05 first frame in Direct or worse, " & Tag,
             Res.First (MD.Direct) = Want_Direct);
      Check ("CF-06 the surface command stays within the output limit, " & Tag, Bound);

      Put_Line ("  " & Tag & ": healthy" & Natural'Image (Res.Healthy)
                & ", monitor " & Boolean'Image (Res.Degraded)
                & ", out of Normal" & Natural'Image (Res.First (MD.Degraded_1))
                & ", Degraded_2 or worse" & Natural'Image (Res.First (MD.Degraded_2))
                & ", Direct or worse" & Natural'Image (Res.First (MD.Direct))
                & ", final " & MD.Mode'Image (Res.Final_Mode));
   end Scenario;

   Cfg : Config;
   R1, R2, R3, R4, R5, R6, R7, R8 : Result;

   Link_OK : Boolean;
   Held_OK : Boolean;

begin
   Put_Line ("FSAC full loop integration tests");

   Cfg := No_Fault;
   Scenario ("F1 no fault", Cfg, 3, False, MD.Normal, 0, True, 0, R1);

   Cfg := No_Fault;
   Cfg.Silent_From (2) := 6;
   Scenario ("F2 LRU 2 silent from 6", Cfg, 2, False, MD.Degraded_1, 9, True, 0, R2);

   Cfg := No_Fault;
   Cfg.Offset (3)   := 5_000;
   Cfg.Offset_From  := 6;
   Scenario ("F3 LRU 3 command +5000 from 6", Cfg, 2, False, MD.Degraded_1, 13, True, 0, R3);

   Cfg := No_Fault;
   Cfg.Runaway_From := 8;
   Scenario ("F4 surface runaway from 8", Cfg, 3, True, MD.Degraded_1, 17, True, 0, R4);

   Cfg := No_Fault;
   Cfg.Hw_From := 12;
   Scenario ("F5 actuator hardware fault at 12", Cfg, 3, True, MD.Degraded_1, 12, True, 0, R5);

   Cfg := No_Fault;
   Cfg.Silent_From (2) := 6;
   Cfg.Silent_From (3) := 12;
   Scenario ("F6 LRU 2 silent from 6, LRU 3 from 12", Cfg, 1, False, MD.Direct, 9, True, 15, R6);

   Cfg := No_Fault;
   Cfg.Silent_From := (others => 10);
   Scenario ("F7 all LRUs silent from 10", Cfg, 0, False, MD.Fail_Passive, 13, True, 13, R7);

   Cfg := No_Fault;
   Cfg.Sensor_From  := 6;
   Cfg.Runaway_From := 8;
   Scenario ("F8 sensor 3 hard-over from 6 and runaway from 8",
             Cfg, 3, True, MD.Degraded_2, 0, False, 0, R8);

   --  CF-07 with no fault the vote passes the damper's previous command through
   Link_OK := R1.Commanded (1) = 0;
   for K in 2 .. Run_Length loop
      if R1.Commanded (K) /= R1.Damper (K - 1) then
         Link_OK := False;
      end if;
   end loop;
   Check ("CF-07 no fault: the surface command is the damper's previous command", Link_OK);

   --  CF-08 none of these faults changes the surface command
   Check ("CF-08a one silent LRU leaves the surface command unchanged",
          R2.Commanded = R1.Commanded);
   Check ("CF-08b an outlier LRU leaves the surface command unchanged",
          R3.Commanded = R1.Commanded);
   Check ("CF-08c a surface runaway leaves the surface command unchanged",
          R4.Commanded = R1.Commanded);
   Check ("CF-08d a hardware fault flag leaves the surface command unchanged",
          R5.Commanded = R1.Commanded);

   --  CF-09 a failed LRU stops driving in the frame it is latched
   Check ("CF-09a F2: only LRU 2 stops driving, at frame 9",
          R2.Stop (1) = 0 and then R2.Stop (2) = 9 and then R2.Stop (3) = 0);
   Check ("CF-09b F3: only LRU 3 stops driving, at frame 13",
          R3.Stop (1) = 0 and then R3.Stop (2) = 0 and then R3.Stop (3) = 13);
   Check ("CF-09c F6: LRU 2 stops at frame 9, LRU 3 at frame 15, LRU 1 never",
          R6.Stop (1) = 0 and then R6.Stop (2) = 9 and then R6.Stop (3) = 15);

   --  CF-10 negative control: reaching Direct does change the surface command
   Check ("CF-10 negative control: reaching Direct changes the surface command",
          R6.Commanded /= R1.Commanded);

   --  CF-11 with every LRU silent the surface is held from the first frame without a vote
   Held_OK := True;
   for K in 10 .. Run_Length loop
      if R7.Commanded (K) /= R7.Commanded (9) then
         Held_OK := False;
      end if;
   end loop;
   Check ("CF-11 all LRUs silent: the surface command is held from frame 10", Held_OK);

   --  CF-12 a sensor fault together with an actuator fault reaches Degraded_2 no earlier than the monitor latch
   Check ("CF-12 sensor fault plus actuator fault: Degraded_2 from frame 17 or later",
          R8.First (MD.Degraded_2) >= 17);

   New_Line;
   Put_Line ("passed:" & Natural'Image (Passed));
   Put_Line ("failed:" & Natural'Image (Failures));

   if Failures > 0 then
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Test_Full_Loop;