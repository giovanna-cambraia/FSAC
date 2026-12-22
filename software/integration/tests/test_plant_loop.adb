--  ===========================================================================
--  FSAC - Flight Stability Augmentation Computer
--  ===========================================================================
--  File        : software/integration/tests/test_plant_loop.adb
--  Unit        : Test_Plant_Loop (main program, host only)
--  Language    : Ada 2012
--  Purpose     : Closed loop of the real damper with the placeholder plant
--  Requirements: docs/02_system/plant_model.md revision 2 (FHA-OI-1), runs P-2, P-3

--  PURPOSE
   -- the plant of plant_model.md (alpha, q; Za 1.0, Mq -1.0, Ma +4.0, Md +8.0, dt 328 raw) written with Fixed_Math, and
   -- the real Pitch_Rate_Damper.Step in the loop with a one-frame lag
   --    PL-01 open loop reproduces the Python trace of P-1: alpha 23838, q 47676 at frame 400
   --    PL-02 closed loop at scale 1.0 (Kq 2.0): reproduces the P-2 run, alpha 1011 at frame 400
   --    PL-03 sweep of the mode scale s = n/20, n = 20 down to 1: Kq, Ki_Dt, Out_Limit and Rate_Limit are all
   --          multiplied by s (full ADR-012 profile); Integrator_Limit stays 6554, capped at Out_Limit.
   --          The table is a result to read. A run "holds" when |alpha| at frame 400 is below alpha0

--  ORDER IN ONE FRAME
   -- the damper reads q[k], gives delta[k]; the plant steps with delta[k-1]; then delta[k-1] := delta[k]

--  HOW TO BUILD AND RUN (from software/integration/tests/)
   -- gprbuild -P fsac_integration_tests.gpr
   -- ./test_plant_loop

--  WHAT THIS DOES NOT COVER
   -- Rebase and the mode logic (each run starts from the initial damper state at its own scale, no mode change in
   -- flight), the gain schedule, any real airframe. 400 frames (2 s) may be too short to show a marginal run
   -- diverging: the column "grow" compares frame 400 with frame 200. All coefficients are invented. The plant and
   -- the damper share an author. The sweep is not a certified margin

with Ada.Text_IO;      use Ada.Text_IO;

with Fsac.Types;                 use Fsac.Types;
with Fsac.Fixed_Math;            use Fsac.Fixed_Math;
with Fsac.Control;
with Fsac.Control.Params;
with Fsac.Control.Pitch_Rate_Damper;

