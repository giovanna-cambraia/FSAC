--  ===========================================================================
--  FSAC - Flight Stability Augmentation Computer
--  ===========================================================================
--  File        : software/integration/tests/test_gateway_isolation.adb
--  Unit        : Test_Gateway_Isolation (main program, host only)
--  Language    : Ada 2012, with C helpers (fsac_integration_gw_helpers.c)
--  Purpose     : Integration test of the gateway half of SECR-ARC-0002 and
--                SECR-TARA-0004: no gateway anomaly changes a mode, a latch
--                or a control output
--  Requirements: SECR-ARC-0002, SECR-TARA-0004

--  PURPOSE
   -- the gateway tests (test_gw_1553.c) show that a rejection moves one counter. The mode tests show how the mode logic
   -- behaves. Nothing ran both in one process. This program does, and compares

--  DESIGN
   -- the Voter, Modes and damper chain of the IT campaign of test_signal_mgmt.adb is run twice for each of four scenarios:
   -- once alone, once with the real gateway receiving hostile traffic in every frame (6 calls per frame: a flood of three valid
   -- receives and a transmit request, then two calls of random shape). Per scenario the two runs must give the same
   -- command trace, final mode, sensor 3 verdict and first Fail_Passive frame
   -- scenarios: fault-free, sensor 3 hard-over from frame 6, all sensors lost from frame 10, both
   -- a negative control checks that the comparison can see a difference (blackout against fault-free)
   -- the same runs also check the gateway: every call moved one counter, every delivered record was an accepted receive,
   -- and the traffic was not harmless (accepted, rate-limited and rejected frames all occurred)

--  THE LIMIT OF THIS TEST (read before giving it credit)
   -- the Ada campaign and the C gateway share no data, so the equality of the runs is expected by construction. What the test
   -- can show: the harness has no path from the gateway to the control chain, and the gateway behaves under this traffic as its
   -- contract says. It cannot show that no path exists in the real partitioned system. That needs the memory-map review of
   -- SECR-ARC-0001 (no map exists) and the integration with the real producers of the mode inputs (not built)
   -- its value over time: if someone later connects a gateway counter or record to the mode logic in this harness, the runs
   -- will differ and this test will fail

--  HOW TO BUILD AND RUN (from software/integration/tests/)
   -- gprbuild -P fsac_integration_tests.gpr
   -- ./test_gateway_isolation
   -- -gnata is on in the project file. The program is built without fsac.adc (it uses Ada.Text_IO)

--  TEST IDS (each repeated for the four scenarios, with the scenario in the check name)
   --    GI-01 command trace   GI-02 final mode   GI-03 sensor 3 verdict   GI-04 first Fail_Passive frame
   --    GI-05 counters and records   GI-06 traffic reached accepts   GI-07 traffic reached rejections
   --    GI-08 status codes   GI-09 negative control (once)

with Ada.Text_IO;      use Ada.Text_IO;
with Ada.Command_Line;
with Interfaces;       use Interfaces;

with Fsac.Types;                 use Fsac.Types;
with Fsac.Control;
with Fsac.Control.Params;
with Fsac.Control.Pitch_Rate_Damper;
with Fsac.Signal_Mgmt;           use Fsac.Signal_Mgmt;
with Fsac.Signal_Mgmt.Cross_Check;
with Fsac.Signal_Mgmt.Voter;
with Fsac.Modes;

