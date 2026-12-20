#!/usr/bin/env bash
#
# End-to-end tests of every component of Carbure, together, as a pipeline: 1. build the
# image of the server, 2. end-to-end tests of the portal on it, 3. end-to-end tests of the
# apps against it; then the other components. A step that fails stops the steps that need
# it (reported "not run"). The run ends with a release report and leaves nothing else
# behind. See README.md.
#
#   ./run.sh                          every suite, on the main branch of every repository
#   ./run.sh --only portal,android    some suites, always in the pipeline order
#                                     (image portal android android-release ios scamprint push docs)
#   ./run.sh --server v1.14.0         the version of a component to test: a tag, a branch,
#            --android latest         a commit, or latest (its highest tag vX.Y.Z); options
#            --ios my-branch          --server --push --android --ios --docs --scamprint
#                                     (default: main)
#   ./run.sh --ref Carbure=v1.14.0    the same, by repository name (repos.conf, repeatable)
#   ./run.sh --server-release v1.13.0 the server of android-release (default: latest)
#   ./run.sh --local                  the local checkouts next to Carbure-release, as they
#                                     are (current branch, uncommitted changes)
#   ./run.sh --keep-going             test the apps even when the portal tests fail
#   ./run.sh --keep                   keep the stacks, the images and .work/ (debugging)
#   ./run.sh --clean                  remove what an interrupted or --keep run left
#   ./run.sh --list                   list the suites
#
# Result: reports/<date>_<time>/ (reports/latest/): release-report.md (English: the commits
# tested, each suite with what it verified, the verdict: ready for release or not), the
# logs of the suites (logs/) and their evidence: Playwright report with the screenshots
# and traces of the failed tests, server logs, test reports of the apps, xcresult of iOS.
# Exit code 0 when ready (or ready with gaps).
# Cleanup at the end (also after Ctrl+C), unless --keep: the containers and volumes of
# the tests, the clones and logs (.work/), the images built by the run; the last
# REPORTS_KEPT (10) report folders are kept. Pulled images (MariaDB, Playwright…) stay as a cache.
#
# Environment: WORKSPACE (folder of the local checkouts, the parent of Carbure-release),
#              CARBURE_IMAGE (another image of the server, e.g. ltoinel/carbure:latest),
#              CARBURE_DB_IMAGE, CARBURE_TESTS_TOKEN (token for the private repositories),
#              SERVER_RELEASE (as --server-release).

set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
export ROOT
export WORKSPACE="${WORKSPACE:-$(dirname "$ROOT")}"
export WORK="$ROOT/.work"
# shellcheck source=lib/common.sh
source "$ROOT/lib/common.sh"
# shellcheck source=lib/report.sh
source "$ROOT/lib/report.sh"

# The pipeline, in order: the image, the portal, the apps, then the other components
ALL_SUITES=(image portal android android-release ios scamprint push docs)
# Bash 3.2 of macOS: no associative arrays
description() {
    case "$1" in
        image) echo "Carbure server: build of the Docker image (docker/Dockerfile)" ;;
        portal) echo "Portal: end-to-end tests (Playwright) on that image" ;;
        android) echo "Android app: debug build, server compatibility tests" ;;
        android-release) echo "Android app: server compatibility tests against the latest release of the server" ;;
        ios) echo "iOS app (macOS only): build, server compatibility and UI tests in the simulator" ;;
        scamprint) echo "ScamPrint referential: read by the YAML reader of the server" ;;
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
    # The header comment of this script
    awk 'NR < 3 { next } /^#/ { sub(/^# ?/, ""); print; next } { exit }' "$0"
    exit "${1:-0}"
}

SUITES=("${ALL_SUITES[@]}")
REFS=""
export BUILD=0 KEEP=0 LOCAL=0 KEEP_GOING=0
CLEAN=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --only) IFS=, read -r -a SUITES <<< "$2"; shift 2 ;;
        --ref) [[ "$2" == *=* ]] || fail "--ref expects <repository>=<ref>"; REFS+="$2"$'\n'; shift 2 ;;
        --server|--push|--android|--ios|--docs|--scamprint)
            [[ -n "${2:-}" && "$2" != -* ]] || fail "$1 expects a tag, a branch, a commit or latest"
            REFS+="$(component_repo "${1#--}")=$2"$'\n'; shift 2 ;;
        --server-release)
            [[ -n "${2:-}" && "$2" != -* ]] || fail "$1 expects a tag or latest"
            export SERVER_RELEASE=$2; shift 2 ;;
        --local) LOCAL=1; shift ;;
        --keep) KEEP=1; shift ;;
        --keep-going) KEEP_GOING=1; shift ;;
        --clean) CLEAN=1; shift ;;
        --list) for s in "${ALL_SUITES[@]}"; do printf '%-16s %s\n' "$s" "$(description "$s")"; done; exit 0 ;;
        -h|--help) usage ;;
        *) warn "Unknown option: $1"; usage 1 ;;
    esac
done
export REFS

