# shellcheck shell=bash
# Suite push: the Docker image of the Carbure Push relay (docker/Dockerfile), started with
# MariaDB and Redis as deployed (stack/push.yml): /v1/health answers and the
# administration command reads the database. Its PHPUnit tests stay in its own CI.

require_docker
PUSH=$(repo_dir Carbure-push)
log "Carbure Push: $(describe "$PUSH") ($PUSH)"

export PUSH_IMAGE="${PUSH_IMAGE:-$PUSH_TEST_IMAGE}"
# Always rebuilt from the checkout under test (an image left by an earlier run would test
# an older relay); PUSH_IMAGE gives another image
if [[ "$PUSH_IMAGE" == "$PUSH_TEST_IMAGE" ]]; then
    log "Building the image of the relay ($PUSH_IMAGE)"
    docker build --quiet -f "$PUSH/docker/Dockerfile" -t "$PUSH_IMAGE" "$PUSH" >/dev/null
fi
# The MariaDB and Redis of its sample deployment
images=$(sed -n 's/^ *image: *\([^ "]*\).*/\1/p' "$PUSH/docker/docker-compose.sample.yml")
export PUSH_DB_IMAGE="${PUSH_DB_IMAGE:-$(grep -m1 '^mariadb:' <<< "$images" || echo mariadb:11.4)}"
export PUSH_REDIS_IMAGE="${PUSH_REDIS_IMAGE:-$(grep -m1 '^redis:' <<< "$images" || echo redis:8-alpine)}"
log "Images: $PUSH_IMAGE, $PUSH_DB_IMAGE, $PUSH_REDIS_IMAGE"

# Configuration of the relay: the sample one, with a light proof of work as in its CI
export PUSH_DATA="$WORK/push-data"
rm -rf "$PUSH_DATA" && mkdir -p "$PUSH_DATA"
sed -e 's#^pow_difficulty=.*#pow_difficulty=8#' "$PUSH/conf/relay.sample.ini" > "$PUSH_DATA/relay.ini"

COMPOSE=(docker compose -f "$ROOT/stack/push.yml")
mkdir -p "$REPORT/push"
# Evidence: the logs of the relay, taken before the stack is removed
# shellcheck disable=SC2317,SC2329 # called by the trap
cleanup() {
    "${COMPOSE[@]}" logs --no-color --timestamps > "$REPORT/push/stack.log" 2>&1 || true
    [[ "$KEEP" -eq 1 ]] || "${COMPOSE[@]}" down --volumes --remove-orphans >/dev/null 2>&1 || true
}
trap cleanup EXIT
"${COMPOSE[@]}" down --volumes --remove-orphans >/dev/null 2>&1 || true
"${COMPOSE[@]}" up --detach --quiet-pull --wait db redis
"${COMPOSE[@]}" up --detach relay

URL="http://127.0.0.1:${PUSH_PORT:-8094}/v1/health"
for _ in $(seq 1 60); do
    if HEALTH=$(curl --fail --silent --show-error "$URL" 2>/dev/null); then
        log "Health: $HEALTH"
        "${COMPOSE[@]}" exec -T relay php bin/push-admin keys:list
        log "The relay answers and reads its database"
        exit 0
    fi
    sleep 1
done
"${COMPOSE[@]}" logs --no-color --tail 100 relay >&2
fail "The relay does not answer on $URL after 60 s"
