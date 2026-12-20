# shellcheck shell=bash
# Shared by the suites android and android-release (sourced): the JDK and SDK of the Android
# app, and its server compatibility tests (e2e/run.sh of the app) against a server.

# Gradle needs a JDK to start: the one of Android Studio when none is installed (macOS has
# a /usr/bin/java stub that only asks to install one, so run it rather than look for it).
# The Android SDK: a fresh clone has no local.properties (sdk.dir of Android Studio).
android_env() {
    local app=$1 studio_jdk="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
    if [[ -z "${JAVA_HOME:-}" ]] && ! java -version >/dev/null 2>&1 && [[ -d "$studio_jdk" ]]; then
        export JAVA_HOME="$studio_jdk"
    fi
    if [[ -z "${ANDROID_HOME:-}" && ! -f "$app/local.properties" && -d "$HOME/Library/Android/sdk" ]]; then
        export ANDROID_HOME="$HOME/Library/Android/sdk"
    fi
}

# android_compat_tests <app> <server dir> <compose project> <port> <evidence folder>: the
# server compatibility tests of the app against the image CARBURE_IMAGE, in a stack and on a
# port of their own (the e2e of the app run from a local checkout at the same time would
# otherwise replace this server by theirs). Prints "Server compatibility tests: N run, F
# failed" (counted by the report), copies the test report and the JUnit results to
# $REPORT/<evidence folder>/, returns the status of the tests.
android_compat_tests() {
    local app=$1 server=$2 project=$3 port=$4 evidence=$5 status=0 results xml count failed
    local tests=0 failures=0
    COMPOSE_PROJECT_NAME=$project E2E_PORT=$port "$app/e2e/run.sh" --server-dir "$server" || status=$?
    results="$app/app/build/test-results/testPlayDebugUnitTest"
    if [[ -d "$results" ]]; then
        for xml in "$results"/TEST-*e2e*.xml; do
            [[ -f "$xml" ]] || continue
            count=$(sed -n 's/.*<testsuite[^>]* tests="\([0-9]*\)".*/\1/p' "$xml" | head -n 1)
            failed=$(sed -n 's/.*<testsuite[^>]* failures="\([0-9]*\)".*/\1/p' "$xml" | head -n 1)
            tests=$((tests + ${count:-0}))
            failures=$((failures + ${failed:-0}))
        done
        echo "Server compatibility tests: $tests run, $failures failed"
    fi
    # Evidence, before the clone is removed
    mkdir -p "$REPORT/$evidence"
    rm -rf "$REPORT/$evidence/tests-html" "$REPORT/$evidence/tests-junit"
    cp -R "$app/app/build/reports/tests/testPlayDebugUnitTest" "$REPORT/$evidence/tests-html" 2>/dev/null || true
    cp -R "$results" "$REPORT/$evidence/tests-junit" 2>/dev/null || true
    return $status
}