# What a run creates on this machine, besides its report: the stacks and their volumes,
# .work/ (clones, logs) and the images it built. The pulled images stay (a cache).
cleanup() {
    local file data project image
    for file in "$ROOT"/stack/*.yml; do
        CARBURE_SERVER_DIR=. PLAYWRIGHT_VERSION=0 REPORT=. PUSH_DATA=. \
            docker compose -f "$file" down --volumes --remove-orphans >/dev/null 2>&1 || true
    done
    # The containers write in .work/ as another user (the data of the relay, tests/e2e/.data
    # of the clones of the server): on Linux the user of the run cannot remove those files.
    # It gets them back through one of the images of the run (chown as root), before they
    # are removed; Docker Desktop on macOS hides this.
    if [[ -d "$WORK" ]] && [[ -n "$(find "$WORK" ! -user "$(id -u)" -print -quit 2>/dev/null)" ]]; then
        for image in "$SERVER_TEST_IMAGE" "$RELEASE_TEST_IMAGE" "$PUSH_TEST_IMAGE"; do
            docker image inspect "$image" >/dev/null 2>&1 || continue
            docker run --rm --user 0 --entrypoint chown -v "$WORK:/work" "$image" \
                -R "$(id -u):$(id -g)" /work >/dev/null 2>&1 && break
        done
    fi
    docker image rm "$SERVER_TEST_IMAGE" "$RELEASE_TEST_IMAGE" "$PUSH_TEST_IMAGE" >/dev/null 2>&1 || true
    # Xcode builds the clone of the iOS app outside of it, in its DerivedData
    for data in "$HOME"/Library/Developer/Xcode/DerivedData/*/; do
        [[ -f "$data/info.plist" ]] || continue
        project=$(plutil -extract WorkspacePath raw "$data/info.plist" 2>/dev/null) || continue
        [[ "$project" != "$WORK"/* ]] || rm -rf "$data"
    done
    rm -rf "$WORK"
}

# One run at a time on this machine: the runs share the names of the images and of the
# stacks, and the ports (the first to end would remove what the other one uses). A lock
# left by a run that no longer exists is taken over.
LOCK="${TMPDIR:-/tmp}/carbure-release.lock"
if ! mkdir "$LOCK" 2>/dev/null; then
    other=$(cat "$LOCK/pid" 2>/dev/null || true)
    if [[ -n "$other" ]] && kill -0 "$other" 2>/dev/null; then
        fail "Another run is in progress (pid $other, $(cat "$LOCK/root" 2>/dev/null || echo unknown)): wait for its end"
    fi
    rm -rf "$LOCK"
    mkdir "$LOCK" || fail "Cannot create the lock $LOCK"
fi
echo $$ > "$LOCK/pid"
echo "$ROOT" > "$LOCK/root"
release_lock() { rm -rf "$LOCK"; }
trap release_lock EXIT

if [[ "$CLEAN" -eq 1 ]]; then
    require_docker
    cleanup
    log "Removed: the stacks and their volumes, .work/, the images $SERVER_TEST_IMAGE, $RELEASE_TEST_IMAGE and $PUSH_TEST_IMAGE"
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

# Report folder of the run, kept: reports/<date>_<time>/ (release-report.md, logs/ and the
# evidence of each suite). The clones and the other files of the run go in .work/, removed
STARTED=$(date '+%Y-%m-%d %H:%M:%S %Z')
REPORT="$ROOT/reports/$(date +%Y-%m-%d_%H-%M-%S)"
export REPORT
rm -rf "$WORK"
mkdir -p "$REPORT/logs" "$WORK"
ln -sfn "$(basename "$REPORT")" "$ROOT/reports/latest"
[[ "$KEEP" -eq 1 ]] || trap 'cleanup; release_lock' EXIT
# Ctrl+C: the suite running stops, the next ones are not run, the report is still written
INTERRUPTED=0
trap 'INTERRUPTED=1; warn "Interrupted: writing the report"' INT TERM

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
    if [[ $INTERRUPTED -eq 1 ]]; then
        STATUS[i]="not run (interrupted)"
        DURATION[i]=0
        continue
    fi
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
        2>&1 | tee "$REPORT/logs/$suite.log"
    code=${PIPESTATUS[0]}
    set -e
    DURATION[i]=$((SECONDS - start))
    # A test suite that ran no test did not verify anything
    if [[ $code -eq 0 ]] && ! tests_ran "$suite"; then
        warn "Suite $suite: no test ran"
        code=1
    fi
    [[ $INTERRUPTED -eq 1 ]] && code=130
    case $code in
        130) STATUS[i]="failed (interrupted)" ;;
        0) STATUS[i]=passed ;;
        2) STATUS[i]=skipped ;;
        *) STATUS[i]=failed ;;
    esac
    log "Suite $suite: ${STATUS[$i]} (${DURATION[$i]} s)"
done

# The release report, with the evidence of the suites in the same folder: the only thing a
# run leaves, with the previous REPORTS_KEPT (10) runs
FILE="$REPORT/release-report.md"
write_report > "$FILE"
# shellcheck disable=SC2012 # names are dates, without spaces
ls -1d "$ROOT"/reports/20*/ 2>/dev/null | sort -r | tail -n +"$((${REPORTS_KEPT:-10} + 1))" \
    | while read -r old; do rm -rf "$old"; done

echo
sed -n '1,/^## Components/p' "$FILE" | sed '$d'
echo "Report: $FILE (evidence of the suites in $REPORT/)"
[[ "$KEEP" -eq 1 ]] && echo "Kept (--keep): the stacks, the images and $WORK; ./run.sh --clean removes them"
[[ $INTERRUPTED -eq 0 ]] || exit 130
[[ "$VERDICT" != "NOT READY" ]]
