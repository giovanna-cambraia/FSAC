#!/usr/bin/env python3
# ===========================================================================
# FSAC - Flight Stability Augmentation Computer
# ===========================================================================
# File        : verification/mil/plant_model.py
# Module      : Two-state integer plant (pitch rate, placeholder), run P-1
# Language    : Python 3.8 or newer, standard library only
# Assurance   : Review aid. NOT a qualified tool. Output must be read
# Requirements: docs/02_system/plant_model.md revision 1 (FHA-OI-1)
#
# PURPOSE
#   Open-loop run P-1: command zero, small initial alpha. Shows whether the
#   state diverges near the unstable pole (+1 /s, doubling about 0.69 s, about
#   138 frames, hand estimate only). If it does not, the model is wrong
#
# DESIGN RULES
#   alpha[k+1] = alpha + dt * (q - Za * alpha)
#   q[k+1]     = q + dt * (Ma * alpha + Mq * q + Md * delta_prev)
#   All products are Mul_Q, all sums Add_Sat, imported from
#   verification/requirements_tests/reference_model.py (one definition of the
#   arithmetic). A saturated state stops the run and is reported as a finding
#
# USAGE (from the repository root)
#   python verification/mil/plant_model.py [--alpha0 656] [--frames 200]
#          [--out build/campaign/plant_p1_trace.csv]
#
# WHAT THIS DOES NOT COVER
#   The damper, the lag (delta is zero here), P-2 to P-5, any real airframe.
#   Every coefficient is invented
# ===========================================================================

import argparse
import hashlib
import math
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                "..", "requirements_tests"))
from reference_model import mul_q, add_sat, Q16_MAX  # noqa: E402

ONE = 65536
ZA = 1 * ONE          # 1.0 /s
MQ = -1 * ONE         # -1.0 /s
MA = 4 * ONE          # +4.0 /s^2 (unstable)
MD = 8 * ONE          # +8.0 /s^2 per unit command
DT = 328              # 5 ms (exact 327.68)


def step(alpha, q, delta_prev):
    d_alpha = mul_q(DT, add_sat(q, -mul_q(ZA, alpha)))
    acc = add_sat(add_sat(mul_q(MA, alpha), mul_q(MQ, q)), mul_q(MD, delta_prev))
    d_q = mul_q(DT, acc)
    return add_sat(alpha, d_alpha), add_sat(q, d_q)


def run_open_loop(alpha0, frames):
    alpha, q = alpha0, 0
    rows = [(0, alpha, q)]
    doubled = None
    saturated = None
    for k in range(1, frames + 1):
        alpha, q = step(alpha, q, 0)
        rows.append((k, alpha, q))
        if abs(alpha) >= Q16_MAX or abs(q) >= Q16_MAX:
            saturated = k
            break
        if doubled is None and abs(alpha) >= 2 * abs(alpha0):
            doubled = k
    return rows, doubled, saturated


CHECK_FRAMES = (100, 200, 280, 400)
TOL_INT_VS_FLOAT = 0.02      # integer run against float Euler
TOL_FLOAT_VS_ANALYTIC = 0.01  # float Euler against the analytic mix


def float_euler(alpha0, frames):
    """Same recursion in floats, same dt. Reference, not the plant."""
    dt = DT / ONE
    a, q = float(alpha0), 0.0
    out = {}
    for k in range(1, frames + 1):
        a, q = a + dt * (q - a), q + dt * (4 * a - q)
        out[k] = a
    return out


def analytic(alpha0, k):
    """alpha0 / 2 * (e^t + e^-3t): start q = 0 mixes the +1 and -3 modes."""
    t = k * 0.005
    return alpha0 * 0.5 * (math.exp(t) + math.exp(-3 * t))


def main(argv=None):
    ap = argparse.ArgumentParser(description="FSAC plant model, run P-1")
    ap.add_argument("--alpha0", type=int, default=6554)
    ap.add_argument("--frames", type=int, default=400)
    ap.add_argument("--out", default="build/campaign/plant_p1_trace.csv")
    a = ap.parse_args(argv)
    if a.alpha0 == 0 or a.frames < 1:
        print("alpha0 must be non-zero and frames at least 1")
        return 2

    rows, doubled, saturated = run_open_loop(a.alpha0, a.frames)
    data = "".join("%d,%d,%d\n" % r for r in rows)
    folder = os.path.dirname(a.out)
    if folder:
        os.makedirs(folder, exist_ok=True)
    with open(a.out, "w", newline="\n") as fh:
        fh.write(data)

    print("wrote %s" % a.out)
    print("P-1 open loop: alpha0 %d raw, frames run %d" % (a.alpha0, len(rows) - 1))
    print("first state: alpha %d, q %d" % rows[0][1:])
    print("last state : alpha %d, q %d (frame %d)" % (rows[-1][1], rows[-1][2], rows[-1][0]))
    print("|alpha| first reaches twice alpha0 at frame: %s"
          % (doubled if doubled is not None else "not reached"))
    if saturated is not None:
        print("FINDING: a state saturated at frame %d, run stopped" % saturated)
    print("sha256 %s" % hashlib.sha256(data.encode("ascii")).hexdigest())

    fl = float_euler(a.alpha0, a.frames)
    bad = 0
    print("frame  integer   float  analytic  int/float  float/analytic")
    for k in CHECK_FRAMES:
        if k > a.frames or k >= len(rows):
            continue
        iv = rows[k][1]
        e1 = iv / fl[k] - 1.0
        e2 = fl[k] / analytic(a.alpha0, k) - 1.0
        ok = abs(e1) <= TOL_INT_VS_FLOAT and abs(e2) <= TOL_FLOAT_VS_ANALYTIC
        bad += 0 if ok else 1
        print("%5d %8d %7.0f %9.0f %+9.2f%% %+13.2f%%  %s"
              % (k, iv, fl[k], analytic(a.alpha0, k), 100 * e1, 100 * e2,
                 "ok" if ok else "FAIL"))
    print("P-1 checks: %d of %d failed" % (bad, len([k for k in CHECK_FRAMES if k <= a.frames])))
    return 1 if (saturated is not None or bad) else 0


if __name__ == "__main__":
    sys.exit(main())