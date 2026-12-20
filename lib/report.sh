# shellcheck shell=bash
# The release report of a run (sourced by run.sh): write_report prints it in Markdown, in
# English, from SUITES, STATUS, DURATION, the logs in $REPORT/logs and $REPORT/components.tsv, and
# sets VERDICT: READY, READY WITH GAPS (a suite skipped or not asked), or NOT READY (a
# suite failed or was not run).
# shellcheck disable=SC2153 # STATUS, DURATION, SUITES: arrays of run.sh

# A log without colors nor carriage returns
clean_log() {
    sed -e $'s/\x1b\\[[0-9;?]*[A-Za-z]//g' -e $'s/\r$//' -e 's/^[a-z0-9-]*-1  *| //' "$1" 2>/dev/null
}

# What a suite verified, in a few words, read from its log
suite_detail() {
    local suite=$1 log="$REPORT/logs/$1.log" line
    [[ -f "$log" ]] || return 0
    case "$suite" in
        image)
            clean_log "$log" | grep -m1 -Eo 'Image sha256:[0-9a-f]{12}' | sed 's/Image /image /' ;;
        portal)
            # The summary of Playwright: "320 passed (14.2m)", "1 failed", "2 flaky"…
            line=$(clean_log "$log" | grep -E '^ *[0-9]+ (passed|failed|flaky|skipped|did not run|interrupted)' \
                | sed -E 's/^ *//; s/ \(.*\)$//' | paste -sd ',' - | sed 's/,/, /g')
            echo "${line:+Playwright: $line}" ;;
        android|android-release)
            line=$(clean_log "$log" | grep -c '^APK built: ' || true)
            [[ "$line" -gt 0 ]] && printf '%s APK built; ' "$line"
            clean_log "$log" | grep -m1 -E '^Server compatibility tests: ' | sed 's/^Server compatibility tests: /compatibility tests: /' ;;
        ios)
            # xcodebuild -quiet prints no total: one line per test, "Test case 'Suite/test()' passed on '…'"
            clean_log "$log" | awk '
                /^Test case .* (passed|failed) on / { tests++; if ($0 ~ / failed on /) failures++ }
                END { if (tests) printf "compatibility tests: %d run, %d failed\n", tests, failures }' ;;
        scamprint)
            clean_log "$log" | grep -m1 -Eo '[0-9]+ entries read by the server' ;;
        push)
            clean_log "$log" | grep -m1 -Eo 'Health: .*' | cut -c1-80 ;;
        docs)
            clean_log "$log" | grep -m1 -Eo '[0-9]+ pages built' ;;
    esac
}

# Names of the portal tests of a kind (failed, flaky) in the summary of Playwright: the
# lines "  [chromium] › specs/…" under "  N failed" / "  N flaky"
portal_tests() {
    clean_log "$REPORT/logs/portal.log" | awk -v kind="$1" '
        /^ *[0-9]+ (passed|failed|flaky|skipped|did not run|interrupted)/ { on = ($2 == kind); next }
        on && /^ *\[/ { sub(/^ */, ""); sub(/ [─ ]*$/, ""); print; next }
        on && !/^ *$/ { on = 0 }'
}

# Whether the tests of a suite ran (false when none did: an empty Playwright run, no
# compatibility test found…); always true for the suites without a count of tests
tests_ran() {
    local detail
    detail=$(suite_detail "$1" 2>/dev/null || true)
    case "$1" in
        portal) [[ "$detail" =~ [1-9][0-9]*\ passed ]] ;;
        android|android-release|ios) [[ "$detail" =~ compatibility\ tests:\ [1-9][0-9]*\ run ]] ;;
        *) return 0 ;;
    esac
}

# Markdown table cell: no pipe, no newline
cell() { tr '\n|' ' /' <<< "$1" | sed 's/ *$//'; }

