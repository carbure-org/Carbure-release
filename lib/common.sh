# shellcheck shell=bash
# Shared functions of run.sh and the suites (sourced, not run).
#
# Set by run.sh before a suite runs: ROOT (this repository), WORKSPACE (the folder of the
# checkouts), WORK (.work/, removed at the end of a run), REPORT (the report folder of the
# run, kept: a suite puts its evidence in $REPORT/<suite>/), BUILD (1: rebuild the images), KEEP (1: leave the stacks, the
# images and .work/), LOCAL (1: test the local checkouts as they are).

# Images built by a run, removed at its end: never the carbure:dev of the development stack
export SERVER_TEST_IMAGE=carbure-release/server:test
export PUSH_TEST_IMAGE=carbure-release/push:test
# The server at its latest release (suite android-release)
export RELEASE_TEST_IMAGE=carbure-release/server:release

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

# Repository of a component option of run.sh (--server, --android…)
component_repo() {
    case "$1" in
        server) echo Carbure ;;
        push) echo Carbure-push ;;
        android) echo Carbure-app-android ;;
        ios) echo Carbure-app-ios ;;
        docs) echo Carbure-docs ;;
        scamprint) echo Carbure-scamprint ;;
    esac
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

# Folder of a repository, printed on stdout (logs on stderr), recorded in
# $REPORT/components.tsv for the report:
# - by default, a checkout from GitHub of its default ref (repos.conf), in .work/repos/;
# - with --ref (a branch, a tag or a commit): that ref from GitHub, or from the local
#   checkout when GitHub does not have it (an unpushed branch or tag);
# - with --local: the local checkout next to Carbure-release, as it is (current branch,
#   uncommitted changes), when there is one;
# - with a second argument (a ref): that ref, whatever --ref and --local say (the latest
#   release of the server, next to its main branch), recorded as "<name> (<ref>)".
repo_dir() {
    local name=$1 ref=${2:-} label=$1 local_dir target commit
    if [[ -n "$ref" ]]; then label="$name ($ref)"; else ref=$(repo_ref "$name"); fi
    # latest: the latest release of the repository
    if [[ "$ref" == latest ]]; then
        ref=$(latest_release "$name")
        [[ -n "$ref" ]] || fail "No release (tag vX.Y.Z) of $name"
        [[ "$label" == "$name" ]] || label="$name ($ref)"
    fi
    local_dir="$WORKSPACE/$name"
    if [[ -z "$ref" && "${LOCAL:-0}" -eq 1 && -d "$local_dir/.git" ]]; then
        record_repo "$name" "local checkout ($(git -C "$local_dir" branch --show-current 2>/dev/null || echo detached))" "$local_dir"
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
    printf 'Cloning %s at %s from GitHub\n' "$name" "$ref" >&2
    git init --quiet "$target" >&2
    # The token (CI) is given to this fetch only, never written in the clone
    if git -C "$target" fetch --quiet --depth 1 "$(repo_url "$name")" "$ref" >&2; then
        git -C "$target" checkout --quiet --detach FETCH_HEAD >&2
        record_repo "$label" "GitHub $ref" "$target"
    elif [[ -d "$local_dir/.git" ]] \
        && commit=$(git -C "$local_dir" rev-parse --verify --quiet "$ref^{commit}"); then
        printf 'Not on GitHub: checking out %s at %s from %s\n' "$name" "$ref" "$local_dir" >&2
        rm -rf "$target"
        git clone --quiet --shared --no-checkout "$local_dir" "$target" >&2
        git -C "$target" checkout --quiet --detach "$commit" >&2
        record_repo "$label" "local $ref (not on GitHub)" "$target"
    else
        fail "Cannot fetch $name at $ref"
    fi
    git -C "$target" remote add origin "https://github.com/$(repo_field "$name" 2).git" 2>/dev/null \
        || git -C "$target" remote set-url origin "https://github.com/$(repo_field "$name" 2).git"
    printf '%s\n' "$target"
}

# Latest release of a repository: its highest tag vX.Y.Z (no pre-release), from GitHub, or
# from the local checkout when GitHub cannot be reached
latest_release() {
    local name=$1 tags
    tags=$(git ls-remote --tags --refs "$(repo_url "$name")" 'v*' 2>/dev/null | sed 's#.*refs/tags/##') \
        || tags=$(git -C "$WORKSPACE/$name" tag --list 'v*' 2>/dev/null) || true
    printf '%s\n' "$tags" | sed -n 's/^v\([0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*\)$/\1/p' \
        | sort -t. -k1,1n -k2,2n -k3,3n | tail -n 1 | sed 's/^./v&/'
}

# One line of $REPORT/components.tsv: repository, source, commit, version
record_repo() {
    [[ -n "${REPORT:-}" ]] || return 0
    local sha
    sha=$(git -C "$3" rev-parse HEAD 2>/dev/null || echo unknown)
    grep -q "^$1	" "$REPORT/components.tsv" 2>/dev/null && return 0
    printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$sha" "$(describe "$3")" >> "$REPORT/components.tsv"
}

# Version of a checkout, for the logs and the summary
describe() {
    git -C "$1" describe --tags --always --dirty 2>/dev/null || echo unknown
}

# Image of the Carbure server (its docker/Dockerfile, the one of production and of its
# development stack), tagged carbure-release/server:test (or the tag given as second argument),
# built when missing or with --build.
# CARBURE_IMAGE gives another image (a published one, e.g. ltoinel/carbure:latest).
server_image() {
    local server=$1 built=${2:-$SERVER_TEST_IMAGE}
    export CARBURE_IMAGE="${CARBURE_IMAGE:-$built}"
    if [[ "$CARBURE_IMAGE" == "$built" ]] && { [[ "${BUILD:-0}" -eq 1 ]] || ! docker image inspect "$CARBURE_IMAGE" >/dev/null 2>&1; }; then
        log "Building the image of the server ($CARBURE_IMAGE, docker/Dockerfile: a few minutes the first time)"
        docker build --quiet -f "$server/docker/Dockerfile" -t "$CARBURE_IMAGE" "$server" >/dev/null
    fi
    # The MariaDB of the server's docker-compose.yml, as the mobile e2e do
    if [[ -z "${CARBURE_DB_IMAGE:-}" ]]; then
        CARBURE_DB_IMAGE="$(sed -n 's/^ *image: *\(mariadb:[^ "]*\).*/\1/p' "$server/docker/docker-compose.yml" | head -n 1)"
    fi
    export CARBURE_DB_IMAGE="${CARBURE_DB_IMAGE:-mariadb:13}"
}
