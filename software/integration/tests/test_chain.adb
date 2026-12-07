--  ===========================================================================
--  FSAC - Flight Stability Augmentation Computer
--  ===========================================================================
--  File        : software/integration/tests/test_chain.adb
--  Unit        : Test_Chain (main program, host only)
--  Language    : Ada 2012
--  Purpose     : Integration test of the parameter chain, end to end
--  Requirements: HLR-CTL-0033, HLR-CTL-0034, HLR-MOD-0014, HLR-MOD-0015

--  PURPOSE
   -- each unit of the chain has its own proof and its own tests; nothing ran the whole chain until this file:
   --      Schedule_Gain (dynamic pressure -> Kq, Ki_Dt)
   --      Make_Params   (gains + fixed limits -> parameter set)
   --      Scaled_Params (parameter set + mode profile -> reduced set)
   --      Rebase        (damper state brought inside the new limits)
   --      Step          (the control law)
   -- the questions are about the JOINTS: does the set stay valid at every dynamic pressure in every active mode,
   -- does authority only go down as the mode gets worse, and what does the surface do in the frame where the mode changes

--  WHAT THE FRAME RUN DOES
   -- 90 frames, open loop (the measurement does not react to the command), q_cmd = +-1.0 rad/s and q_meas = 0, so the
   -- demand is always far above the limit and the output sits on the limit of the mode in force.
   -- frames 1..30 Normal, 31..60 Degraded_2, 61..90 Direct; dynamic pressure grows by 90_000 raw per frame
   -- the run is made once with a positive error and once with a negative one, which also gives negative saturation
   -- and the negative side of the Rebase clamp a first test (finding F-6 of HLR_CTL.md)

--  HOW THE EXPECTED VALUES WERE OBTAINED
   -- by hand, as in test_core.adb. Chain at 5 kPa (Schedule_Gain gives Kq 49_153, Ki_Dt 750, see G-03 of test_core):
   --    Degraded_2, scale 45_875: Kq 49_153 * 45_875 / 65_536 = 34_406.9 -> 34_406 ; Ki_Dt 524.99 -> 524
   --                              Out_Limit 32_768 -> 22_937 ; Rate_Limit 3_277 -> 2_293 (as MD-09b)
   --    Direct, scale 32_768    : Kq 24_576.5 -> 24_576 ; Ki_Dt 375 ; Out_Limit 16_384 ; Rate_Limit 1_638 (as MD-09d)
   --    Integrator_Limit stays 6_554 in both (it is below the new Out_Limit)
   -- mode change at frame 31: the command was 32_768, Rebase clamps it to the new Out_Limit 22_937, so the observed step is
   -- 9_831. At frame 61: 22_937 -> 16_384, step 6_553. Both are far above the Rate_Limit of the new mode (2_293, 1_638).
   -- That is what HLR-CTL-0034 says Rebase does. The test records it and checks the bound it must obey (see CH-03e);
   -- whether the surface may jump like that is a design question, not a test result (finding F-INT-1 in the handoff)
   -- a disagreement between these numbers and the program is a finding for review, not a reason to edit either

--  HOW TO BUILD AND RUN (from software/integration/tests/)
   -- gnatmake -gnat2012 -gnata -gnato -o test_chain test_chain.adb \
   --   -I../../core_spark/src -I../../core_spark/src/types -I../../core_spark/src/math \
   --   -I../../core_spark/src/params -I../../core_spark/src/control \
   --   -I../../core_spark/src/signal_mgmt -I../../core_spark/src/modes
   -- ./test_chain
   -- -gnata is required: the predicates and preconditions are evaluated, so an invalid set or a rejected profile stops
   -- the program at the place where it happens

--  NOTE ON THE RESTRICTIONS FILE
   -- this program uses Ada.Text_IO, which fsac.adc forbids, so it is built without fsac.adc (as test_core and test_signal_mgmt)

--  NOTE ON THE FIXTURE
   -- Sched is a COPY of the schedule in test_core.adb. If one changes, the other must follow

--  TEST IDS
   --    CH-01  values at one pressure       CH-02  every pressure, every mode
   --    CH-03  the 90-frame run             CH-04  positive and negative runs mirror each other

