--  ===========================================================================
--  FSAC - Flight Stability Augmentation Computer
--  ===========================================================================
--  File        : software/core_spark/tests/test_damper_vectors.adb
--  Unit        : Test_Damper_Vectors (main program, host only)
--  Language    : Ada 2012
--  Purpose     : Compares Pitch_Rate_Damper.Step with the reference model
--  Requirements: HLR-CTL-0020 .. 0022, 0026 .. 0030

--  PURPOSE
   -- verification/requirements_tests/reference_model.py implements the control law again in plain integers, from the
   -- header text and the requirement statements, without reading the body. It writes test vectors: parameter sets, then
   -- frames with the inputs and the expected command, integrator, hold counter and status under two readings of the
   -- anti-windup rule (A: the demand before this frame's integrator step; B: after it)
   -- this program feeds every frame to the real damper and counts, per reading, the frames that differ and in which field

--  HOW IT DECIDES
   --    CV-01 the file was read without a format error, and has frames
   --    CV-02 the damper agrees with at least one reading on EVERY frame of EVERY sequence
   --    CV-03 the vectors separate the two readings (otherwise CV-02 says nothing)
   -- the line "agrees with reading:" names the reading. After the first run the campaign locks that name

--  HOW TO BUILD AND RUN (from software/core_spark/tests/)
   -- gnatmake -gnat2012 -gnata -gnato -o test_damper_vectors test_damper_vectors.adb \
   --   -I../src -I../src/types -I../src/math -I../src/params -I../src/control
   -- python ../../../verification/requirements_tests/reference_model.py --vectors ../../../build/campaign/damper_vectors.csv
   -- ./test_damper_vectors ../../../build/campaign/damper_vectors.csv

--  WHAT THIS DOES NOT COVER
   -- Rebase, Make_Params and the gain schedule. Closed-loop behaviour. Whether the law is right. The model and the
   -- hand-derived tests share an author, so the independence is of reading, not of author

with Ada.Text_IO;      use Ada.Text_IO;
with Ada.Command_Line;

with Fsac.Types;                 use Fsac.Types;
with Fsac.Control;
with Fsac.Control.Params;
with Fsac.Control.Pitch_Rate_Damper;

procedure Test_Damper_Vectors is

   package CTL renames Fsac.Control;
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

   type Field_Array is array (1 .. 16) of Integer;

   --  Splits one comma separated line. A token that starts with a capital letter is stored as the code of that
   --  letter (the record type and the status), any other token as an integer
   procedure Split
     (Line : String;
      F    : out Field_Array;
      N    : out Natural;
      Ok   : out Boolean)
   is
      First : Positive := Line'First;
   begin
      F  := (others => 0);
      N  := 0;
      Ok := True;
      for I in Line'First .. Line'Last + 1 loop
         if I > Line'Last or else Line (I) = ',' then
            if I > First then
               declare
                  Tok : constant String := Line (First .. I - 1);
               begin
                  N := N + 1;
                  if N > F'Last then
                     Ok := False;
                  elsif Tok (Tok'First) in 'A' .. 'Z' then
                     F (N) := Character'Pos (Tok (Tok'First));
                  else
                     F (N) := Integer'Value (Tok);
                  end if;
               exception
                  when Constraint_Error =>
                     Ok := False;
               end;
            else
               Ok := False;
            end if;
            First := I + 1;
         end if;
      end loop;
   end Split;

   function Status_Code (S : CTL.Loop_Status) return Integer is
     (case S is
        when CTL.Nominal       => Character'Pos ('N'),
        when CTL.Rate_Limited  => Character'Pos ('R'),
        when CTL.Saturated     => Character'Pos ('S'),
        when CTL.Input_Invalid => Character'Pos ('I'));

   Max_Shown : constant := 3;

   type Reading_Id   is (Reading_A, Reading_B);
   type Field_Kind   is (Cmd_Field, Int_Field, Hold_Field, Status_Field);
   type Counts       is array (Reading_Id) of Natural;
   type Field_Counts is array (Reading_Id, Field_Kind) of Natural;

   Frames_Differ : Counts       := (others => 0);
   Shown         : Counts       := (others => 0);
   By_Field      : Field_Counts := (others => (others => 0));

   File   : File_Type;
   Buffer : String (1 .. 512);
   Last   : Natural;
   F      : Field_Array;
   N      : Natural;
   Ok     : Boolean;

   Sequences : Natural := 0;
   Frames    : Natural := 0;
   Bad_Lines : Natural := 0;
   Seq_Id    : Integer := 0;

   P : PRM.Pitch_Rate_Params :=
     (Kq => 131_072, Ki_Dt => 655, Out_Limit => 32_768,
      Integrator_Limit => 6_554, Rate_Limit => 3_277);
   S : DMP.Damper_State := DMP.Initial_State;
   O : DMP.Damper_Output := (Cmd => 0, Status => CTL.Nominal);

begin
   Put_Line ("FSAC damper vector comparison");

   if Ada.Command_Line.Argument_Count /= 1 then
      Put_Line ("usage: test_damper_vectors <vector file>");
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
      return;
   end if;

   Open (File, In_File, Ada.Command_Line.Argument (1));
   while not End_Of_File (File) loop
      Get_Line (File, Buffer, Last);
      if Last > 0 and then Buffer (Last) = ASCII.CR then
         Last := Last - 1;
      end if;

      if Last > 0 then
         Split (Buffer (1 .. Last), F, N, Ok);

         if not Ok then
            Bad_Lines := Bad_Lines + 1;

         elsif Buffer (1) = 'S' and then N = 7 then
            Sequences := Sequences + 1;
            Seq_Id    := F (2);
            P := (Kq               => Gain (F (3)),
                  Ki_Dt            => Gain (F (4)),
                  Out_Limit        => PRM.Surface_Limit (F (5)),
                  Integrator_Limit => PRM.Surface_Limit (F (6)),
                  Rate_Limit       => PRM.Surface_Limit (F (7)));
            S := DMP.Initial_State;

         elsif Buffer (1) = 'F' and then N = 14 then
            Frames := Frames + 1;
            DMP.Step (S, P,
                      (Q_Cmd  => Body_Rate (F (4)),
                       Q_Meas => Body_Rate (F (5)),
                       Valid  => F (6) = 1),
                      O);

            declare
               Got_Cmd  : constant Integer := Integer (O.Cmd);
               Got_Int  : constant Integer := Integer (S.Integrator);
               Got_Hold : constant Integer := Integer (S.Hold);
               Got_St   : constant Integer := Status_Code (O.Status);
            begin
               for R in Reading_Id loop
                  declare
                     B   : constant Positive := (if R = Reading_A then 7 else 11);
                     Bad : Boolean := False;
                  begin
                     if Got_Cmd /= F (B) then
                        By_Field (R, Cmd_Field) := By_Field (R, Cmd_Field) + 1;
                        Bad := True;
                     end if;
                     if Got_Int /= F (B + 1) then
                        By_Field (R, Int_Field) := By_Field (R, Int_Field) + 1;
                        Bad := True;
                     end if;
                     if Got_Hold /= F (B + 2) then
                        By_Field (R, Hold_Field) := By_Field (R, Hold_Field) + 1;
                        Bad := True;
                     end if;
                     if Got_St /= F (B + 3) then
                        By_Field (R, Status_Field) := By_Field (R, Status_Field) + 1;
                        Bad := True;
                     end if;

                     if Bad then
                        Frames_Differ (R) := Frames_Differ (R) + 1;
                        if Shown (R) < Max_Shown then
                           Shown (R) := Shown (R) + 1;
                           Put_Line ("  differs from " & Reading_Id'Image (R)
                                     & " at sequence" & Integer'Image (Seq_Id)
                                     & " frame" & Integer'Image (F (3))
                                     & " (q_cmd" & Integer'Image (F (4))
                                     & ", q_meas" & Integer'Image (F (5))
                                     & ", valid" & Integer'Image (F (6))
                                     & "): got cmd" & Integer'Image (Got_Cmd)
                                     & " int" & Integer'Image (Got_Int)
                                     & " hold" & Integer'Image (Got_Hold)
                                     & " status " & Character'Val (Got_St)
                                     & ", want cmd" & Integer'Image (F (B))
                                     & " int" & Integer'Image (F (B + 1))
                                     & " hold" & Integer'Image (F (B + 2))
                                     & " status " & Character'Val (F (B + 3)));
                        end if;
                     end if;
                  end;
               end loop;
            end;

         else
            Bad_Lines := Bad_Lines + 1;
         end if;
      end if;
   end loop;
   Close (File);

   New_Line;
   Put_Line ("sequences" & Natural'Image (Sequences) & ", frames" & Natural'Image (Frames)
             & ", format errors" & Natural'Image (Bad_Lines));
   for R in Reading_Id loop
      Put_Line ("vs " & Reading_Id'Image (R) & ": frames that differ"
                & Natural'Image (Frames_Differ (R))
                & " (command" & Natural'Image (By_Field (R, Cmd_Field))
                & ", integrator" & Natural'Image (By_Field (R, Int_Field))
                & ", hold" & Natural'Image (By_Field (R, Hold_Field))
                & ", status" & Natural'Image (By_Field (R, Status_Field)) & ")");
   end loop;

   if Frames_Differ (Reading_A) = 0 and then Frames_Differ (Reading_B) /= 0 then
      Put_Line ("agrees with reading: A");
   elsif Frames_Differ (Reading_B) = 0 and then Frames_Differ (Reading_A) /= 0 then
      Put_Line ("agrees with reading: B");
   elsif Frames_Differ (Reading_A) = 0 then
      Put_Line ("agrees with reading: both");
   else
      Put_Line ("agrees with reading: neither");
   end if;

   Check ("CV-01 the file was read without a format error and has frames",
          Bad_Lines = 0 and then Frames > 0 and then Sequences > 0);
   Check ("CV-02 the damper agrees with at least one reading on every frame",
          Frames_Differ (Reading_A) = 0 or else Frames_Differ (Reading_B) = 0);
   Check ("CV-03 the vectors separate the two readings",
          Frames_Differ (Reading_A) /= 0 or else Frames_Differ (Reading_B) /= 0);

   New_Line;
   Put_Line ("passed:" & Natural'Image (Passed));
   Put_Line ("failed:" & Natural'Image (Failures));

   if Failures > 0 then
      Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
   end if;
end Test_Damper_Vectors;