# shellcheck shell=bash
# Suite portal: step 2, after the image suite. The portal end-to-end tests of the Carbure
# server (tests/e2e, Playwright) in Docker (stack/portal.yml), on the image of this run
# (carbure-release/server:test, built by the image suite, or here when it is missing).
# PORTAL_ARGS: extra arguments of playwright test (e.g. "specs/auth.spec.js" or
# "--shard=1/4").

require_docker
SERVER=$(repo_dir Carbure)
log "Server: $(describe "$SERVER") ($SERVER)"

server_image "$SERVER"
log "Images: $CARBURE_IMAGE, $CARBURE_DB_IMAGE"

# Playwright of the server's tests: its image has the browsers of that exact version
PLAYWRIGHT_VERSION=$(awk '/"node_modules\/@playwright\/test"/ { found = 1 } found && /"version"/ { gsub(/[",]/, "", $2); print $2; exit }' \
    "$SERVER/tests/e2e/package-lock.json")
[[ -n "$PLAYWRIGHT_VERSION" ]] || fail "No @playwright/test in $SERVER/tests/e2e/package-lock.json"
log "Playwright $PLAYWRIGHT_VERSION"

export CARBURE_SERVER_DIR="$SERVER" PLAYWRIGHT_VERSION PORTAL_ARGS="${PORTAL_ARGS:-}"
COMPOSE=(docker compose -f "$ROOT/stack/portal.yml")
# PORTAL_COMPOSE_OVERRIDE: a Compose file merged over stack/portal.yml (a proxy, other
# networks…)
[[ -n "${PORTAL_COMPOSE_OVERRIDE:-}" ]] && COMPOSE+=(-f "$PORTAL_COMPOSE_OVERRIDE")
mkdir -p "$REPORT/portal"
# Evidence: the logs of the server and of its database, always (a flaky test too), taken
# before the stack is removed
# shellcheck disable=SC2317,SC2329 # called by the trap
cleanup() {
    "${COMPOSE[@]}" logs --no-color --timestamps api > "$REPORT/portal/api.log" 2>&1 || true
    "${COMPOSE[@]}" logs --no-color --timestamps db > "$REPORT/portal/db.log" 2>&1 || true
    [[ "$KEEP" -eq 1 ]] || "${COMPOSE[@]}" down --volumes --remove-orphans >/dev/null 2>&1 || true
}
trap cleanup EXIT

"${COMPOSE[@]}" down --volumes --remove-orphans >/dev/null 2>&1 || true
STATUS=0
"${COMPOSE[@]}" up --quiet-pull --abort-on-container-exit --exit-code-from tests --attach tests || STATUS=$?
[[ $STATUS -eq 0 ]] || warn "Portal tests failed: Playwright report in $REPORT/portal/html, server logs in $REPORT/portal/api.log"
if [[ "$KEEP" -eq 1 ]]; then
    "${COMPOSE[@]}" up --detach --wait db api >/dev/null
    log "Stack left running: http://127.0.0.1:${PORTAL_PORT:-8093}/portal/ (docker compose -f stack/portal.yml down -v)"
fi
exit $STATUS
