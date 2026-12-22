#!/usr/bin/env bash
# ===========================================================================
# FSAC - Flight Stability Augmentation Computer
# ===========================================================================
# File        : verification/run_campaign.sh
# Purpose     : Runs the verification campaign (V-01 .. V-20, V-24 .. V-30; V-21 .. V-23
#               are in run_sanitizers.sh) in one go,
#               compares each result with its expected value, and prints the
#               record: commit, tree state, tool versions, one line per run
# Language    : bash (Git Bash on Windows, or Linux)
# Usage       : bash verification/run_campaign.sh        (from anywhere)
#
# WHAT IT DOES NOT DO
#   It does not edit anything. It writes only under build/campaign (ignored by
#   git). It does not decide whether a difference is a defect: the expected
#   values below are the numbers of the last good run, and a difference is a
#   finding to read. When a unit, a test or a requirement is added, change the
#   expected values here in the same commit as docs/07_cert_data/
#   verification_campaign.md.
# ===========================================================================

set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 2
B="$ROOT/build/campaign"
mkdir -p "$B"

# ---- expected values (edit with the campaign document) ----
EXP_PROOF="265"
EXP_BRIDGE="39/0";   EXP_SENSOR="154/0";  EXP_BOOT="846/0";   EXP_GW="4822/0"
EXP_GW_COV="lines 100.00% of 141, branches 100.00% of 112, calls 100.00% of 19"
EXP_BOOT_COV="lines 100.00% of 121, branches 100.00% of 122, calls 100.00% of 38"
EXP_CORE="127/0";    EXP_SIG="206/0";     EXP_CONS="46/0";    EXP_ACT="59/0"
EXP_CHAIN="28/0";    EXP_ISO="33/0";      EXP_CM="33/0";      EXP_LOOP="59/0"
EXP_TRACE="errors 0; 198 seen, 195 defined, 3 undefined"
EXP_VEC_SHA="3cf3978ca45358ec3f1ad14784fbc2588cffe133461cdc63957a9f3791ee09d8"
EXP_VEC_CMP="agrees with reading B; 3/0"
EXP_EDGE_SHA="02e1795a8964844c4d08b254c70e8b1a6b9a1a75151712570ccfd304c5d94337"
EXP_PLANT_SHA="ce4df66a5e112e284a18f0f27d2d8579e16e7bd44b45d917a1c265fd46003615"
EXP_PLANT_LOOP="6/0";  EXP_PLANT_MODES="4/0"
EXP_PLANT_ACT="2/0"

FAILS=0
TOTAL=0
CFLAGS="-std=c11 -Wall -Wextra -Wpedantic -Wconversion -Wshadow"
CORE_I="-I../src -I../src/types -I../src/math -I../src/params -I../src/control -I../src/signal_mgmt -I../src/modes"

report() {   # id, what, expected, got
    TOTAL=$((TOTAL + 1))
    if [ "$4" = "$3" ]; then s="PASS"; else s="FAIL"; FAILS=$((FAILS + 1)); fi
    printf '%-5s %-4s %-26s expected: %-34s got: %s\n' "$1" "$s" "$2" "$3" "$4"
}

# reads a test program's output and prints "passed/failed"
counts() {
    awk '/^passed/ { for (i = 2; i <= NF; i++) { v = $i; gsub(/[^0-9]/, "", v); if (v != "") { p = v; break } } }
         /^failed|, failed/ { n = split($0, a, "failed"); v = a[n]; gsub(/[^0-9]/, "", v); if (v != "") f = v }
         END { if (p == "") p = "?"; if (f == "") f = "?"; print p "/" f }'
}

core_build() {   # profile
    local out rc
    out=$(gprbuild -P software/core_spark/fsac_core.gpr -XFSAC_PROFILE="$1" -f 2>&1); rc=$?
    if [ $rc -eq 0 ] && ! printf '%s' "$out" | grep -qiE 'warning|error'; then
        echo "clean"
    else
        echo "not clean (exit $rc)"
    fi
}

ada_test() {   # directory, main, extra include flags
    mkdir -p "$B/obj_$2"
    ( cd "$1" && gnatmake -f -gnat2012 -gnata -gnato -D "$B/obj_$2" -o "$B/$2" "$2.adb" $3 >/dev/null 2>&1 \
      && "$B/$2" ) 2>&1 | counts
}

