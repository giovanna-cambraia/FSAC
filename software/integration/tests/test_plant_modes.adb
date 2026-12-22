--  ===========================================================================
--  FSAC - Flight Stability Augmentation Computer
--  ===========================================================================
--  File        : software/integration/tests/test_plant_modes.adb
--  Unit        : Test_Plant_Modes (main program, host only)
--  Language    : Ada 2012
--  Purpose     : Mode changes with the placeholder plant in the loop (run P-4)
--  Requirements: docs/02_system/plant_model.md revision 2 (F-INT-1)

--  PURPOSE
   -- test_chain pins the command on the limit and sees steps of 9831 and 6553 raw at the mode changes. Here the plant
   -- closes the loop, so the command is whatever the damper asks for. Normal 1..30, Degraded_2 31..60, Direct 61..400,
   -- dynamic pressure fixed at 5 kPa, gains from Schedule_Gain, Make_Params and Scaled_Params, then Rebase, then Step
   -- two initial alpha values: 6554 and 26214. The numbers are READ; the only checks are
   --    PM-01 no state saturated        PM-02 the step at each change obeys the bound of CH-03e
   -- the closed-loop step at a change is usually far below the open-loop 9831: Rebase only clamps what exceeds the new
   -- Out_Limit

--  HOW TO BUILD AND RUN (from software/integration/tests/, after adding the main to the gpr)
   -- gprbuild -P fsac_integration_tests.gpr
   -- ./test_plant_modes

--  WHAT THIS DOES NOT COVER
   -- the mode logic (the mode follows a fixed table), invalid input, the gain schedule over pressure, any real airframe.
   -- Sched is a COPY of the schedule in test_core.adb. All coefficients are invented

with Ada.Text_IO;      use Ada.Text_IO;

with Fsac.Types;                 use Fsac.Types;
with Fsac.Fixed_Math;            use Fsac.Fixed_Math;
with Fsac.Control;
with Fsac.Control.Params;        use Fsac.Control.Params;
with Fsac.Control.Gain_Schedule;
with Fsac.Control.Pitch_Rate_Damper;
with Fsac.Modes;

