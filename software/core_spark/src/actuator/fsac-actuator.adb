--  ===========================================================================
--  FSAC - Flight Stability Augmentation Computer
--  ===========================================================================
--  File        : software/core_spark/src/actuator/fsac-actuator.adb
--  Package     : Fsac.Actuator  (body)
--  Language    : Ada 2012 / SPARK 2014
--  SPARK_Mode  : On
--
--  PURPOSE
--    Implements Vote (median of three, midpoint of two, the single command of
--    one, nothing for none), Monitor_Update (tracking counter, then the
--    one-way latch) and Monitor_Reset.
--
--  THE TWO-SOURCE VALUE
--    The midpoint is the sum of the two commands divided by two with Ada
--    integer division, which truncates toward zero. The sum of two
--    Surface_Cmd values cannot overflow Integer.

package body Fsac.Actuator
  with SPARK_Mode => On
is

   function Mid (A, B : Surface_Cmd) return Surface_Cmd is
     (Surface_Cmd ((Integer (A) + Integer (B)) / 2))
     with Global => null;

   function Vote
     (H       : Consensus.Health_Array;
      Reports : Consensus.Report_Set) return Voted_Command
   is
      U1 : constant Boolean := Usable (H (1), Reports (1));
      U2 : constant Boolean := Usable (H (2), Reports (2));
      N  : constant Source_Count := Usable_Count (H, Reports);
   begin
      if N = 3 then
         return (Valid   => True,
                 Sources => 3,
                 Cmd     => Consensus.Median
                              (Reports (1).Cmd, Reports (2).Cmd, Reports (3).Cmd));

      elsif N = 2 then
         if not U1 then
            return (Valid   => True,
                    Sources => 2,
                    Cmd     => Mid (Reports (2).Cmd, Reports (3).Cmd));
         elsif not U2 then
            return (Valid   => True,
                    Sources => 2,
                    Cmd     => Mid (Reports (1).Cmd, Reports (3).Cmd));
         else
            return (Valid   => True,
                    Sources => 2,
                    Cmd     => Mid (Reports (1).Cmd, Reports (2).Cmd));
         end if;

      elsif N = 1 then
         if U1 then
            return (Valid => True, Sources => 1, Cmd => Reports (1).Cmd);
         elsif U2 then
            return (Valid => True, Sources => 1, Cmd => Reports (2).Cmd);
         else
            return (Valid => True, Sources => 1, Cmd => Reports (3).Cmd);
         end if;

      else
         return (Valid => False, Sources => 0, Cmd => 0);
      end if;
   end Vote;

   procedure Monitor_Update
     (State : in out Monitor_State;
      I     : Monitor_Input)
   is
      New_Run : constant Modes.Frame_Run :=
        Modes.Next_Run (State.Track_Frames, Tracking_Bad (I));
   begin
      State := (Track_Frames => New_Run,
                Degraded     => State.Degraded
                                or else I.Hw_Fault
                                or else New_Run >= Track_Limit);
   end Monitor_Update;

   procedure Monitor_Reset (State : out Monitor_State) is
   begin
      State := Initial_Monitor;
   end Monitor_Reset;

end Fsac.Actuator;