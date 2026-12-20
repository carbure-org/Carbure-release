# shellcheck shell=bash
# Suite image: step 1 of every run. Builds the development image of the Carbure server
# (carbure:dev, docker/Dockerfile, as its ./start.sh --build does) from the checkout under
# test, always, so that the portal and the apps are tested on this very code and never on
# an image left over from an earlier run. Skipped when CARBURE_IMAGE names another image
# (a published one): the next suites then use that image.

require_docker
SERVER=$(repo_dir Carbure)
log "Server: $(describe "$SERVER") ($SERVER)"

if [[ -n "${CARBURE_IMAGE:-}" && "$CARBURE_IMAGE" != carbure:dev ]]; then
    warn "CARBURE_IMAGE=$CARBURE_IMAGE: no local build, the next suites use that image"
    exit 2
fi

# Forced build: BUILD=1 in this suite only
BUILD=1 server_image "$SERVER"
docker image inspect --format 'Image {{.Id}} built {{.Created}}' "$CARBURE_IMAGE" \
    | tee "$REPORT/image.txt"
echo "Server: $(describe "$SERVER")" >> "$REPORT/image.txt"
log "Images: $CARBURE_IMAGE, $CARBURE_DB_IMAGE"