procedure Test_Plant_Modes is

   package CTL renames Fsac.Control;
   package GS  renames Fsac.Control.Gain_Schedule;
   package DMP renames Fsac.Control.Pitch_Rate_Damper;
   package MD  renames Fsac.Modes;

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

   Sched : constant Valid_Gain_Schedule :=
     (Q_Break  => (0, 655_360, 1_310_720, 1_966_080,
                   2_949_120, 3_932_160, 5_898_240, 7_864_320),
      Kq       => (32_768, 65_536, 131_072, 196_608,
                   196_608, 131_072, 98_304, 65_536),
      Ki_Dt    => (500, 1_000, 1_000, 1_500, 1_500, 1_000, 1_000, 500),
      Inv_Span => (6_554, 6_554, 6_554, 4_369, 4_369, 2_185, 2_185));

   Limits : constant DMP.Limit_Set :=
     (Out_Limit => 32_768, Integrator_Limit => 6_554, Rate_Limit => 3_277);

   subtype Active_Mode is MD.Mode range MD.Normal .. MD.Direct;

   Q_5KPa : constant Dyn_Pressure := Dyn_Pressure (5 * 65_536);

   function Chain_At (M : Active_Mode) return Pitch_Rate_Params is
     (MD.Scaled_Params
        (DMP.Make_Params (GS.Schedule_Gain (Sched, Q_5KPa), Limits),
         MD.Profile_Of (M)));

   Za : constant Q16 := 65_536;
   Mq : constant Q16 := -65_536;
   Ma : constant Q16 := 262_144;
   Md_Gain : constant Q16 := 524_288;
   Dt : constant Q16 := 328;
   Sat_Raw : constant Integer := Integer (Q16'Last);

   procedure Plant_Step (Alpha, Q : in out Q16; Delta_Prev : Q16) is
      D_Alpha : constant Q16 :=
        Mul_Q (Dt, Add_Sat (Q, Neg (Mul_Q (Za, Alpha))));
      Acc     : constant Q16 :=
        Add_Sat (Add_Sat (Mul_Q (Ma, Alpha), Mul_Q (Mq, Q)),
                 Mul_Q (Md_Gain, Delta_Prev));
      D_Q     : constant Q16 := Mul_Q (Dt, Acc);
   begin
      Alpha := Add_Sat (Alpha, D_Alpha);
      Q     := Add_Sat (Q, D_Q);
   end Plant_Step;

   procedure Run (Alpha0 : Q16) is
      S          : DMP.Damper_State := DMP.Initial_State;
      O          : DMP.Damper_Output := (Cmd => 0, Status => CTL.Nominal);
      SP         : Pitch_Rate_Params := Chain_At (MD.Normal);
      M          : Active_Mode;
      Prev_Mode  : MD.Mode := MD.Normal;
      Prev_Cmd   : Surface_Cmd := 0;
      Alpha      : Q16 := Alpha0;
      Q          : Q16 := 0;
      Size       : Natural;
      Allowed    : Natural;
      Step_31, Step_61 : Natural := 0;
      Cmd_30, Cmd_60   : Integer := 0;
      A_30, A_60, A_90, A_400 : Integer := 0;
      Peak_A, Peak_C : Integer := abs Integer (Alpha0);
      Sat        : Boolean := False;
      Bound_OK   : Boolean := True;
   begin
      Peak_C := 0;
      for K in 1 .. 400 loop
         M := (if K <= 30 then MD.Normal
               elsif K <= 60 then MD.Degraded_2
               else MD.Direct);
         SP := Chain_At (M);

         DMP.Rebase (S, SP);
         DMP.Step (S, SP,
                   (Q_Cmd => 0, Q_Meas => To_Body_Rate (Q), Valid => True),
                   O);

         Size := abs (Integer (O.Cmd) - Integer (Prev_Cmd));
         if M /= Prev_Mode then
            Allowed := Integer'Max
                         (abs (Integer (Prev_Cmd)) - Integer (SP.Out_Limit), 0)
                       + Integer (SP.Rate_Limit);
            if Size > Allowed then
               Bound_OK := False;
            end if;
         end if;
         if K = 31 then Step_31 := Size; end if;
         if K = 61 then Step_61 := Size; end if;
         if K = 30 then Cmd_30 := Integer (O.Cmd); end if;
         if K = 60 then Cmd_60 := Integer (O.Cmd); end if;

         Plant_Step (Alpha, Q, Prev_Cmd);
         Prev_Cmd  := O.Cmd;
         Prev_Mode := M;

         Peak_A := Integer'Max (Peak_A, abs Integer (Alpha));
         Peak_C := Integer'Max (Peak_C, abs Integer (O.Cmd));
         if abs Integer (Alpha) >= Sat_Raw or else abs Integer (Q) >= Sat_Raw then
            Sat := True;
         end if;
         if K = 30 then A_30 := Integer (Alpha); end if;
         if K = 60 then A_60 := Integer (Alpha); end if;
         if K = 90 then A_90 := Integer (Alpha); end if;
         if K = 400 then A_400 := Integer (Alpha); end if;
      end loop;

      Put_Line ("alpha0" & Integer'Image (Integer (Alpha0))
                & ": alpha at 30, 60, 90, 400:" & Integer'Image (A_30)
                & Integer'Image (A_60) & Integer'Image (A_90) & Integer'Image (A_400));
      Put_Line ("   command at 30, 60:" & Integer'Image (Cmd_30) & Integer'Image (Cmd_60)
                & "; step at 31, 61:" & Integer'Image (Step_31) & Integer'Image (Step_61)
                & "; peak |alpha|" & Integer'Image (Peak_A)
                & ", peak |command|" & Integer'Image (Peak_C));
      Check ("PM-01 no state saturated, alpha0" & Integer'Image (Integer (Alpha0)), not Sat);
      Check ("PM-02 step at each mode change within the bound, alpha0"
             & Integer'Image (Integer (Alpha0)), Bound_OK);
   end Run;

begin
   Put_Line ("FSAC plant with mode changes (P-4)");
   Run (6_554);
   Run (26_214);
   New_Line;
   Put_Line ("passed:" & Natural'Image (Passed));
   Put_Line ("failed:" & Natural'Image (Failures));
end Test_Plant_Modes;