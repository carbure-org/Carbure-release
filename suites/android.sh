# shellcheck shell=bash
# Suite android: debug build of the Android app (both flavors, play and foss), then its
# server compatibility tests (e2e/run.sh of the app) against the Carbure server of this
# run. Needs a JDK and the Android SDK (Android Studio; ANDROID_HOME in CI).

# shellcheck source=lib/android.sh
source "$ROOT/lib/android.sh"
require_docker
ANDROID=$(repo_dir Carbure-app-android)
SERVER=$(repo_dir Carbure)
log "Android app: $(describe "$ANDROID") ($ANDROID)"
log "Server: $(describe "$SERVER")"
android_env "$ANDROID"

log "Build (assembleDebug)"
"$ANDROID/gradlew" -p "$ANDROID" assembleDebug --quiet
# One line per APK built, counted by the report
find "$ANDROID/app/build/outputs/apk" -name '*.apk' -exec basename {} \; | sed 's/^/APK built: /'

# The image of the server is the one of this run (built by the image suite or here)
server_image "$SERVER"
android_compat_tests "$ANDROID" "$SERVER" carbure-release-android 8095 android
