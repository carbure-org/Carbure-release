# shellcheck shell=bash
# Shared functions of run.sh and the suites (sourced, not run).
#
# Set by run.sh before a suite runs: ROOT (this repository), WORKSPACE (the folder of the
# checkouts), WORK (.work/), REPORT (the report folder of the run), BUILD (1: rebuild the
# images), KEEP (1: leave the stacks running), CLONE (1: always clone).

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mWarning:\033[0m %s\n' "$*" >&2; }
fail() { printf '\033[1;31mError:\033[0m %s\n' "$*" >&2; exit 1; }

# Docker Desktop installs its CLI in the app bundle, not always on the PATH
if ! command -v docker >/dev/null 2>&1 && [[ -x /Applications/Docker.app/Contents/Resources/bin/docker ]]; then
    export PATH="/Applications/Docker.app/Contents/Resources/bin:$PATH"
fi

require_docker() {
    command -v docker >/dev/null 2>&1 || fail "Docker is required (Docker Desktop on macOS)"
    docker info >/dev/null 2>&1 || fail "Docker is not running"
}

# GitHub repository and default ref of a repository of repos.conf
repo_field() {
    local name=$1 field=$2
    awk -v n="$name" -v f="$field" '$1 == n { print $f }' "$ROOT/repos.conf"
}

# Ref asked with --ref <name>=<ref> (REFS: one "name=ref" per line), empty otherwise
repo_ref() {
    printf '%s\n' "${REFS:-}" | awk -F= -v n="$1" '$1 == n { print $2 }' | tail -n 1
}

# URL to clone a repository: with CARBURE_TESTS_TOKEN (CI: the private repositories), an
# authenticated URL, never printed
repo_url() {
    local slug
    slug=$(repo_field "$1" 2)
    [[ -n "$slug" ]] || fail "Unknown repository $1 (repos.conf)"
    if [[ -n "${CARBURE_TESTS_TOKEN:-}" ]]; then
        printf 'https://x-access-token:%s@github.com/%s.git' "$CARBURE_TESTS_TOKEN" "$slug"
    else
        printf 'https://github.com/%s.git' "$slug"
    fi
}

# Folder of a repository, printed on stdout (logs on stderr):
# - with --ref (a branch, a tag or a commit): a checkout of that ref, from the local
#   checkout when there is one (its branches and tags, even unpushed), from GitHub otherwise;
# - with --clone, or without a local checkout: a checkout of the default ref of repos.conf;
# - otherwise the local checkout next to Carbure-release, as it is (current branch, changes).
repo_dir() {
    local name=$1 ref local_dir target commit
    ref=$(repo_ref "$name")
    local_dir="$WORKSPACE/$name"
    if [[ -z "$ref" && "${CLONE:-0}" -eq 0 && -d "$local_dir/.git" ]]; then
        printf '%s\n' "$local_dir"
        return
    fi
    ref=${ref:-$(repo_field "$name" 3)}
    target="$WORK/repos/$name@${ref//\//-}"
    if [[ -d "$target/.git" ]]; then
        printf '%s\n' "$target"
        return
    fi
    rm -rf "$target"
    mkdir -p "$WORK/repos"
    if [[ -d "$local_dir/.git" ]]; then
        printf 'Checking out %s at %s from %s\n' "$name" "$ref" "$local_dir" >&2
        commit=$(git -C "$local_dir" rev-parse --verify --quiet "$ref^{commit}" \
            || git -C "$local_dir" rev-parse --verify --quiet "origin/$ref^{commit}") \
            || fail "No $ref in $local_dir"
        git clone --quiet --shared --no-checkout "$local_dir" "$target" >&2
        git -C "$target" checkout --quiet --detach "$commit" >&2
    else
        printf 'Cloning %s at %s from GitHub\n' "$name" "$ref" >&2
        git init --quiet "$target" >&2
        # The token (CI) is given to this fetch only, never written in the clone
        git -C "$target" fetch --quiet --depth 1 "$(repo_url "$name")" "$ref" >&2 \
            || fail "Cannot fetch $name at $ref"
        git -C "$target" checkout --quiet --detach FETCH_HEAD >&2
    fi
    git -C "$target" remote add origin "https://github.com/$(repo_field "$name" 2).git" 2>/dev/null \
        || git -C "$target" remote set-url origin "https://github.com/$(repo_field "$name" 2).git"
    printf '%s\n' "$target"
}

# Version of a checkout, for the logs and the summary
describe() {
    git -C "$1" describe --tags --always --dirty 2>/dev/null || echo unknown
}

# Image of the Carbure server (docker/Dockerfile, carbure:dev as built by its ./start.sh):
# always built by the image suite (BUILD=1), built here when missing (a suite run alone).
# CARBURE_IMAGE gives another image (a published one).
server_image() {
    local server=$1
    export CARBURE_IMAGE="${CARBURE_IMAGE:-carbure:dev}"
    if [[ "$CARBURE_IMAGE" == carbure:dev ]] && { [[ "${BUILD:-0}" -eq 1 ]] || ! docker image inspect carbure:dev >/dev/null 2>&1; }; then
        log "Building the image of the server (carbure:dev, as ./start.sh --build does: a few minutes)"
        docker compose -f "$server/docker/docker-compose.yml" -f "$server/docker/docker-compose.dev.yml" build carbure
    fi
    # The MariaDB of the server's docker-compose.yml, as the mobile e2e do
    if [[ -z "${CARBURE_DB_IMAGE:-}" ]]; then
        CARBURE_DB_IMAGE="$(sed -n 's/^ *image: *\(mariadb:[^ "]*\).*/\1/p' "$server/docker/docker-compose.yml" | head -n 1)"
    fi
    export CARBURE_DB_IMAGE="${CARBURE_DB_IMAGE:-mariadb:13}"
}
