#!/usr/bin/env python3
# ===========================================================================
# FSAC - Flight Stability Augmentation Computer
# ===========================================================================
# File        : verification/requirements_tests/reference_model.py
# Module      : Reference model of the pitch-rate damper
# Language    : Python 3.8 or newer, standard library only
# Assurance   : Review aid, not part of the delivered software. It is NOT a
#               qualified tool: its output must be read, not trusted
# Requirements: HLR-CTL-0020 .. 0022 (the law), 0026 .. 0030 (hold, counter,
#               status), docs/03_requirements/HLR/HLR_CTL.md revision 3
#
# PURPOSE
#   Implements the control law of fsac-control-pitch_rate_damper.ads again, in
#   plain integers, from the header text and the requirement statements, WITHOUT
#   reading the Ada body. It produces expected values for the Ada damper:
#     --selftest   checks the model against the hand-derived values of
#                  software/core_spark/tests/test_core.adb (groups D-01 to D-04)
#                  and the arithmetic of N-01 to N-05, for both readings
#     --vectors F  writes randomized test vectors to the file F (format below)
#
# THE LAW (header of the damper specification, executed once per frame)
#     e      = q_cmd - q_meas                      rate error, saturated
#     P      = Kq * e
#     I'     = clamp (I + Ki_Dt * e, -I_lim, +I_lim)
#              not updated if the output is saturated and the error pushes
#              further into the saturation (anti-windup)
#     u      = P + I'
#     u_sat  = clamp (u, -Out_Limit, +Out_Limit)
#     u_out  = last + clamp (u_sat - last, -Rate_Limit, +Rate_Limit)
#   Invalid input: the command is the previous one, the integrator is
#   unchanged, the status is Input_Invalid, the hold counter goes up by one up
#   to 24. A valid frame sets the hold counter to zero.
#   Status of a valid frame: Rate_Limited when the rate limiter changed the
#   command; else Saturated when the demand u is strictly beyond Out_Limit;
#   else Nominal. At a demand exactly equal to Out_Limit the status is
#   Nominal: the header does not say so, the body does (F-12), so the model
#   follows the body there and is not independent on that point.
#
# THE TWO READINGS OF "THE OUTPUT IS SATURATED" (the text does not decide)
#   A  the demand before this frame's integrator step, P + I, is beyond the
#      position limit
#   B  the demand after the step, P + clamp (I + Ki_Dt * e), is beyond it
#   In both, the integrator is frozen when that demand is beyond Out_Limit
#   and the error has the same sign as the demand. The comparison with the
#   Ada says which reading the body implements.
#
# ARITHMETIC (from tests N-01 to N-05, not from the body of Fixed_Math)
#   Mul_Q (a, b)   (a * b) / 65536, truncated toward zero, saturated to
#                  +-(2**31 - 1)
#   Add_Sat, Sub_Sat   saturate to +-(2**31 - 1)
#
# VECTOR FILE (comma separated, one record per line, no header)
#   S,id,Kq,Ki_Dt,Out_Limit,Integrator_Limit,Rate_Limit
#   F,id,k,q_cmd,q_meas,valid,
#     cmdA,intA,holdA,stA, cmdB,intB,holdB,stB
#   valid is 1 or 0. st is N (Nominal), R (Rate_Limited), S (Saturated) or I
#   (Input_Invalid). Every sequence starts from Initial_State. Frames follow
#   their S line in order. Sequences with a frame where the saturation test is
#   exactly at the limit are dropped: the text does not say which side wins.
#
# USAGE (from the repository root)
#   python verification/requirements_tests/reference_model.py --selftest
#   python verification/requirements_tests/reference_model.py \
#          --vectors verification/requirements_tests/damper_vectors.csv
#          [--seed 1] [--sequences 300] [--frames 60]
#
# WHAT THIS DOES NOT COVER
#   Rebase, Make_Params and the gain schedule (other units). Closed-loop
#   behaviour. Whether the law is the right law. It was written by the same
#   assistant that wrote the hand-derived values it is checked against, so the
#   independence is of reading, not of author. A model that agrees with the Ada
#   shows the two readings of the text agree; it does not show the text is right.
# ===========================================================================

import argparse
import hashlib
import os
import random
import sys
from collections import namedtuple

Q16_MAX = 2**31 - 1
ONE = 65536
SURF_MAX = ONE                 # Surface_Cmd and Surface_Limit: +-1.0
GAIN_MAX = 16 * ONE            # Gain: 0.0 .. 16.0
BODY_MAX = 8 * ONE             # Body_Rate: +-8.0 rad/s
RATE_ERR_MAX = 16 * ONE        # Rate_Error: +-16.0 rad/s
INT_AUTH = 19660               # Max_Integrator_Authority
HOLD_MAX = 24                  # Max_Uncorrected_Frames