procedure Test_Plant_Loop is

   package PRM renames Fsac.Control.Params;
   package DMP renames Fsac.Control.Pitch_Rate_Damper;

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

   Za : constant Q16 := 65_536;       --   1.0 /s
   Mq : constant Q16 := -65_536;      --  -1.0 /s
   Ma : constant Q16 := 262_144;      --  +4.0 /s^2
   Md : constant Q16 := 524_288;      --  +8.0 /s^2 per unit command
   Dt : constant Q16 := 328;          --  5 ms

   Alpha0 : constant Q16 := 6_554;
   Frames : constant := 400;
   Sat_Raw : constant Integer := Integer (Q16'Last);

   procedure Plant_Step (Alpha, Q : in out Q16; Delta_Prev : Q16) is
      D_Alpha : constant Q16 :=
        Mul_Q (Dt, Add_Sat (Q, Neg (Mul_Q (Za, Alpha))));
      Acc     : constant Q16 :=
        Add_Sat (Add_Sat (Mul_Q (Ma, Alpha), Mul_Q (Mq, Q)),
                 Mul_Q (Md, Delta_Prev));
      D_Q     : constant Q16 := Mul_Q (Dt, Acc);
   begin
      Alpha := Add_Sat (Alpha, D_Alpha);
      Q     := Add_Sat (Q, D_Q);
   end Plant_Step;

   --  one closed-loop run at the scale N / 20 (N in 1 .. 20)
   procedure Run_Loop
     (N       : Positive;
      Final   : out Integer;
      At_200  : out Integer;
      Peak_A  : out Integer;
      Peak_C  : out Integer;
      Sat     : out Boolean)
   is
      Out_L : constant Integer := 32_768 * N / 20;
      P : constant PRM.Pitch_Rate_Params :=
        (Kq               => Gain (131_072 * N / 20),
         Ki_Dt            => Gain (655 * N / 20),
         Out_Limit        => PRM.Surface_Limit (Out_L),
         Integrator_Limit => PRM.Surface_Limit (Integer'Min (6_554, Out_L)),
         Rate_Limit       => PRM.Surface_Limit (3_277 * N / 20));
      S : DMP.Damper_State := DMP.Initial_State;
      O : DMP.Damper_Output := (Cmd => 0, Status => Fsac.Control.Nominal);
      Alpha      : Q16 := Alpha0;
      Q          : Q16 := 0;
      Delta_Prev : Surface_Cmd := 0;
   begin
      Final  := 0;
      At_200 := 0;
      Peak_A := abs Integer (Alpha);
      Peak_C := 0;
      Sat    := False;
      for K in 1 .. Frames loop
         DMP.Step (S, P,
                   (Q_Cmd  => 0,
                    Q_Meas => To_Body_Rate (Q),
                    Valid  => True),
                   O);
         Plant_Step (Alpha, Q, Delta_Prev);
         Delta_Prev := O.Cmd;

         Peak_A := Integer'Max (Peak_A, abs Integer (Alpha));
         Peak_C := Integer'Max (Peak_C, abs Integer (O.Cmd));
         if abs Integer (Alpha) >= Sat_Raw or else abs Integer (Q) >= Sat_Raw then
            Sat := True;
         end if;
         if K = 200 then
            At_200 := abs Integer (Alpha);
         end if;
      end loop;
      Final := Integer (Alpha);
   end Run_Loop;

   --  PL-04: long run at the scale N / 20, 2000 frames, |alpha| at 400, 1000, 2000
   procedure Run_Long
     (N : Positive; A400, A1000, A2000 : out Integer; Sat : out Boolean)
   is
      Out_L : constant Integer := 32_768 * N / 20;
      P : constant PRM.Pitch_Rate_Params :=
        (Kq               => Gain (131_072 * N / 20),
         Ki_Dt            => Gain (655 * N / 20),
         Out_Limit        => PRM.Surface_Limit (Out_L),
         Integrator_Limit => PRM.Surface_Limit (Integer'Min (6_554, Out_L)),
         Rate_Limit       => PRM.Surface_Limit (3_277 * N / 20));
      S : DMP.Damper_State := DMP.Initial_State;
      O : DMP.Damper_Output := (Cmd => 0, Status => Fsac.Control.Nominal);
      Alpha      : Q16 := Alpha0;
      Q          : Q16 := 0;
      Delta_Prev : Surface_Cmd := 0;
   begin
      A400 := 0; A1000 := 0; A2000 := 0; Sat := False;
      for K in 1 .. 2_000 loop
         DMP.Step (S, P,
                   (Q_Cmd  => 0,
                    Q_Meas => To_Body_Rate (Q),
                    Valid  => True),
                   O);
         Plant_Step (Alpha, Q, Delta_Prev);
         Delta_Prev := O.Cmd;
         if abs Integer (Alpha) >= Sat_Raw or else abs Integer (Q) >= Sat_Raw then
            Sat := True;
         end if;
         if K = 400 then A400 := abs Integer (Alpha); end if;
         if K = 1_000 then A1000 := abs Integer (Alpha); end if;
         if K = 2_000 then A2000 := abs Integer (Alpha); end if;
      end loop;
   end Run_Long;

   L400, L1000, L2000 : Integer;
   LSat : Boolean;

   Open_Alpha : Q16 := Alpha0;
   Open_Q     : Q16 := 0;

   Final, At_200, Peak_A, Peak_C : Integer;
   Sat       : Boolean;
   Any_Sat   : Boolean := False;
   First_Fail : Natural := 0;

begin
   Put_Line ("FSAC plant loop (P-2, P-3)");

   --  PL-01: open loop
   for K in 1 .. Frames loop
      Plant_Step (Open_Alpha, Open_Q, 0);
   end loop;
   Put_Line ("open loop, frame 400: alpha" & Integer'Image (Integer (Open_Alpha))
             & ", q" & Integer'Image (Integer (Open_Q)));
   Check ("PL-01a open-loop alpha equals the P-1 trace", Open_Alpha = 23_838);
   Check ("PL-01b open-loop q equals the P-1 trace", Open_Q = 47_676);

   --  PL-02: scale 1.0
   Run_Loop (20, Final, At_200, Peak_A, Peak_C, Sat);
   Put_Line ("closed loop, scale 1.0, frame 400: alpha" & Integer'Image (Final)
             & ", peak |alpha|" & Integer'Image (Peak_A)
             & ", peak |command|" & Integer'Image (Peak_C));
   Check ("PL-02a no state saturated", not Sat);
   Check ("PL-02b |alpha| at frame 400 is below the open-loop value",
          abs Final < Integer (Open_Alpha));
   Check ("PL-02c scale 1.0 reproduces the P-2 run (alpha 1011)", Final = 1_011);

   --  PL-03: sweep
   New_Line;
   Put_Line ("scale   Kq  Ki_Dt  Out_Lim  Rate_Lim | alpha@200 alpha@400 peak|a| peak|cmd| | result");
   for N in reverse 1 .. 20 loop
      Run_Loop (N, Final, At_200, Peak_A, Peak_C, Sat);
      Any_Sat := Any_Sat or Sat;
      declare
         Holds : constant Boolean := abs Final < Integer (Alpha0);
         Grow  : constant Boolean := abs Final > At_200;
      begin
         if not Holds and then First_Fail = 0 then
            First_Fail := N;
         end if;
         Put_Line (Integer'Image (N * 5) & "%" & Integer'Image (131_072 * N / 20)
                   & Integer'Image (655 * N / 20)
                   & Integer'Image (32_768 * N / 20)
                   & Integer'Image (3_277 * N / 20)
                   & "  |" & Integer'Image (At_200)
                   & Integer'Image (abs Final)
                   & Integer'Image (Peak_A)
                   & Integer'Image (Peak_C)
                   & "  | " & (if Holds then "holds" else "DOES NOT HOLD")
                   & (if Grow then ", still growing" else ""));
      end;
   end loop;

   New_Line;
   if First_Fail = 0 then
      Put_Line ("sweep: every scale from 100% down to 5% holds within 400 frames");
   else
      Put_Line ("sweep: first scale that does not hold (coming down from 100%):"
                & Integer'Image (First_Fail * 5) & "%");
   end if;
   Check ("PL-03a no run saturated a state", not Any_Sat);

   --  PL-04: long runs, read the numbers (no check)
   New_Line;
   Put_Line ("long run, 2000 frames: scale | alpha@400 alpha@1000 alpha@2000 | saturated");
   for N in reverse 1 .. 4 loop
      Run_Long (N, L400, L1000, L2000, LSat);
      Put_Line (Integer'Image (N * 5) & "% |" & Integer'Image (L400)
                & Integer'Image (L1000) & Integer'Image (L2000)
                & "  | " & Boolean'Image (LSat));
   end loop;

   New_Line;
   Put_Line ("passed:" & Natural'Image (Passed));
   Put_Line ("failed:" & Natural'Image (Failures));
end Test_Plant_Loop;