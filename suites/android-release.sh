# shellcheck shell=bash
# Suite android-release: the server compatibility tests of the Android app of this run
# against the latest release of the server (its highest tag vX.Y.Z, the version the users
# run), as the suite android does against its main branch: an app must keep working with
# the server the users have. --server-release vX.Y.Z (SERVER_RELEASE) tests another release. The image of that
# release is built from its tag (carbure-release/server:release, removed at the end).

# shellcheck source=lib/android.sh
source "$ROOT/lib/android.sh"
require_docker
if [[ -n "${CARBURE_IMAGE:-}" ]]; then
    warn "CARBURE_IMAGE=$CARBURE_IMAGE replaces the images built from the commits: skipped"
    exit 2
fi
RELEASE=${SERVER_RELEASE:-latest}
[[ "$RELEASE" != latest ]] || RELEASE=$(latest_release Carbure)
[[ -n "$RELEASE" ]] || fail "No release (tag vX.Y.Z) of Carbure found"
ANDROID=$(repo_dir Carbure-app-android)
SERVER=$(repo_dir Carbure "$RELEASE")
log "Android app: $(describe "$ANDROID") ($ANDROID)"
log "Server: latest release $RELEASE ($SERVER)"
android_env "$ANDROID"

server_image "$SERVER" "$RELEASE_TEST_IMAGE"
android_compat_tests "$ANDROID" "$SERVER" carbure-release-android-release 8097 android-release
