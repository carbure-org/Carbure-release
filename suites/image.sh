# shellcheck shell=bash
# Suite image: step 1 of every run. Builds the image of the Carbure server (its
# docker/Dockerfile, the one of production and of ./start.sh) from the checkout under
# test, always, as carbure-release/server:test: the portal and the apps are tested on this
# very code, never on an image left over from an earlier run, and the carbure:dev of the
# development stack is left alone. The image is removed at the end of the run. Skipped
# when CARBURE_IMAGE names another image (a published one): the next suites use it.

require_docker
SERVER=$(repo_dir Carbure)
log "Server: $(describe "$SERVER") ($SERVER)"

if [[ -n "${CARBURE_IMAGE:-}" && "$CARBURE_IMAGE" != "$SERVER_TEST_IMAGE" ]]; then
    warn "CARBURE_IMAGE=$CARBURE_IMAGE: no local build, the next suites use that image"
    exit 2
fi

# Forced build: BUILD=1 in this suite only
BUILD=1 server_image "$SERVER"
docker image inspect --format 'Image {{.Id}} built {{.Created}}' "$CARBURE_IMAGE"
docker image history --no-trunc --format '{{.Size}}\t{{.CreatedBy}}' "$CARBURE_IMAGE" > "$REPORT/logs/image-layers.txt" 2>/dev/null || true
log "Images: $CARBURE_IMAGE, $CARBURE_DB_IMAGE"
