#!/usr/bin/env bash
# ===========================================================================
# FSAC - Flight Stability Augmentation Computer
# ===========================================================================
# File        : verification/run_sanitizers.sh
# Purpose     : Runs the three C test programs under AddressSanitizer and
#               UndefinedBehaviorSanitizer, compares each result with its
#               expected value, and prints a record (V-21 .. V-23)
# Language    : bash. Linux or WSL only (Git Bash has no sanitizer runtime)
# Usage       : bash verification/run_sanitizers.sh [repo root]
#               From Git Bash on Windows, see docs/07_cert_data/
#               verification_campaign.md, section 2, note on V-21 .. V-23
#
# WHAT IT SHOWS
#   Each test program, as written, runs to its usual result with no
#   out-of-bounds access, no use after free, no leak, and no undefined
#   behaviour that the sanitizers detect. -fno-sanitize-recover=all makes the
#   first finding stop the program with a non-zero exit.
#
# WHAT IT DOES NOT SHOW
#   Anything about inputs the tests do not use. It is a test result, not a
#   proof for every input. One compiler, one platform. No MISRA check.
#
# The tree state is not checked here: a Windows mount reports file modes
# unreliably in WSL. Run "git status --short" on the Windows side.
# ===========================================================================

set -u
if [ "$(uname -s)" != "Linux" ]; then
    echo "run_sanitizers.sh: Linux or WSL only"; exit 2
fi
ROOT="${1:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
cd "$ROOT/software/hal_c/tests" || exit 2
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

# ---- expected values (edit together with docs/07_cert_data/verification_campaign.md) ----
EXP_GW="4822/0"; EXP_BOOT="846/0"; EXP_SENSOR="154/0"

F="-std=c11 -g -O1 -Wall -Wextra -Wpedantic -Wconversion -Wshadow -fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer"
FAILS=0
TOTAL=0

one() {   # id, name, test source, unit source, expected counts
    local cc out rc counts finds got exp s
    cc=$(gcc $F -I../include -o "$T/$2" "$3" "$4" 2>&1 | wc -l)
    out=$("$T/$2" 2>&1); rc=$?
    counts=$(printf '%s\n' "$out" | awk '
        /^passed/ { for (i = 2; i <= NF; i++) { v = $i; gsub(/[^0-9]/, "", v); if (v != "") { p = v; break } } }
        /^failed|, failed/ { n = split($0, a, "failed"); v = a[n]; gsub(/[^0-9]/, "", v); if (v != "") f = v }
        END { if (p == "") p = "?"; if (f == "") f = "?"; print p "/" f }')
    finds=$(printf '%s\n' "$out" | grep -c -E 'runtime error|Sanitizer')
    got="$counts exit $rc findings $finds compiler-lines $cc"
    exp="$5 exit 0 findings 0 compiler-lines 0"
    TOTAL=$((TOTAL + 1))
    if [ "$got" = "$exp" ]; then s="PASS"; else s="FAIL"; FAILS=$((FAILS + 1)); fi
    printf '%-5s %-4s %-18s expected: %-48s got: %s\n' "$1" "$s" "$2" "$exp" "$got"
}

echo "FSAC sanitizer runs (AddressSanitizer + UndefinedBehaviorSanitizer)"
echo
one V-21 gateway test_gw_1553.c     ../src/mission_gateway/fsac_gw_1553.c         "$EXP_GW"
one V-22 secure_boot test_secure_boot.c   ../src/secure_boot_loader/fsac_secure_boot.c "$EXP_BOOT"
one V-23 sensor_driver test_sensor_ingest.c ../src/sensor_ingest/fsac_sensor_ingest.c   "$EXP_SENSOR"

echo
echo "=== RECORD ==="
echo "date    : $(date -u +%Y-%m-%dT%H:%MZ)"
echo "commit  : $(git -c safe.directory='*' -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)"
echo "kernel  : $(uname -sr)"
echo "os      : $(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-unknown}")"
echo "gcc     : $(gcc --version | head -1)"
echo "flags   : $F"
echo "tree    : not checked here; run git status --short on the Windows side"
echo "RESULT  : $((TOTAL - FAILS)) of $TOTAL runs as expected"

[ "$FAILS" -eq 0 ]