#!/usr/bin/env bash
#
# End-to-end tests of every component of Carbure, together: builds each component, runs
# its end-to-end tests against a real server in Docker, then prints a summary.
# See README.md.
#
#   ./run.sh                          every suite, on the checkouts next to Carbure-release
#   ./run.sh --only server,android    some suites (server push android ios docs scamprint)
#   ./run.sh --ref Carbure=v1.14.0    a branch or tag of a repository (repeatable)
#   ./run.sh --clone                  clone every repository (default refs of repos.conf)
#                                     instead of the local checkouts
#   ./run.sh --build                  rebuild the Docker images first
#   ./run.sh --keep                   leave the stacks running after the tests
#   ./run.sh --list                   list the suites
#
# Environment: WORKSPACE (folder of the checkouts, the parent of Carbure-release),
#              CARBURE_IMAGE (image of the server, carbure:dev), CARBURE_DB_IMAGE,
#              CARBURE_TESTS_TOKEN (token to clone the private repositories, CI).

set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
export ROOT
export WORKSPACE="${WORKSPACE:-$(dirname "$ROOT")}"
export WORK="$ROOT/.work"
# shellcheck source=lib/common.sh
source "$ROOT/lib/common.sh"

ALL_SUITES=(server push android ios docs scamprint)
# Bash 3.2 of macOS: no associative arrays
description() {
    case "$1" in
        server) echo "Carbure server: Docker image, portal end-to-end tests (Playwright)" ;;
        push) echo "Carbure Push relay: Docker image, starts with MariaDB and Redis" ;;
        android) echo "Android app: debug build, server compatibility tests" ;;
        ios) echo "iOS app (macOS only): server compatibility tests in the simulator" ;;
        docs) echo "Documentation: strict build of carbure.org" ;;
        scamprint) echo "ScamPrint referential: readable by the Carbure server" ;;
    esac
}

usage() {
    sed -n '3,20p' "$0" | sed 's/^# \{0,1\}//'
    exit "${1:-0}"
}

SUITES=("${ALL_SUITES[@]}")
REFS=""
export BUILD=0 KEEP=0 CLONE=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --only) IFS=, read -r -a SUITES <<< "$2"; shift 2 ;;
        --ref) [[ "$2" == *=* ]] || fail "--ref expects <repository>=<ref>"; REFS+="$2"$'\n'; shift 2 ;;
        --clone) CLONE=1; shift ;;
        --build) BUILD=1; shift ;;
        --keep) KEEP=1; shift ;;
        --list) for s in "${ALL_SUITES[@]}"; do printf '%-10s %s\n' "$s" "$(description "$s")"; done; exit 0 ;;
        -h|--help) usage ;;
        *) warn "Unknown option: $1"; usage 1 ;;
    esac
done
export REFS

for suite in "${SUITES[@]}"; do
    [[ -n "$(description "$suite")" ]] || fail "Unknown suite $suite (--list)"
done
require_docker

# One report folder per run; the clones of the previous run are refreshed
REPORT="$ROOT/reports/$(date +%Y%m%d-%H%M%S)"
export REPORT
mkdir -p "$REPORT"
rm -rf "$WORK/repos"
ln -sfn "$REPORT" "$ROOT/reports/latest"

STATUS=() DURATION=()
for i in "${!SUITES[@]}"; do
    suite=${SUITES[$i]}
    log "Suite $suite: $(description "$suite")"
    start=$SECONDS
    set +e
    # Each suite in its own shell: a failure (set -e) stops that suite only. Exit code 2:
    # skipped (the suite cannot run on this machine)
    bash -o pipefail -c 'source "$ROOT/lib/common.sh"; set -euo pipefail; source "$ROOT/suites/$1.sh"' _ "$suite" \
        2>&1 | tee "$REPORT/$suite.log"
    code=${PIPESTATUS[0]}
    set -e
    DURATION[i]=$((SECONDS - start))
    case $code in
        0) STATUS[i]=passed ;;
        2) STATUS[i]=skipped ;;
        *) STATUS[i]=failed ;;
    esac
    log "Suite $suite: ${STATUS[$i]} (${DURATION[$i]} s)"
done

# Summary: terminal and reports/<run>/summary.md
FAILED=0
{
    echo "# Carbure-release $(date '+%Y-%m-%d %H:%M')"
    echo
    echo "| Suite | Result | Duration | Log |"
    echo "|---|---|---|---|"
    for i in "${!SUITES[@]}"; do
        suite=${SUITES[$i]}
        echo "| $suite | ${STATUS[$i]} | ${DURATION[$i]} s | [$suite.log]($suite.log) |"
        [[ "${STATUS[$i]}" == failed ]] && FAILED=1
    done
    [[ -n "$REFS" ]] && { echo; echo "Refs: $(printf '%s' "$REFS" | tr '\n' ' ')"; }
} > "$REPORT/summary.md"
echo
cat "$REPORT/summary.md"
echo
echo "Report: $REPORT"
exit $FAILED
