#!/usr/bin/env bash
#
# End-to-end tests of every component of Carbure, together, as a pipeline: 1. build the
# development image of the server (carbure:dev) locally, 2. end-to-end tests of the portal
# on it, 3. end-to-end tests of the apps against it; then the other components. A step
# that fails stops the steps that need it (reported "not run"). See README.md.
#
#   ./run.sh                          every suite, on the checkouts next to Carbure-release
#   ./run.sh --only portal,android    some suites, always in the pipeline order
#                                     (image portal android ios scamprint push docs)
#   ./run.sh --ref Carbure=v1.14.0    a branch or tag of a repository (repeatable)
#   ./run.sh --clone                  clone every repository (default refs of repos.conf)
#                                     instead of the local checkouts
#   ./run.sh --keep-going             test the apps even when the portal tests fail
#   ./run.sh --build                  also rebuild the image of the relay (the image of the
#                                     server is always rebuilt by the image suite)
#   ./run.sh --keep                   leave the stacks and clones after the tests
#   ./run.sh --clean                  remove everything a run leaves: stacks, clones,
#                                     reports, image of the relay (carbure:dev is kept)
#   ./run.sh --list                   list the suites
#
# After a run: the stacks and their volumes are removed, so are the clones (.work/); the
# last REPORTS_KEPT (10) reports stay in reports/.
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

# The pipeline, in order: the image, the portal, the apps, then the other components
ALL_SUITES=(image portal android ios scamprint push docs)
# Bash 3.2 of macOS: no associative arrays
description() {
    case "$1" in
        image) echo "1. Carbure server: local build of the development image carbure:dev" ;;
        portal) echo "2. Portal: end-to-end tests (Playwright) on that image" ;;
        android) echo "3. Android app: debug build, server compatibility tests" ;;
        ios) echo "3. iOS app (macOS only): server compatibility tests in the simulator" ;;
        scamprint) echo "ScamPrint referential: readable by the Carbure server" ;;
        push) echo "Carbure Push relay: Docker image, starts with MariaDB and Redis" ;;
        docs) echo "Documentation: strict build of carbure.org" ;;
    esac
}

# Steps a suite needs, when they are part of the run: it is not run if one of them failed
# or was not run. --keep-going: the apps run even when the portal tests fail.
needs() {
    case "$1" in
        portal|scamprint) echo image ;;
        android|ios) if [[ "$KEEP_GOING" -eq 1 ]]; then echo image; else echo "image portal"; fi ;;
    esac
}

usage() {
    sed -n '3,27p' "$0" | sed 's/^# \{0,1\}//'
    exit "${1:-0}"
}

SUITES=("${ALL_SUITES[@]}")
REFS=""
export BUILD=0 KEEP=0 CLONE=0 KEEP_GOING=0
CLEAN=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --only) IFS=, read -r -a SUITES <<< "$2"; shift 2 ;;
        --ref) [[ "$2" == *=* ]] || fail "--ref expects <repository>=<ref>"; REFS+="$2"$'\n'; shift 2 ;;
        --clone) CLONE=1; shift ;;
        --build) BUILD=1; shift ;;
        --keep) KEEP=1; shift ;;
        --keep-going) KEEP_GOING=1; shift ;;
        --clean) CLEAN=1; shift ;;
        --list) for s in "${ALL_SUITES[@]}"; do printf '%-10s %s\n' "$s" "$(description "$s")"; done; exit 0 ;;
        -h|--help) usage ;;
        *) warn "Unknown option: $1"; usage 1 ;;
    esac
done
export REFS

# --clean: what the runs left on this machine (carbure:dev is the image of the development
# stack of the server and of the e2e of the apps: kept)
if [[ "$CLEAN" -eq 1 ]]; then
    require_docker
    for file in "$ROOT"/stack/*.yml; do
        CARBURE_SERVER_DIR=. PLAYWRIGHT_VERSION=0 REPORT=. PUSH_DATA=. \
            docker compose -f "$file" down --volumes --remove-orphans >/dev/null 2>&1 || true
    done
    docker image rm carbure-push:dev >/dev/null 2>&1 || true
    rm -rf "$WORK" "$ROOT/reports"
    log "Removed: stacks and their volumes, .work/, reports/, image carbure-push:dev"
    exit 0
fi

for suite in "${SUITES[@]}"; do
    [[ -n "$(description "$suite")" ]] || fail "Unknown suite $suite (--list)"
done
# Pipeline order, whatever the order of --only
ASKED=" ${SUITES[*]} "
SUITES=()
for suite in "${ALL_SUITES[@]}"; do
    [[ "$ASKED" == *" $suite "* ]] && SUITES+=("$suite")
done
require_docker

# One report folder per run; the clones of the previous run are refreshed
REPORT="$ROOT/reports/$(date +%Y%m%d-%H%M%S)"
export REPORT
mkdir -p "$REPORT"
rm -rf "$WORK/repos"
ln -sfn "$REPORT" "$ROOT/reports/latest"

# Result of a suite already run in this run, empty otherwise
status_of() {
    local j
    for j in "${!SUITES[@]}"; do
        [[ "${SUITES[$j]}" == "$1" ]] && { printf '%s\n' "${STATUS[$j]:-}"; return; }
    done
}

STATUS=() DURATION=()
for i in "${!SUITES[@]}"; do
    suite=${SUITES[$i]}
    blocker=""
    for need in $(needs "$suite"); do
        case "$(status_of "$need")" in
            failed|"not run"*) blocker=$need; break ;;
        esac
    done
    if [[ -n "$blocker" ]]; then
        STATUS[i]="not run ($blocker failed)"
        DURATION[i]=0
        warn "Suite $suite: not run, $blocker failed"
        continue
    fi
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
        log_link="[$suite.log]($suite.log)"
        [[ "${STATUS[$i]}" == "not run"* ]] && log_link="—"
        echo "| $suite | ${STATUS[$i]} | ${DURATION[$i]} s | $log_link |"
        [[ "${STATUS[$i]}" == failed || "${STATUS[$i]}" == "not run"* ]] && FAILED=1
    done
    [[ -n "$REFS" ]] && { echo; echo "Refs: $(printf '%s' "$REFS" | tr '\n' ' ')"; }
} > "$REPORT/summary.md"
echo
cat "$REPORT/summary.md"
echo
echo "Report: $REPORT"

# Clean up: the clones (the stacks are removed by their suites), and the reports beyond
# the last REPORTS_KEPT
if [[ "$KEEP" -eq 0 ]]; then
    rm -rf "$WORK"
fi
# shellcheck disable=SC2012 # names are dates, without spaces
ls -1d "$ROOT"/reports/2* 2>/dev/null | sort -r | tail -n +"$((${REPORTS_KEPT:-10} + 1))" | while read -r old; do
    rm -rf "$old"
done
exit $FAILED