write_report() {
    local i suite status detail failed=0 gaps=0 icon asked missing=""
    for i in "${!SUITES[@]}"; do
        case "${STATUS[$i]}" in
            passed) ;;
            skipped) gaps=1 ;;
            *) failed=1 ;;
        esac
    done
    asked=" ${SUITES[*]} "
    for suite in "${ALL_SUITES[@]}"; do
        [[ "$asked" == *" $suite "* ]] || missing+="$suite "
    done
    [[ -n "$missing" || -n "${PORTAL_ARGS:-}" || -n "${CARBURE_IMAGE:-}" || "$LOCAL" -eq 1 ]] && gaps=1
    if [[ $failed -eq 1 ]]; then
        VERDICT="NOT READY"
    elif [[ $gaps -eq 1 ]]; then
        VERDICT="READY WITH GAPS"
    else
        VERDICT="READY"
    fi

    echo "# Carbure release report"
    echo
    case "$VERDICT" in
        READY) echo "**Verdict: ✅ READY for release.** Every suite passed on the commits below." ;;
        "READY WITH GAPS") echo "**Verdict: ⚠️ READY WITH GAPS.** No suite failed, but this run did not verify everything (see Gaps): release only if those gaps are covered elsewhere." ;;
        *) echo "**Verdict: ❌ NOT READY for release.** At least one suite failed or could not run (see Failures)." ;;
    esac
    echo
    echo "| Suite | What it verifies | Result | Details | Duration |"
    echo "|---|---|---|---|---|"
    for i in "${!SUITES[@]}"; do
        suite=${SUITES[$i]}
        status=${STATUS[$i]}
        case "$status" in
            passed) icon="✅ passed" ;;
            skipped) icon="⏭️ skipped" ;;
            failed) icon="❌ failed" ;;
            *) icon="⛔ $status" ;;
        esac
        detail=$(suite_detail "$suite" 2>/dev/null || true)
        echo "| \`$suite\` | $(description "$suite") | $icon | $(cell "${detail:-—}") | ${DURATION[$i]} s |"
    done
    local kind names
    for kind in failed flaky; do
        names=$(portal_tests "$kind" 2>/dev/null || true)
        [[ -n "$names" ]] || continue
        echo
        if [[ $kind == flaky ]]; then
            echo "**Flaky portal tests** (failed, then passed on retry: to fix, not a blocker):"
        else
            echo "**Failed portal tests:**"
        fi
        echo
        # shellcheck disable=SC2016 # backquotes of Markdown
        printf '%s\n' "$names" | sed 's/^/- `/; s/$/`/'
    done
    echo
    echo "## Evidence"
    echo
    echo "In this folder, to understand what happened:"
    echo
    local path label
    while IFS='|' read -r path label; do
        [[ -e "$REPORT/$path" ]] && echo "- [\`$path\`]($path): $label"
    done <<'EVIDENCE'
logs/|full log of each suite
portal/html/index.html|Playwright report: every test, screenshots and traces of the failed and flaky ones (npx playwright show-report portal/html)
portal/results/|screenshots, traces (npx playwright show-trace <trace.zip>) and error context of the failed and flaky tests
portal/api.log|log of the server during the portal tests
portal/db.log|log of the database during the portal tests
android/tests-html/index.html|Gradle report of the server compatibility tests of the Android app
android/tests-junit/|JUnit results of the Android app
android-release/tests-html/index.html|Gradle report of the tests of the Android app against the latest release of the server
android-release/tests-junit/|JUnit results of the Android app against the latest release of the server
ios/ServerCompatibility.xcresult|result bundle of the iOS app (open in Xcode)
push/stack.log|logs of the relay, its database and Redis
components.tsv|repositories and commits tested
EVIDENCE
    echo
    echo "## Components"
    echo
    echo "| Repository | Source | Commit | Version |"
    echo "|---|---|---|---|"
    if [[ -s "$REPORT/components.tsv" ]]; then
        while IFS=$'\t' read -r name source sha version; do
            echo "| $name | $source | \`$sha\` | $version |"
        done < "$REPORT/components.tsv"
    fi
    echo
    echo "## Run"
    echo
    echo "- Started: $STARTED, finished: $(date '+%Y-%m-%d %H:%M:%S %Z')"
    echo "- Machine: $(uname -s) $(uname -m), Docker $(docker version --format '{{.Server.Version}}' 2>/dev/null || echo unknown)"
    echo "- Carbure-release: $(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)$(git -C "$ROOT" diff --quiet 2>/dev/null || echo ' (with local changes)')"
    echo "- Image of the server: ${CARBURE_IMAGE:-$SERVER_TEST_IMAGE (built from the commit above)}"
    [[ -n "$REFS" ]] && echo "- Refs asked: $(printf '%s' "$REFS" | tr '\n' ' ')"
    [[ "$LOCAL" -eq 1 ]] && echo "- Local checkouts (--local): uncommitted changes may have been tested"

    if [[ $gaps -eq 1 ]]; then
        echo
        echo "## Gaps"
        echo
        for i in "${!SUITES[@]}"; do
            [[ "${STATUS[$i]}" == skipped ]] && echo "- \`${SUITES[$i]}\` skipped (it cannot run on this machine, or CARBURE_IMAGE replaces it)"
        done
        [[ -n "$missing" ]] && echo "- Not part of this run (--only): ${missing% }"
        [[ -n "${PORTAL_ARGS:-}" ]] && echo "- Portal tests limited to: $PORTAL_ARGS"
        [[ -n "${CARBURE_IMAGE:-}" ]] && echo "- Another image of the server than the one built from the commit: $CARBURE_IMAGE"
        [[ "$LOCAL" -eq 1 ]] && echo "- Local checkouts, not the commits of GitHub"
    fi

    if [[ $failed -eq 1 ]]; then
        echo
        echo "## Failures"
        for i in "${!SUITES[@]}"; do
            [[ "${STATUS[$i]}" == failed ]] || continue
            echo
            echo "### \`${SUITES[$i]}\`"
            echo
            echo "Last lines of its log:"
            echo
            echo '```text'
            clean_log "$REPORT/logs/${SUITES[$i]}.log" | tail -n 40
            echo '```'
        done
    fi
}
