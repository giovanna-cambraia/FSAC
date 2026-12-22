--  ===========================================================================
--  FSAC - Flight Stability Augmentation Computer
--  ===========================================================================
--  File        : software/integration/tests/test_plant_actuator.adb
--  Unit        : Test_Plant_Actuator (main program, host only)
--  Language    : Ada 2012
--  Purpose     : Actuator tracking monitor against a lagged feedback (run P-5)
--  Requirements: docs/02_system/plant_model.md revision 3 (F-ACT-3)

--  PURPOSE
   -- the closed loop of P-2 (Kq 2.0, plant driven by the unlagged command) with a first-order integer lag between the
   -- command and the fed-back surface: fb := fb + (cmd - fb) / N, N = 1, 2, 4, 8, 16, 32 frames (5 ms .. 160 ms).
   -- the real Fsac.Actuator.Monitor_Update compares the command with fb every frame. Reported per run: peak gap,
   -- longest run of bad frames, frame at which Degraded latches (0 = never). The numbers are READ. Checks:
   --    PA-01 with N = 1 the gap is zero and nothing latches   PA-02 no plant state saturated

--  HOW TO BUILD AND RUN (from software/integration/tests/, after adding the main to the gpr)
   -- gprbuild -P fsac_integration_tests.gpr
   -- ./test_plant_actuator

--  WHAT THIS DOES NOT COVER
   -- the lagged surface does not act on the plant (isolated version, so the loop is not physically consistent), the
   -- hardware fault flag, invalid feedback, the other LRUs, any real actuator. All values are invented

with Ada.Text_IO;      use Ada.Text_IO;

with Fsac.Types;                 use Fsac.Types;
with Fsac.Fixed_Math;            use Fsac.Fixed_Math;
with Fsac.Control;
with Fsac.Control.Params;
with Fsac.Control.Pitch_Rate_Damper;
with Fsac.Actuator;

procedure Test_Plant_Actuator is

   package PRM renames Fsac.Control.Params;
   package DMP renames Fsac.Control.Pitch_Rate_Damper;
   package ACT renames Fsac.Actuator;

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

   P : constant PRM.Pitch_Rate_Params :=
     (Kq => 131_072, Ki_Dt => 655, Out_Limit => 32_768,
      Integrator_Limit => 6_554, Rate_Limit => 3_277);

   Any_Sat    : Boolean := False;
   N1_Clean   : Boolean := True;

   procedure Run (Alpha0 : Q16; N : Positive) is
      S          : DMP.Damper_State := DMP.Initial_State;
      O          : DMP.Damper_Output := (Cmd => 0, Status => Fsac.Control.Nominal);
      M          : ACT.Monitor_State := ACT.Initial_Monitor;
      Alpha      : Q16 := Alpha0;
      Q          : Q16 := 0;
      Prev_Cmd   : Surface_Cmd := 0;
      Fb         : Integer := 0;
      Gap, Peak_Gap, Peak_Cmd : Integer := 0;
      Longest, Latched_At     : Integer := 0;
   begin
      for K in 1 .. 400 loop
         DMP.Step (S, P,
                   (Q_Cmd => 0, Q_Meas => To_Body_Rate (Q), Valid => True),
                   O);
         Fb  := Fb + (Integer (O.Cmd) - Fb) / N;
         Gap := abs (Integer (O.Cmd) - Fb);
         ACT.Monitor_Update
           (M, (Commanded      => O.Cmd,
                Feedback       => Surface_Cmd (Fb),
                Feedback_Valid => True,
                Hw_Fault       => False));

         Plant_Step (Alpha, Q, Prev_Cmd);
         Prev_Cmd := O.Cmd;

         Peak_Gap := Integer'Max (Peak_Gap, Gap);
         Peak_Cmd := Integer'Max (Peak_Cmd, abs Integer (O.Cmd));
         Longest  := Integer'Max (Longest, Integer (M.Track_Frames));
         if M.Degraded and then Latched_At = 0 then
            Latched_At := K;
         end if;
         if abs Integer (Alpha) >= Sat_Raw or else abs Integer (Q) >= Sat_Raw then
            Any_Sat := True;
         end if;
      end loop;

      Put_Line (Integer'Image (Integer (Alpha0)) & "  N" & Integer'Image (N)
                & "  | peak cmd" & Integer'Image (Peak_Cmd)
                & "  peak gap" & Integer'Image (Peak_Gap)
                & "  longest bad run" & Integer'Image (Longest)
                & "  latched at" & Integer'Image (Latched_At));
      if N = 1 and then (Peak_Gap /= 0 or else Latched_At /= 0) then
         N1_Clean := False;
      end if;
   end Run;

   Alphas : constant array (1 .. 3) of Q16 := (6_554, 26_214, 52_428);
   Lags   : constant array (1 .. 6) of Positive := (1, 2, 4, 8, 16, 32);

begin
   Put_Line ("FSAC actuator tracking monitor with lagged feedback (P-5, isolated)");
   Put_Line ("threshold" & Integer'Image (Integer (ACT.Track_Threshold))
             & ", limit" & Integer'Image (ACT.Track_Limit) & " frames");
   Put_Line ("alpha0  lag N | read the numbers");
   for A of Alphas loop
      for N of Lags loop
         Run (A, N);
      end loop;
   end loop;

   Check ("PA-01 with N = 1 the gap is zero and nothing latches", N1_Clean);
   Check ("PA-02 no plant state saturated", not Any_Sat);

   New_Line;
   Put_Line ("passed:" & Natural'Image (Passed));
   Put_Line ("failed:" & Natural'Image (Failures));
end Test_Plant_Actuator;