Params = namedtuple("Params", "kq ki out ilim rate")


def trunc_div(a, b):
    q = abs(a) // b
    return q if a >= 0 else -q


def sat(x):
    return max(-Q16_MAX, min(Q16_MAX, x))


def mul_q(a, b):
    return sat(trunc_div(a * b, ONE))


def add_sat(a, b):
    return sat(a + b)


def sub_sat(a, b):
    return sat(a - b)


def clamp(x, lo, hi):
    return max(lo, min(hi, x))


def sign(x):
    return (x > 0) - (x < 0)


def params_ok(p):
    return (0 < p.kq <= GAIN_MAX and 0 <= p.ki <= GAIN_MAX
            and 0 < p.out <= SURF_MAX and 0 < p.rate <= SURF_MAX
            and 0 <= p.ilim <= p.out and p.ilim <= INT_AUTH)


def step(state, p, qcmd, qmeas, valid, reading):
    """One frame. state is (integrator, last_cmd, hold). Returns
    (new_state, (cmd, status), at_limit, frozen)."""
    integ, last, hold = state
    if not valid:
        return (integ, last, min(hold + 1, HOLD_MAX)), (last, "I"), False, False

    e = clamp(qcmd - qmeas, -RATE_ERR_MAX, RATE_ERR_MAX)
    pterm = mul_q(p.kq, e)
    cand = clamp(add_sat(integ, mul_q(p.ki, e)), -p.ilim, p.ilim)

    u_test = add_sat(pterm, integ if reading == "A" else cand)
    at_limit = abs(u_test) == p.out
    frozen = abs(u_test) > p.out and e != 0 and sign(e) == sign(u_test)
    new_i = integ if frozen else cand

    u = add_sat(pterm, new_i)
    u_sat = clamp(u, -p.out, p.out)
    delta = clamp(sub_sat(u_sat, last), -p.rate, p.rate)
    out = add_sat(last, delta)

    if out != u_sat:
        status = "R"
    elif abs(u) > p.out:
        status = "S"
    else:
        status = "N"
    return (new_i, out, 0), (out, status), at_limit, frozen


def play(reading, p, frames, state=(0, 0, 0)):
    res = []
    for qc, qm, v in frames:
        state, out, _at, _frz = step(state, p, qc, qm, v, reading)
        res.append((state, out))
    return res


# ---------------------------------------------------------------------------
# self-test: the hand-derived values of test_core.adb
# ---------------------------------------------------------------------------

class Counter:
    def __init__(self):
        self.n = 0
        self.failed = 0

    def check(self, name, cond):
        self.n += 1
        if not cond:
            self.failed += 1
            print("FAIL  " + name)