c_test() {   # test source, unit source, name
    ( cd software/hal_c/tests && gcc $CFLAGS -I../include -o "$B/$3" "$1" "$2" >/dev/null 2>&1 \
      && "$B/$3" ) 2>&1 | counts
}

coverage() {   # test source, unit source, name, file label
    mkdir -p "$B/cov_$3"
    ( cd "$B/cov_$3" && rm -f ./*.gc* \
      && gcc -std=c11 -O0 --coverage -I"$ROOT/software/hal_c/include" -o "$3" "$ROOT/software/hal_c/tests/$1" "$ROOT/software/hal_c/src/$2" \
      && "./$3" >/dev/null 2>&1; gcov -b -c "$3-$4" 2>&1 | grep -A4 "$4.c'" \
      | awk '/Lines executed/ { l = $2 " " $3 " " $4 }
             /Branches executed/ { b = $2 " " $3 " " $4 }
             /Calls executed/ { c = $2 " " $3 " " $4 }
             END { print "lines " l ", branches " b ", calls " c }' | sed 's/executed://g' )
}

echo "FSAC verification campaign"
echo

report V-01 "core build, debug"   "clean" "$(core_build debug)"
report V-02 "core build, release" "clean" "$(core_build release)"

out=$(gnatprove -P software/core_spark/fsac_core.gpr 2>&1)
got=$(printf '%s' "$out" | grep -oE 'all checks proved \([0-9]+ checks\)' | grep -oE '[0-9]+' | head -1)
[ -z "$got" ] && got="not all proved"
report V-03 "proof" "$EXP_PROOF" "$got"

got=$( ( cd software/platform_bridge/tests && rm -f ./test_bridge.exe \
        && gprbuild -P fsac_bridge_tests.gpr >/dev/null 2>&1 && ./test_bridge ) 2>&1 | counts )
report V-04 "test_bridge" "$EXP_BRIDGE" "$got"

report V-05 "test_sensor_ingest" "$EXP_SENSOR" "$(c_test test_sensor_ingest.c ../src/sensor_ingest/fsac_sensor_ingest.c test_sensor_ingest)"
report V-06 "test_secure_boot"   "$EXP_BOOT"   "$(c_test test_secure_boot.c ../src/secure_boot_loader/fsac_secure_boot.c test_secure_boot)"
report V-07 "test_gw_1553"       "$EXP_GW"     "$(c_test test_gw_1553.c ../src/mission_gateway/fsac_gw_1553.c test_gw_1553)"

report V-08 "gateway coverage" "$EXP_GW_COV"   "$(coverage test_gw_1553.c mission_gateway/fsac_gw_1553.c test_gw_cov fsac_gw_1553)"
report V-09 "boot coverage"    "$EXP_BOOT_COV" "$(coverage test_secure_boot.c secure_boot_loader/fsac_secure_boot.c test_boot_cov fsac_secure_boot)"

report V-10 "test_core"         "$EXP_CORE" "$(ada_test software/core_spark/tests test_core "$CORE_I")"
report V-11 "test_signal_mgmt"  "$EXP_SIG"  "$(ada_test software/core_spark/tests test_signal_mgmt "$CORE_I")"
report V-12 "test_consensus"    "$EXP_CONS" "$(ada_test software/core_spark/tests test_consensus "$CORE_I -I../src/consensus")"
report V-13 "test_actuator"     "$EXP_ACT"  "$(ada_test software/core_spark/tests test_actuator "$CORE_I -I../src/consensus -I../src/actuator")"

( cd software/integration/tests && rm -f ./test_chain.exe ./test_gateway_isolation.exe ./test_consensus_modes.exe ./test_full_loop.exe ./test_plant_loop.exe ./test_plant_modes.exe ./test_plant_actuator.exe \
  && gprbuild -P fsac_integration_tests.gpr -f >/dev/null 2>&1 )
run_int() { ( cd software/integration/tests && "./$1" ) 2>&1 | counts; }
report V-14 "test_chain"             "$EXP_CHAIN" "$(run_int test_chain)"
report V-15 "test_gateway_isolation" "$EXP_ISO"   "$(run_int test_gateway_isolation)"
report V-16 "test_consensus_modes"   "$EXP_CM"    "$(run_int test_consensus_modes)"
report V-17 "test_full_loop"         "$EXP_LOOP"  "$(run_int test_full_loop)"
report V-28 "test_plant_loop"        "$EXP_PLANT_LOOP"  "$(run_int test_plant_loop)"
report V-29 "test_plant_modes"       "$EXP_PLANT_MODES" "$(run_int test_plant_modes)"
report V-30 "test_plant_actuator"    "$EXP_PLANT_ACT"   "$(run_int test_plant_actuator)"

out=$(python traceability/trace_check.py 2>&1)
errs=$(printf '%s\n' "$out" | awk '/^Errors:/ { print $2 }')
tot=$(printf '%s\n' "$out" | awk '/^TOTAL/ { print $2 " seen, " $3 " defined, " $NF " undefined" }')
report V-18 "trace check" "$EXP_TRACE" "errors $errs; $tot"

# the key header pattern is built from two pieces so this file does not match itself
PAT="BEGIN .*PRIVATE"" KEY"
hit=$(grep -rIl -e "$PAT" . --exclude-dir=.git --exclude-dir=build --exclude=run_campaign.sh --exclude=verification_campaign.md 2>/dev/null | head -1)
report V-19 "key scan, tree" "no match" "${hit:-no match}"
hist=$(git log --all -G"$PAT" --oneline -- . ':(exclude)verification/run_campaign.sh' ':(exclude)docs/07_cert_data/verification_campaign.md' 2>/dev/null | head -1)
report V-20 "key scan, history" "no match" "${hist:-no match}"

# V-24 / V-25: damper reference model (seed 1, 300 sequences, 60 frames) against the Ada damper
VEC="$B/damper_vectors.csv"
rm -f "$VEC"
python verification/requirements_tests/reference_model.py --vectors "$VEC" --seed 1 --sequences 300 --frames 60 >/dev/null 2>&1
got=$(sha256sum "$VEC" 2>/dev/null | awk '{print $1}')
report V-24 "damper vectors, sha256" "$EXP_VEC_SHA" "${got:-no file}"

cmp_vectors() {
    mkdir -p "$B/obj_test_damper_vectors"
    local out
    out=$( ( cd software/core_spark/tests && gnatmake -f -gnat2012 -gnata -gnato -D "$B/obj_test_damper_vectors" \
             -o "$B/test_damper_vectors" test_damper_vectors.adb $CORE_I >/dev/null 2>&1 \
             && "$B/test_damper_vectors" "$VEC" ) 2>&1 )
    local rd cn
    rd=$(printf '%s\n' "$out" | sed -n 's/^agrees with reading: *//p' | head -1)
    cn=$(printf '%s\n' "$out" | counts)
    echo "agrees with reading ${rd:-?}; $cn"
}
report V-25 "damper vs model" "$EXP_VEC_CMP" "$(cmp_vectors)"

# V-26: exact-limit vectors (demand P + I' equal to Out_Limit on the first frame of each sequence)
EDGE="$B/damper_edge_vectors.csv"
rm -f "$EDGE"
python verification/requirements_tests/reference_model.py --edge-vectors "$EDGE" --seed 1 --sequences 200 --frames 30 >/dev/null 2>&1
got=$(sha256sum "$EDGE" 2>/dev/null | awk '{print $1}')
report V-26 "damper edge vectors, sha256" "$EXP_EDGE_SHA" "${got:-no file}"
VEC="$EDGE"
report V-26b "damper vs model, edge" "$EXP_VEC_CMP" "$(cmp_vectors)"

# V-27: plant model P-1 open-loop trace (alpha0 6554, 400 frames, defaults)
PTRACE="$B/plant_p1_trace.csv"
rm -f "$PTRACE"
python verification/mil/plant_model.py --out "$PTRACE" >/dev/null 2>&1
got=$(sha256sum "$PTRACE" 2>/dev/null | awk '{print $1}')
report V-27 "plant P-1 trace, sha256" "$EXP_PLANT_SHA" "${got:-no file}"

echo
echo "=== RECORD ==="
echo "date    : $(date -u +%Y-%m-%dT%H:%MZ)"
echo "commit  : $(git rev-parse --short HEAD)   changed paths in the tree: $(git status --short | wc -l)"
echo "gcc     : $(gcc --version | head -1)"
echo "gnatmake: $(gnatmake --version | head -1)"
echo "gnatprove: $(gnatprove --version 2>&1 | head -1)"
echo "gprbuild: $(gprbuild --version 2>&1 | head -1)"
echo "python  : $(python --version 2>&1)"
echo "git     : $(git --version)"
echo "RESULT  : $((TOTAL - FAILS)) of $TOTAL runs as expected"

[ "$FAILS" -eq 0 ]