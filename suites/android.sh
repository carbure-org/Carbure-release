# shellcheck shell=bash
# Suite android: debug build of the Android app (both flavors, play and foss), then its
# server compatibility tests (e2e/run.sh of the app) against the Carbure server of this
# run. Needs a JDK and the Android SDK (Android Studio; ANDROID_HOME in CI).

require_docker
ANDROID=$(repo_dir Carbure-app-android)
SERVER=$(repo_dir Carbure)
log "Android app: $(describe "$ANDROID") ($ANDROID)"
log "Server: $(describe "$SERVER")"

# Gradle needs a JDK to start: the one of Android Studio when none is installed (macOS has
# a /usr/bin/java stub that only asks to install one, so run it rather than look for it)
STUDIO_JDK="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
if [[ -z "${JAVA_HOME:-}" ]] && ! java -version >/dev/null 2>&1 && [[ -d "$STUDIO_JDK" ]]; then
    export JAVA_HOME="$STUDIO_JDK"
fi

# The Android SDK: a fresh clone has no local.properties (sdk.dir of Android Studio)
if [[ -z "${ANDROID_HOME:-}" && ! -f "$ANDROID/local.properties" && -d "$HOME/Library/Android/sdk" ]]; then
    export ANDROID_HOME="$HOME/Library/Android/sdk"
fi

log "Build (assembleDebug)"
"$ANDROID/gradlew" -p "$ANDROID" assembleDebug --quiet
# One line per APK built, counted by the report
find "$ANDROID/app/build/outputs/apk" -name '*.apk' -exec basename {} \; | sed 's/^/APK built: /'

# The image of the server is the one of this run (built by the image suite or here)
server_image "$SERVER"
# A stack and a port of its own: the e2e of the app run from a local checkout at the same
# time would otherwise replace this server by theirs (same project name in the app)
export COMPOSE_PROJECT_NAME=carbure-release-android E2E_PORT=8095
STATUS=0
"$ANDROID/e2e/run.sh" --server-dir "$SERVER" || STATUS=$?
# Tests of the JUnit results, counted by the report
results="$ANDROID/app/build/test-results/testPlayDebugUnitTest"
if [[ -d "$results" ]]; then
    tests=0 failures=0
    for xml in "$results"/TEST-*e2e*.xml; do
        [[ -f "$xml" ]] || continue
        count=$(sed -n 's/.*<testsuite[^>]* tests="\([0-9]*\)".*/\1/p' "$xml" | head -n 1)
        failed=$(sed -n 's/.*<testsuite[^>]* failures="\([0-9]*\)".*/\1/p' "$xml" | head -n 1)
        tests=$((tests + ${count:-0}))
        failures=$((failures + ${failed:-0}))
    done
    echo "Server compatibility tests: $tests run, $failures failed"
fi
# Evidence, before the clone is removed: the test report (HTML) and the JUnit results
mkdir -p "$REPORT/android"
cp -R "$ANDROID/app/build/reports/tests/testPlayDebugUnitTest" "$REPORT/android/tests-html" 2>/dev/null || true
cp -R "$results" "$REPORT/android/tests-junit" 2>/dev/null || true
exit $STATUS