def selftest():
    c = Counter()
    p1 = Params(131072, 655, 32768, 6554, 3277)    # the Params of test_core.adb

    # N-01 .. N-05: the arithmetic
    c.check("N-03a 1.0 * 1.0", mul_q(65536, 65536) == 65536)
    c.check("N-03b 2.0 * 3.0", mul_q(131072, 196608) == 393216)
    c.check("N-03e trunc positive", mul_q(3, 32768) == 1)
    c.check("N-03f trunc negative", mul_q(-3, 32768) == -1)
    c.check("N-03g tiny product is zero", mul_q(1, 1) == 0)
    c.check("N-03h tiny negative product is zero", mul_q(-1, 1) == 0)
    c.check("N-03i saturates up", mul_q(Q16_MAX, Q16_MAX) == Q16_MAX)
    c.check("N-03j saturates down", mul_q(-Q16_MAX, Q16_MAX) == -Q16_MAX)
    c.check("N-02b Add saturates up", add_sat(Q16_MAX, 1) == Q16_MAX)
    c.check("N-02e Sub exact at limit", sub_sat(0, -Q16_MAX) == Q16_MAX)

    for reading in ("A", "B"):
        t = "reading " + reading + " "

        # D-01 step response with the rate limiter active, then settling
        r = play(reading, p1, [(6554, 0, True)] * 5)
        for k, want in enumerate((3277, 6554, 9831, 13108)):
            c.check(t + "D-01 command, frame %d" % (k + 1), r[k][1][0] == want)
            c.check(t + "D-01 rate limited, frame %d" % (k + 1), r[k][1][1] == "R")
        c.check(t + "D-01 command, frame 5", r[4][1][0] == 13433)
        c.check(t + "D-01 nominal, frame 5", r[4][1][1] == "N")
        c.check(t + "D-01 integrator after frame 5", r[4][0][0] == 325)
        c.check(t + "D-01 hold counter is zero", r[4][0][2] == 0)

        # D-02 saturation and anti-windup
        r = play(reading, p1, [(65536, 0, True)] * 11)
        for k in range(1, 10):
            c.check(t + "D-02 command, frame %d" % k, r[k - 1][1][0] == 3277 * k)
            c.check(t + "D-02 rate limited, frame %d" % k, r[k - 1][1][1] == "R")
            c.check(t + "D-02 integrator frozen, frame %d" % k, r[k - 1][0][0] == 0)
        c.check(t + "D-02 command reaches the limit", r[9][1][0] == 32768)
        c.check(t + "D-02 saturated at frame 10", r[9][1][1] == "S")
        c.check(t + "D-02 command stays at the limit", r[10][1][0] == 32768)
        c.check(t + "D-02 still saturated", r[10][1][1] == "S")
        c.check(t + "D-02 integrator still frozen", r[10][0][0] == 0)

        # D-03 invalid input: hold, freeze, count, saturate the counter, recover
        good = (6554, 0, True)
        bad = (524287, -524287, False)
        r = play(reading, p1, [good, good])
        held_cmd, held_int = r[1][1][0], r[1][0][0]
        c.check(t + "D-03a command before the fault", held_cmd == 6554)
        c.check(t + "D-03b integrator before the fault", held_int == 130)
        r2 = play(reading, p1, [bad], r[1][0])
        c.check(t + "D-03c command held", r2[0][1][0] == held_cmd)
        c.check(t + "D-03d integrator frozen", r2[0][0][0] == held_int)
        c.check(t + "D-03e status is Input_Invalid", r2[0][1][1] == "I")
        c.check(t + "D-03f hold counter is 1", r2[0][0][2] == 1)
        r3 = play(reading, p1, [bad] * 30, r2[0][0])
        c.check(t + "D-03g hold counter saturates at the bound", r3[-1][0][2] == 24)
        c.check(t + "D-03h command still held", r3[-1][1][0] == held_cmd)
        r4 = play(reading, p1, [good], r3[-1][0])
        c.check(t + "D-03i hold counter cleared", r4[0][0][2] == 0)
        c.check(t + "D-03j status leaves Input_Invalid", r4[0][1][1] != "I")

        # D-04 sign symmetry
        pos = play(reading, p1, [(6554, 0, True)] * 8)
        neg = play(reading, p1, [(-6554, 0, True)] * 8)
        for k in range(8):
            c.check(t + "D-04 command mirrors, frame %d" % (k + 1),
                    neg[k][1][0] == -pos[k][1][0])
            c.check(t + "D-04 integrator mirrors, frame %d" % (k + 1),
                    neg[k][0][0] == -pos[k][0][0])
        c.check(t + "D-04 first negative command", neg[0][1][0] == -3277)

    print("SELFTEST: %d checks, %d failed" % (c.n, c.failed))
    return c.failed == 0


# ---------------------------------------------------------------------------
# vectors
# ---------------------------------------------------------------------------

def random_params(rng):
    while True:
        out = rng.choice([rng.randint(1, SURF_MAX), rng.randint(1, 4000),
                          SURF_MAX, 32768])
        ilim = rng.choice([0, rng.randint(0, min(out, INT_AUTH)),
                           min(out, INT_AUTH)])
        rate = rng.choice([rng.randint(1, 5000), rng.randint(1, SURF_MAX), 3277])
        kq = rng.choice([rng.randint(1, GAIN_MAX), rng.randint(1, 200000), 131072])
        ki = rng.choice([0, rng.randint(0, 5000), rng.randint(0, GAIN_MAX), 655])
        p = Params(kq, ki, out, ilim, rate)
        if params_ok(p):
            return p


def random_frames(rng, n):
    wide = rng.random() < 0.5
    lim = BODY_MAX if wide else 12000
    frames = []
    cur = None
    for _ in range(n):
        if cur is None or rng.random() > 0.8:
            qc = rng.randint(-lim, lim)
            qm = qc if rng.random() < 0.15 else rng.randint(-lim, lim)
            cur = (qc, qm)
        frames.append((cur[0], cur[1], rng.random() < 0.93))
    return frames


def run_both(p, frames):
    out = {}
    stats = {"at_limit": False, "frozen": 0}
    for reading in ("A", "B"):
        state = (0, 0, 0)
        rows = []
        for qc, qm, v in frames:
            state, (cmd, st), at, frz = step(state, p, qc, qm, v, reading)
            rows.append((cmd, state[0], state[2], st))
            if at:
                stats["at_limit"] = True
            if frz and reading == "A":
                stats["frozen"] += 1
        out[reading] = rows
    return out, stats


