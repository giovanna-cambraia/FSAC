--  ===========================================================================
--  FSAC - Flight Stability Augmentation Computer
--  ===========================================================================
--  File        : software/integration/tests/test_consensus_modes.adb
--  Unit        : Test_Consensus_Modes (main program, host only)
--  Language    : Ada 2012
--  Purpose     : Integration test: LRU consensus -> mode logic -> damper
--  Requirements: HLR-CON-0006, HLR-MOD-0003, HLR-MOD-0004, HLR-MOD-0006

--  PURPOSE
   -- until this file every campaign passed Healthy_Lrus => 3. Here the number comes from Fsac.Consensus.Healthy_Count.
   -- Three LRUs are simulated: every LRU reports the damper's last command, with a fault injected in some scenarios.
   -- the question is whether an LRU fault reaches the mode logic at the right frame, and with the right mode

--  SCENARIOS (frames of 5 ms, 40 frames each; the expected frames come from ADR-001: silence limit 4, divergence limit 8)
   --    S1  no fault                           Normal, 3 healthy
   --    S2  LRU 2 silent from frame 6          failed at 9, Degraded_1, 2 healthy
   --    S3  LRU 2 silent from 6, LRU 3 from 12 LRU 3 failed at 15, Direct, 1 healthy
   --    S4  all three silent from frame 10     all failed at 13, Fail_Passive, 0 healthy (before the 12-frame sensor rule)
   --    S5  LRU 3 command +5000 from frame 6   failed at 13 (8 divergent frames), Degraded_1, 2 healthy
   --    S6  three-way split from frame 6       LRU 1 and LRU 3 failed at 13, Direct, 1 healthy (finding F-CON-4 at system level)
   -- the sensors are fault-free in every scenario

--  HOW THE EXPECTED VALUES WERE OBTAINED
   -- by hand: silence counter k at the k-th silent frame, failed when it reaches 4; divergence counter likewise, failed at 8.
   -- a disagreement is a finding for review, not a reason to edit either

--  HOW TO BUILD AND RUN (from software/integration/tests/)
   -- gprbuild -P fsac_integration_tests.gpr
   -- ./test_consensus_modes

--  TEST IDS (repeated per scenario)
   --    CI-01 healthy count   CI-02 first frame out of Normal   CI-03 final mode   CI-04 command bound
   --    CI-05 first frame in Direct or worse   CI-06 S1 equals the constant-3 run
   --    CI-07 S3 changes the command (negative control)   CI-08 S4 holds the command

--  WHAT THIS DOES NOT COVER
   -- the LRUs are simulated: all three share one damper, so a failed LRU does not change the command. Output voting, the actuator
   -- side and the CCDL link do not exist. The measurement and the actuator-degraded flag are not faulted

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

