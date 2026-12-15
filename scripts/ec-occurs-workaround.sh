#!/usr/bin/env bash
# usage: scripts/ec-occurs-workaround.sh TREE COBOL
# For exception-checked (-fcobol-exceptions=EC-ALL) builds made in a scratch
# copy TREE of the sources (tests/hardening/run.sh, fuzz/build.sh).
#
# Some gcobol 16 snapshots (seen with Ubuntu 26.04's 16-20260322) have an
# off-by-one EC-BOUND-SUBSCRIPT check: a subscript equal to the OCCURS maximum,
# i.e. the last and perfectly valid element, raises "Subscript out of bounds".
# With that compiler every relay start aborts in LOAD-CONF. This probes the
# compiler and, only if it has the bug, pads every fixed OCCURS table in
# TREE/src by one element. Under the buggy check that restores the exact
# bounds: 1..N pass, N+1 (the pad) and beyond still abort. The real sources
# and production builds are never touched, and a fixed compiler skips it.
set -eu
TREE="$1"
COBOL="$2"
P="$(mktemp -d)"
trap 'rm -rf "$P"' EXIT
cat >"$P/p.cbl" <<'EOF'
       IDENTIFICATION DIVISION.
       PROGRAM-ID. p.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       01 N PIC 9 VALUE 2.
       01 T.
          05 E PIC X OCCURS 2 TIMES.
       PROCEDURE DIVISION.
           MOVE "x" TO E(N)
           STOP RUN.
EOF
(cd "$P" && "$COBOL" -fcobol-exceptions=EC-ALL -o p p.cbl) >/dev/null 2>&1 || exit 0
# Run in a subshell with stderr discarded so bash's "Aborted" notice for
# the expected SIGABRT stays out of the build log.
if (
    "$P/p" >/dev/null 2>&1
    exit $?
) 2>/dev/null; then
    exit 0
fi
echo "ec-occurs-workaround: $COBOL rejects the last OCCURS element; padding tables in the scratch build by one" >&2
for f in "$TREE"/src/*.cbl; do
    perl -pi -e 's/\bOCCURS\s+(\d+)\s+TIMES\b/"OCCURS ".($1+1)." TIMES"/ge' "$f"
done