def write_vectors(path, seed, nseq, nframes):
    rng = random.Random(seed)
    lines = []
    kept = dropped = frames_total = invalid = differ = frozen = 0
    status_count = {"N": 0, "R": 0, "S": 0, "I": 0}
    while kept < nseq:
        p = random_params(rng)
        frames = random_frames(rng, nframes)
        res, stats = run_both(p, frames)
        if stats["at_limit"]:
            dropped += 1
            continue
        kept += 1
        lines.append("S,%d,%d,%d,%d,%d,%d" % (kept, p.kq, p.ki, p.out, p.ilim, p.rate))
        for k, (fr, a, b) in enumerate(zip(frames, res["A"], res["B"]), 1):
            qc, qm, v = fr
            lines.append("F,%d,%d,%d,%d,%d,%d,%d,%d,%s,%d,%d,%d,%s" %
                         ((kept, k, qc, qm, 1 if v else 0) + a + b))
            frames_total += 1
            invalid += 0 if v else 1
            status_count[a[3]] += 1
            differ += 1 if a != b else 0
        frozen += stats["frozen"]

    folder = os.path.dirname(path)
    if folder:
        os.makedirs(folder, exist_ok=True)
    data = "\n".join(lines) + "\n"
    with open(path, "w", newline="\n") as fh:
        fh.write(data)

    print("wrote %s" % path)
    print("seed %d, sequences %d (dropped %d with a saturation test exactly at the limit), "
          "frames %d" % (seed, kept, dropped, frames_total))
    print("frames by status (reading A): Nominal %d, Rate_Limited %d, Saturated %d, "
          "Input_Invalid %d" % (status_count["N"], status_count["R"],
                                status_count["S"], status_count["I"]))
    print("frames with the integrator frozen (reading A): %d" % frozen)
    print("frames where the two readings give different outputs: %d" % differ)
    print("sha256 %s" % hashlib.sha256(data.encode("ascii")).hexdigest())
    return True


def edge_sequence(rng, nframes):
    """First frame: P + I' is exactly +-Out_Limit (reading B), from the
    initial state, with ki > 0 and a non-zero integrator step, so freezing
    and updating differ. Then random frames."""
    while True:
        qm = rng.randint(-12000, 12000)
        qc = rng.randint(-12000, 12000)
        e = qc - qm
        if e == 0:
            continue
        kq = rng.randint(1, 200000)
        ki = rng.randint(1, 5000)
        ilim = rng.randint(1, INT_AUTH)
        pterm = mul_q(kq, e)
        cand = clamp(mul_q(ki, e), -ilim, ilim)
        if cand == 0 or sign(pterm) != sign(e) or sign(cand) != sign(e):
            continue
        out = abs(add_sat(pterm, cand))
        rate = rng.choice([rng.randint(1, 5000), 3277])
        prm = Params(kq, ki, out, ilim, rate)
        if out <= SURF_MAX and params_ok(prm):
            return prm, [(qc, qm, True)] + random_frames(rng, nframes - 1)


def write_edge_vectors(path, seed, nseq, nframes):
    rng = random.Random(seed)
    lines = []
    differ = 0
    for kept in range(1, nseq + 1):
        prm, frames = edge_sequence(rng, nframes)
        res, _stats = run_both(prm, frames)
        lines.append("S,%d,%d,%d,%d,%d,%d" % (kept, prm.kq, prm.ki, prm.out, prm.ilim, prm.rate))
        for k, (fr, a, b) in enumerate(zip(frames, res["A"], res["B"]), 1):
            qc, qm, v = fr
            lines.append("F,%d,%d,%d,%d,%d,%d,%d,%d,%s,%d,%d,%d,%s" %
                         ((kept, k, qc, qm, 1 if v else 0) + a + b))
            differ += 1 if a != b else 0
    folder = os.path.dirname(path)
    if folder:
        os.makedirs(folder, exist_ok=True)
    data = "\n".join(lines) + "\n"
    with open(path, "w", newline="\n") as fh:
        fh.write(data)
    print("wrote %s" % path)
    print("edge vectors: seed %d, sequences %d, frames %d (first frame of each is exactly at the limit)"
          % (seed, nseq, nseq * nframes))
    print("frames where the two readings give different outputs: %d" % differ)
    print("sha256 %s" % hashlib.sha256(data.encode("ascii")).hexdigest())
    return True


def main(argv=None):
    ap = argparse.ArgumentParser(description="FSAC damper reference model")
    ap.add_argument("--selftest", action="store_true")
    ap.add_argument("--vectors", default=None, help="write vectors to this file")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--sequences", type=int, default=300)
    ap.add_argument("--frames", type=int, default=60)
    ap.add_argument("--edge-vectors", default=None, help="write exact-limit vectors to this file")
    args = ap.parse_args(argv)

    if not args.selftest and not args.vectors and not args.edge_vectors:
        ap.print_help()
        return 2
    ok = True
    if args.selftest:
        ok = selftest() and ok
    if args.vectors:
        ok = write_vectors(args.vectors, args.seed, args.sequences, args.frames) and ok
    if args.edge_vectors:
        ok = write_edge_vectors(args.edge_vectors, args.seed, args.sequences, args.frames) and ok
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())