procedure Test_Consensus_Modes is

   package CTL renames Fsac.Control;
   package DMP renames Fsac.Control.Pitch_Rate_Damper;
   package CC  renames Fsac.Signal_Mgmt.Cross_Check;
   package VT  renames Fsac.Signal_Mgmt.Voter;
   package MD  renames Fsac.Modes;
   package CS  renames Fsac.Consensus;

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
   type Cmd_Trace  is array (1 .. Run_Length) of Surface_Cmd;
   type Frame_From is array (CS.Lru_Id) of Natural;
   type Offsets    is array (CS.Lru_Id) of Integer;

   No_Silence : constant Frame_From := (others => 0);
   No_Offset  : constant Offsets    := (others => 0);

   function Rd (A, B, C : Body_Rate) return Reading_Set is
     ((A, True), (B, True), (C, True));

   procedure Campaign
     (Silent_From   : Frame_From;   --  first silent frame of each LRU (0: never)
      Offset        : Offsets;      --  added to the command of each LRU
      Offset_From   : Natural;      --  first frame with the offsets (0: none)
      Use_Consensus : Boolean;      --  False: Healthy_Lrus is the constant 3
      Trace         : out Cmd_Trace;
      Final_Mode    : out MD.Mode;
      Final_Healthy : out Natural;
      First_Change  : out Natural;  --  first frame out of Normal (0: never)
      First_Direct  : out Natural)  --  first frame in Direct or worse (0: never)
   is
      Base : constant Fsac.Control.Params.Pitch_Rate_Params :=
        (Kq => 131_072, Ki_Dt => 655, Out_Limit => 32_768,
         Integrator_Limit => 6_554, Rate_Limit => 3_277);

      VS      : VT.Voter_State := VT.Initial_State;
      MS      : MD.Mode_State := MD.Initial_State;
      DS      : DMP.Damper_State := DMP.Initial_State;
      CSS     : CS.Consensus_State := CS.Initial_State;
      Out_D   : DMP.Damper_Output := (Cmd => 0, Status => CTL.Nominal);
      Vo      : VT.Voted;
      R       : Reading_Set;
      Pr      : Fsac.Control.Params.Pitch_Rate_Params;
      Reports : CS.Report_Set;
      Healthy : MD.Lru_Count := 3;
   begin
      First_Change := 0;
      First_Direct := 0;

      for K in Trace'Range loop

         --  what each LRU publishes this frame
         for I in CS.Lru_Id loop
            Reports (I) :=
              (Fresh => not (Silent_From (I) /= 0 and then K >= Silent_From (I)),
               Cmd   => Surface_Cmd
                          (Integer (DS.Last_Cmd)
                           + (if Offset_From /= 0 and then K >= Offset_From
                              then Offset (I) else 0)));
         end loop;

         if Use_Consensus then
            CS.Update (CSS, Reports);
            Healthy := CS.Healthy_Count (CSS.Health);
         end if;

         R := Rd (1000, 1_010, 1_005);
         VT.Step (VS, VT.Default_Params, R, DS.Last_Cmd, Vo);

         MD.Update
           (MS,
            (Level             => Vo.Level,
             Check_Result      => Vo.Check.Result,
             Failed_Sensors    => MD.Count_Failed (CC.Health_Of (VS.Check)),
             Loop_Status       => Out_D.Status,
             Healthy_Lrus      => Healthy,
             Actuator_Degraded => False));

         if MS.Current /= MD.Normal and then First_Change = 0 then
            First_Change := K;
         end if;
         if MS.Current >= MD.Direct and then First_Direct = 0 then
            First_Direct := K;
         end if;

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

         Trace (K) := Out_D.Cmd;
      end loop;

      Final_Mode    := MS.Current;
      Final_Healthy := (if Use_Consensus then CS.Healthy_Count (CSS.Health) else 3);
   end Campaign;

   procedure Scenario
     (Tag          : String;
      Silent_From  : Frame_From;
      Offset       : Offsets;
      Offset_From  : Natural;
      Want_Healthy : Natural;
      Want_First   : Natural;
      Want_Mode    : MD.Mode;
      Want_Direct  : Natural;
      Trace        : out Cmd_Trace)
   is
      M      : MD.Mode;
      H      : Natural;
      First  : Natural;
      Direct : Natural;
      Bound  : Boolean := True;
   begin
      Campaign (Silent_From, Offset, Offset_From, True, Trace, M, H, First, Direct);

      for K in Trace'Range loop
         if abs (Integer (Trace (K))) > 32_768 then
            Bound := False;
         end if;
      end loop;

      Check ("CI-01 healthy LRUs at the end, " & Tag, H = Want_Healthy);
      Check ("CI-02 first frame out of Normal, " & Tag, First = Want_First);
      Check ("CI-03 final mode, " & Tag, M = Want_Mode);
      Check ("CI-04 the command stays within the output limit, " & Tag, Bound);
      Check ("CI-05 first frame in Direct or worse, " & Tag, Direct = Want_Direct);

      Put_Line ("  " & Tag & ": healthy" & Natural'Image (H)
                & ", first frame out of Normal" & Natural'Image (First)
                & ", first frame in Direct or worse" & Natural'Image (Direct)
                & ", final mode " & MD.Mode'Image (M));
   end Scenario;

   T1, T2, T3, T4, T5, T6, Constant_3 : Cmd_Trace;
   M0    : MD.Mode;
   H0, F0, D0 : Natural;
   Held  : Boolean := True;

begin
   Put_Line ("FSAC consensus and mode logic integration tests");

   Scenario ("S1 no fault", No_Silence, No_Offset, 0, 3, 0, MD.Normal, 0, T1);

   Scenario ("S2 LRU 2 silent from 6", (2 => 6, others => 0), No_Offset, 0,
             2, 9, MD.Degraded_1, 0, T2);

   Scenario ("S3 LRU 2 silent from 6, LRU 3 from 12", (2 => 6, 3 => 12, others => 0),
             No_Offset, 0, 1, 9, MD.Direct, 15, T3);

   Scenario ("S4 all LRUs silent from 10", (others => 10), No_Offset, 0,
             0, 13, MD.Fail_Passive, 13, T4);

   Scenario ("S5 LRU 3 command +5000 from 6", No_Silence, (3 => 5_000, others => 0), 6,
             2, 13, MD.Degraded_1, 0, T5);

   Scenario ("S6 three-way split from 6", No_Silence, (1 => -6_000, 2 => 0, 3 => 6_000), 6,
             1, 13, MD.Direct, 13, T6);

   --  CI-06 with no fault the consensus changes nothing against the constant 3
   Campaign (No_Silence, No_Offset, 0, False, Constant_3, M0, H0, F0, D0);
   Check ("CI-06 with no fault the run equals the constant-3 run",
          T1 = Constant_3 and then M0 = MD.Normal);

   --  CI-07 negative control: Direct changes the command
   Check ("CI-07 negative control: reaching Direct changes the command trace", T3 /= T1);

   --  CI-08 in Fail_Passive the command is held from the frame before
   for K in 13 .. Run_Length loop
      if T4 (K) /= T4 (12) then
         Held := False;
      end if;
   end loop;
   Check ("CI-08 all LRUs silent: the command is held from the last frame in control",
          Held);

   New_Line;
   Put_Line ("passed:" & Natural'Image (Passed));
   Put_Line ("failed:" & Natural'Image (Failures));

   if Failures > 0 then
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Test_Consensus_Modes;