procedure Test_Gateway_Isolation is

   package CTL renames Fsac.Control;
   package DMP renames Fsac.Control.Pitch_Rate_Damper;
   package CC  renames Fsac.Signal_Mgmt.Cross_Check;
   package VT  renames Fsac.Signal_Mgmt.Voter;
   package MD  renames Fsac.Modes;

   use type MD.Mode;

   --  C side
   procedure C_Gw_Init
     with Import, Convention => C, External_Name => "fsac_itest_gw_init";

   procedure C_Gw_Flood (Frame : Unsigned_32)
     with Import, Convention => C, External_Name => "fsac_itest_gw_flood";

   function C_Gw_Step (Frame : Unsigned_32; Rnd : Unsigned_32) return Unsigned_32
     with Import, Convention => C, External_Name => "fsac_itest_gw_step";

   function C_Gw_Calls return Unsigned_32
     with Import, Convention => C, External_Name => "fsac_itest_gw_calls";

   function C_Gw_Popped return Unsigned_32
     with Import, Convention => C, External_Name => "fsac_itest_gw_popped";

   function C_Gw_Counter (Which : Unsigned_32) return Unsigned_32
     with Import, Convention => C, External_Name => "fsac_itest_gw_counter";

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

   --  deterministic traffic generator (fixed seed, repeatable)
   Seed : Unsigned_32 := 16#00C0FFEE#;

   procedure Next_Rnd (Value : out Unsigned_32) is
   begin
      Seed  := Seed * 1_664_525 + 1_013_904_223;   --  modular: wraps by definition
      Value := Seed;
   end Next_Rnd;

   Gw_Bad_Status : Natural := 0;
   --  calls whose status was not one of the codes of a real gateway outcome

   --  the campaign of test_signal_mgmt.adb, with the gateway switched in
   Run_Length : constant := 40;
   type Cmd_Trace is array (1 .. Run_Length) of Surface_Cmd;

   function Rd (A, B, C : Body_Rate) return Reading_Set is
     ((A, True), (B, True), (C, True));

   procedure Campaign
     (Fault_From         : Natural;   --  first frame of the sensor 3 hard-over (0: none)
      Blackout_From      : Natural;   --  first frame with every sensor invalid (0: none)
      Gateway            : Boolean;
      Trace              : out Cmd_Trace;
      Final_Mode         : out MD.Mode;
      Sensor_3_Failed    : out Boolean;
      First_Fail_Passive : out Natural)
   is
      Base : constant Fsac.Control.Params.Pitch_Rate_Params :=
        (Kq => 131_072, Ki_Dt => 655, Out_Limit => 32_768,
         Integrator_Limit => 6_554, Rate_Limit => 3_277);

      VS    : VT.Voter_State := VT.Initial_State;
      MS    : MD.Mode_State := MD.Initial_State;
      DS    : DMP.Damper_State := DMP.Initial_State;
      Out_D : DMP.Damper_Output := (Cmd => 0, Status => CTL.Nominal);
      Vo    : VT.Voted;
      R     : Reading_Set;
      Pr    : Fsac.Control.Params.Pitch_Rate_Params;
      Rnd   : Unsigned_32;
      Code  : Unsigned_32;
   begin
      First_Fail_Passive := 0;

      if Gateway then
         C_Gw_Init;
         Seed := 16#00C0FFEE#;
      end if;

      for K in Trace'Range loop

         --  hostile traffic first: the worst moment is before the chain runs
         if Gateway then
            C_Gw_Flood (Unsigned_32 (K));
            for J in 1 .. 2 loop
               Next_Rnd (Rnd);
               Code := C_Gw_Step (Unsigned_32 (K), Rnd);
               if not (Code = 0 or else Code = 1 or else (Code >= 4 and then Code <= 11)) then
                  Gw_Bad_Status := Gw_Bad_Status + 1;
               end if;
            end loop;
         end if;

         R := Rd (1000, 1_010, 1_005);
         if Fault_From /= 0 and then K >= Fault_From then
            R (3).Value := 40_000;
         end if;
         if Blackout_From /= 0 and then K >= Blackout_From then
            R (1).Valid := False;
            R (2).Valid := False;
            R (3).Valid := False;
         end if;

         VT.Step (VS, VT.Default_Params, R, DS.Last_Cmd, Vo);
         MD.Update
           (MS,
            (Level             => Vo.Level,
             Check_Result      => Vo.Check.Result,
             Failed_Sensors    => MD.Count_Failed (CC.Health_Of (VS.Check)),
             Loop_Status       => Out_D.Status,
             Healthy_Lrus      => 3,
             Actuator_Degraded => False));

         if MS.Current = MD.Fail_Passive and then First_Fail_Passive = 0 then
            First_Fail_Passive := K;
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

      Final_Mode      := MS.Current;
      Sensor_3_Failed := VS.Check (3).Health = Failed;
   end Campaign;

   function Count_Image (N : Unsigned_32) return String is
     (Unsigned_32'Image (N));

   procedure Run_Scenario
     (Tag           : String;
      Fault_From    : Natural;
      Blackout_From : Natural;
      Alone         : out Cmd_Trace)
   is
      With_Gw        : Cmd_Trace;
      M_Alone, M_Gw  : MD.Mode;
      F3_Alone, F3_Gw : Boolean;
      FP_Alone, FP_Gw : Natural;

      Calls, Total, Popped : Unsigned_32;
      Other_Rej : Unsigned_32;
   begin
      Gw_Bad_Status := 0;
      Campaign (Fault_From, Blackout_From, False, Alone, M_Alone, F3_Alone, FP_Alone);
      Campaign (Fault_From, Blackout_From, True, With_Gw, M_Gw, F3_Gw, FP_Gw);

      Check ("GI-01 command trace identical with and without the gateway, " & Tag,
             Alone = With_Gw);
      Check ("GI-02 final mode identical, " & Tag, M_Alone = M_Gw);
      Check ("GI-03 sensor 3 verdict identical, " & Tag, F3_Alone = F3_Gw);
      Check ("GI-04 first Fail_Passive frame identical, " & Tag, FP_Alone = FP_Gw);

      Calls := C_Gw_Calls;
      Total := 0;
      for I in 0 .. 9 loop
         Total := Total + C_Gw_Counter (Unsigned_32 (I));
      end loop;
      Popped := C_Gw_Popped;

      Check ("GI-05 every call moved one counter and every record was an accepted receive, "
             & Tag,
             Calls = 6 * Run_Length and then Total = Calls
             and then Popped = C_Gw_Counter (0));

      Check ("GI-06 the traffic included accepted receives and accepted transmits, " & Tag,
             C_Gw_Counter (0) > 0 and then C_Gw_Counter (1) > 0);

      Other_Rej := C_Gw_Counter (2) + C_Gw_Counter (3) + C_Gw_Counter (4)
                + C_Gw_Counter (5) + C_Gw_Counter (6) + C_Gw_Counter (7);
      Check ("GI-07 the traffic included rate-limited and other rejected frames, " & Tag,
             C_Gw_Counter (8) > 0 and then Other_Rej > 0);

      Check ("GI-08 every gateway status was a defined outcome, " & Tag,
             Gw_Bad_Status = 0);

      Put_Line ("  " & Tag & ": calls" & Count_Image (Calls)
                & ", accepted rx" & Count_Image (C_Gw_Counter (0))
                & ", accepted tx" & Count_Image (C_Gw_Counter (1))
                & ", rate" & Count_Image (C_Gw_Counter (8))
                & ", other rejections" & Count_Image (Other_Rej)
                & ", final mode " & MD.Mode'Image (M_Gw)
                & ", first Fail_Passive frame" & Natural'Image (FP_Gw));
   end Run_Scenario;

   T_Clean, T_Fault, T_Dark, T_Both : Cmd_Trace;

begin
   Put_Line ("FSAC gateway isolation tests");

   Run_Scenario ("fault-free", 0, 0, T_Clean);
   Run_Scenario ("sensor 3 hard-over from frame 6", 6, 0, T_Fault);
   Run_Scenario ("all sensors lost from frame 10", 0, 10, T_Dark);
   Run_Scenario ("hard-over from frame 6, all lost from frame 25", 6, 25, T_Both);

   --  negative control: the comparison used above must be able to see a difference
   Check ("GI-09 negative control: a blackout changes the command trace", T_Clean /= T_Dark);

   New_Line;
   Put_Line ("passed:" & Natural'Image (Passed));
   Put_Line ("failed:" & Natural'Image (Failures));

   if Failures > 0 then
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Test_Gateway_Isolation;