--  WHAT THIS DOES NOT COVER
   -- Fail_Passive (Scaled_Params refuses it, MD-10); invalid input in the chain; closed-loop behaviour (the plant does not
   -- react); the real producers of the mode inputs; timing. All parameters are placeholders

with Ada.Text_IO;      use Ada.Text_IO;
with Ada.Command_Line;

with Fsac.Types;                 use Fsac.Types;
with Fsac.Control;
with Fsac.Control.Params;        use Fsac.Control.Params;
with Fsac.Control.Gain_Schedule;
with Fsac.Control.Pitch_Rate_Damper;
with Fsac.Modes;

procedure Test_Chain is

   package CTL renames Fsac.Control;
   package GS  renames Fsac.Control.Gain_Schedule;
   package DMP renames Fsac.Control.Pitch_Rate_Damper;
   package MD  renames Fsac.Modes;

   use type MD.Mode;
   use type CTL.Loop_Status;

   Passed : Natural := 0;
   Failed : Natural := 0;

   procedure Check (Name : String; Condition : Boolean) is
   begin
      if Condition then
         Passed := Passed + 1;
      else
         Failed := Failed + 1;
         Put_Line ("FAIL  " & Name);
      end if;
   end Check;

   procedure Check_Q (Name : String; Got : Q16; Expected : Q16) is
   begin
      if Got = Expected then
         Passed := Passed + 1;
      else
         Failed := Failed + 1;
         Put_Line
           ("FAIL  " & Name & ": got" & Q16'Image (Got)
            & ", expected" & Q16'Image (Expected));
      end if;
   end Check_Q;

   --  fixture: copy of the schedule of test_core.adb
   Sched : constant Valid_Gain_Schedule :=
     (Q_Break  => (0, 655_360, 1_310_720, 1_966_080,
                   2_949_120, 3_932_160, 5_898_240, 7_864_320),
      Kq       => (32_768, 65_536, 131_072, 196_608,
                   196_608, 131_072, 98_304, 65_536),
      Ki_Dt    => (500, 1_000, 1_000, 1_500, 1_500, 1_000, 1_000, 500),
      Inv_Span => (6_554, 6_554, 6_554, 4_369, 4_369, 2_185, 2_185));

   Limits : constant DMP.Limit_Set :=
     (Out_Limit        => 32_768,
      Integrator_Limit => 6_554,
      Rate_Limit       => 3_277);

   subtype Active_Mode is MD.Mode range MD.Normal .. MD.Direct;
   --  Scaled_Params needs an active profile (HLR-MOD-0016)

   function KPa (Whole : Natural; Frac_Raw : Natural := 0)
     return Dyn_Pressure is
     (Dyn_Pressure (Whole * 65_536 + Frac_Raw));

   function Base_At (Q : Dyn_Pressure) return Pitch_Rate_Params is
     (DMP.Make_Params (GS.Schedule_Gain (Sched, Q), Limits));

   function Chain_At (Q : Dyn_Pressure; M : Active_Mode)
     return Pitch_Rate_Params is
     (MD.Scaled_Params (Base_At (Q), MD.Profile_Of (M)));

   function Is_Valid (P : Pitch_Rate_Params) return Boolean is
     (P.Kq > 0
      and then P.Out_Limit > 0
      and then P.Rate_Limit > 0
      and then P.Integrator_Limit <= P.Out_Limit
      and then P.Integrator_Limit <= Max_Integrator_Authority);

   --  CH-01 values at one pressure
   procedure Test_Values is
      Q  : constant Dyn_Pressure := KPa (5);
      B  : constant Pitch_Rate_Params := Base_At (Q);
      N  : constant Pitch_Rate_Params := Chain_At (Q, MD.Normal);
      D1 : constant Pitch_Rate_Params := Chain_At (Q, MD.Degraded_1);
      D2 : constant Pitch_Rate_Params := Chain_At (Q, MD.Degraded_2);
      Dr : constant Pitch_Rate_Params := Chain_At (Q, MD.Direct);
   begin
      Check_Q ("CH-01a Kq after Make_Params at 5 kPa", B.Kq, 49_153);
      Check_Q ("CH-01b Ki_Dt after Make_Params at 5 kPa", B.Ki_Dt, 750);
      Check ("CH-01c the fixed limits pass through Make_Params",
             B.Out_Limit = 32_768 and then B.Integrator_Limit = 6_554
             and then B.Rate_Limit = 3_277);
      Check ("CH-01d Normal leaves the scheduled set unchanged", N = B);
      Check ("CH-01e Degraded_1 leaves the scheduled set unchanged", D1 = B);
      Check ("CH-01f Degraded_2 scales the scheduled set",
             D2.Kq = 34_406 and then D2.Ki_Dt = 524
             and then D2.Out_Limit = 22_937 and then D2.Rate_Limit = 2_293
             and then D2.Integrator_Limit = 6_554);
      Check ("CH-01g Direct scales the scheduled set",
             Dr.Kq = 24_576 and then Dr.Ki_Dt = 375
             and then Dr.Out_Limit = 16_384 and then Dr.Rate_Limit = 1_638
             and then Dr.Integrator_Limit = 6_554);
   end Test_Values;

   --  CH-02 every pressure of a 0.25 kPa sweep, every active mode
   procedure Test_Sweep is
      Identity_OK : Boolean := True;
      Valid_OK    : Boolean := True;
      Order_OK    : Boolean := True;
      Floor_OK    : Boolean := True;
   begin
      for I in 0 .. 512 loop
         declare
            Q  : constant Dyn_Pressure := Dyn_Pressure (I * 16_384);
            B  : constant Pitch_Rate_Params := Base_At (Q);
            N  : constant Pitch_Rate_Params := Chain_At (Q, MD.Normal);
            D2 : constant Pitch_Rate_Params := Chain_At (Q, MD.Degraded_2);
            Dr : constant Pitch_Rate_Params := Chain_At (Q, MD.Direct);
         begin
            if N /= B then
               Identity_OK := False;
            end if;

            if not (Is_Valid (B) and then Is_Valid (N)
                    and then Is_Valid (D2) and then Is_Valid (Dr))
            then
               Valid_OK := False;
            end if;

            if D2.Kq > N.Kq or else Dr.Kq > D2.Kq
              or else D2.Ki_Dt > N.Ki_Dt or else Dr.Ki_Dt > D2.Ki_Dt
              or else D2.Out_Limit > N.Out_Limit or else Dr.Out_Limit > D2.Out_Limit
              or else D2.Rate_Limit > N.Rate_Limit or else Dr.Rate_Limit > D2.Rate_Limit
              or else D2.Integrator_Limit > N.Integrator_Limit
              or else Dr.Integrator_Limit > D2.Integrator_Limit
            then
               Order_OK := False;
            end if;

            if D2.Kq < Q16'Min (B.Kq, MD.Gain_Floor)
              or else Dr.Kq < Q16'Min (B.Kq, MD.Gain_Floor)
            then
               Floor_OK := False;
            end if;
         end;
      end loop;

      Check ("CH-02a Normal is the identity at every pressure", Identity_OK);
      Check ("CH-02b every set of the chain is valid at every pressure", Valid_OK);
      Check ("CH-02c no gain and no limit grows as the mode worsens", Order_OK);
      Check ("CH-02d Kq never falls below the floor or the scheduled value", Floor_OK);
   end Test_Sweep;

   --  CH-03 the 90-frame run
   Run_Length : constant := 90;
   type Cmd_Trace is array (1 .. Run_Length) of Surface_Cmd;

   procedure Run_Frames
     (Sign    : Integer;
      Tag     : String;
      Trace   : out Cmd_Trace;
      Step_31 : out Natural;
      Step_61 : out Natural)
   is
      S         : DMP.Damper_State := DMP.Initial_State;
      O         : DMP.Damper_Output := (Cmd => 0, Status => CTL.Nominal);
      SP        : Pitch_Rate_Params := Chain_At (KPa (0), MD.Normal);
      M         : Active_Mode;
      Prev_Mode : MD.Mode := MD.Normal;
      Prev_Cmd  : Surface_Cmd := 0;
      Size      : Natural;
      Allowed   : Natural;

      Consistent_OK : Boolean := True;
      Limit_OK      : Boolean := True;
      Integrator_OK : Boolean := True;
      Rate_OK       : Boolean := True;
      Change_OK     : Boolean := True;
      Reach_OK      : Boolean := True;
   begin
      Step_31 := 0;
      Step_61 := 0;

      for K in Trace'Range loop
         M := (if K <= 30 then MD.Normal
               elsif K <= 60 then MD.Degraded_2
               else MD.Direct);
         SP := Chain_At (Dyn_Pressure (K * 90_000), M);

         DMP.Rebase (S, SP);
         DMP.Step (S, SP,
                   (Q_Cmd => Body_Rate (Sign * 65_536),
                    Q_Meas => 0,
                    Valid  => True),
                   O);

         Size := abs (Integer (O.Cmd) - Integer (Prev_Cmd));
         Trace (K) := O.Cmd;

         if not DMP.Consistent (S, SP) then
            Consistent_OK := False;
         end if;
         if abs (Integer (O.Cmd)) > Integer (SP.Out_Limit) then
            Limit_OK := False;
         end if;
         if abs (Integer (S.Integrator)) > Integer (SP.Integrator_Limit) then
            Integrator_OK := False;
         end if;

         if M = Prev_Mode then
            if Size > Integer (SP.Rate_Limit) then
               Rate_OK := False;
            end if;
         else
            --  after Rebase the previous command is at most Out_Limit away
            --  from where it was; the law then moves it by at most Rate_Limit
            Allowed := Integer'Max
                         (abs (Integer (Prev_Cmd)) - Integer (SP.Out_Limit), 0)
                       + Integer (SP.Rate_Limit);
            if Size > Allowed then
               Change_OK := False;
            end if;
         end if;

         if K = 31 then
            Step_31 := Size;
         elsif K = 61 then
            Step_61 := Size;
         end if;

         if K = 30 or else K = 60 or else K = 90 then
            if abs (Integer (O.Cmd)) /= Integer (SP.Out_Limit)
              or else O.Status /= CTL.Saturated
            then
               Reach_OK := False;
            end if;
         end if;

         Prev_Cmd  := O.Cmd;
         Prev_Mode := M;
      end loop;

      Check ("CH-03a state consistent with the scaled set, every frame, " & Tag,
             Consistent_OK);
      Check ("CH-03b command within the Out_Limit of the mode in force, " & Tag,
             Limit_OK);
      Check ("CH-03c integrator within the Integrator_Limit, " & Tag,
             Integrator_OK);
      Check ("CH-03d inside one mode the step never exceeds Rate_Limit, " & Tag,
             Rate_OK);
      Check ("CH-03e at a mode change the step is at most the Rebase clamp plus"
             & " Rate_Limit, " & Tag, Change_OK);
      Check ("CH-03f the output limit is reached at the end of each phase, " & Tag,
             Reach_OK);
      Check ("CH-03g step at frame 31 is 9831 (32768 - 22937), " & Tag,
             Step_31 = 9_831);
      Check ("CH-03h step at frame 61 is 6553 (22937 - 16384), " & Tag,
             Step_61 = 6_553);
   end Run_Frames;

   procedure Test_Frames is
      Pos, Neg           : Cmd_Trace;
      P31, P61, N31, N61 : Natural;
      Mirror_OK          : Boolean := True;
   begin
      Run_Frames (1, "positive error", Pos, P31, P61);
      Run_Frames (-1, "negative error", Neg, N31, N61);

      for K in Pos'Range loop
         if Neg (K) /= -Pos (K) then
            Mirror_OK := False;
         end if;
      end loop;
      Check ("CH-04 the negative run is the mirror of the positive run", Mirror_OK);

      Put_Line ("  command step at the mode changes (raw), positive run:"
                & Natural'Image (P31) & Natural'Image (P61)
                & ", negative run:" & Natural'Image (N31) & Natural'Image (N61));
      Put_Line ("  Rate_Limit of the new modes (raw):"
                & Q16'Image (Chain_At (KPa (0), MD.Degraded_2).Rate_Limit)
                & Q16'Image (Chain_At (KPa (0), MD.Direct).Rate_Limit));
   end Test_Frames;

begin
   Put_Line ("FSAC parameter chain tests");

   Test_Values;
   Test_Sweep;
   Test_Frames;

   New_Line;
   Put_Line ("passed:" & Natural'Image (Passed));
   Put_Line ("failed:" & Natural'Image (Failed));

   if Failed > 0 then
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Test_Chain;