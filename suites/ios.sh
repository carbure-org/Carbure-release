# shellcheck shell=bash
# Suite ios (macOS with Xcode only): the server compatibility tests of the iOS app
# (e2e/run.sh of the app: builds the app and its tests, runs them in the simulator)
# against the Carbure server of this run. Skipped elsewhere.

if [[ "$(uname -s)" != Darwin ]] || ! command -v xcodebuild >/dev/null 2>&1; then
    warn "The iOS suite needs macOS and Xcode: skipped"
    exit 2
fi
# xcode-select may point to the Command Line Tools, which have no simulator
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi

require_docker
IOS=$(repo_dir Carbure-app-ios)
SERVER=$(repo_dir Carbure)
log "iOS app: $(describe "$IOS") ($IOS)"
log "Server: $(describe "$SERVER")"

server_image "$SERVER"
# A stack and a port of its own: the e2e of the app run from a local checkout at the same
# time would otherwise replace this server by theirs (same project name in the app)
export COMPOSE_PROJECT_NAME=carbure-release-ios E2E_PORT=8096
STATUS=0
"$IOS/e2e/run.sh" --server-dir "$SERVER" || STATUS=$?
# Evidence, before the clone is removed: the result bundle (open it in Xcode)
if [[ -d "$IOS/build/ServerCompatibility.xcresult" ]]; then
    mkdir -p "$REPORT/ios"
    cp -R "$IOS/build/ServerCompatibility.xcresult" "$REPORT/ios/"
fi
exit $STATUS
