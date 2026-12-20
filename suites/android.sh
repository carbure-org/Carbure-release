# shellcheck shell=bash
# Suite android: debug build of the Android app (both flavors, play and foss), then its
# server compatibility tests (e2e/run.sh of the app) against the Carbure server of this
# run. Needs a JDK and the Android SDK (Android Studio; ANDROID_HOME in CI).

require_docker
ANDROID=$(repo_dir Carbure-app-android)
SERVER=$(repo_dir Carbure)
log "Android app: $(describe "$ANDROID") ($ANDROID)"
log "Server: $(describe "$SERVER")"

# Gradle needs a JDK to start: the one of Android Studio when none is installed (macOS)
STUDIO_JDK="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
if [[ -z "${JAVA_HOME:-}" ]] && ! command -v java >/dev/null 2>&1 && [[ -d "$STUDIO_JDK" ]]; then
    export JAVA_HOME="$STUDIO_JDK"
fi

log "Build (assembleDebug)"
"$ANDROID/gradlew" -p "$ANDROID" assembleDebug --quiet
mkdir -p "$REPORT/android"
find "$ANDROID/app/build/outputs/apk" -name '*.apk' -exec cp {} "$REPORT/android/" \;
ls "$REPORT/android"

# The image of the server is the one of this run (built by the server suite or here)
server_image "$SERVER"
STATUS=0
"$ANDROID/e2e/run.sh" --server-dir "$SERVER" || STATUS=$?
cp -R "$ANDROID/app/build/reports/tests/testPlayDebugUnitTest" "$REPORT/android/tests" 2>/dev/null || true
exit $STATUS
