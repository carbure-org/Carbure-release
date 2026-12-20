# shellcheck shell=bash
# Suite docs: strict build of the documentation (carbure.org) as its CI does, in a Python
# container: a broken link or page fails.

require_docker
DOCS=$(repo_dir Carbure-docs)
log "Documentation: $(describe "$DOCS") ($DOCS)"

# DOCKER_RUN_ARGS: extra options of docker run (a proxy, its certificate…)
# shellcheck disable=SC2086
docker run --rm ${DOCKER_RUN_ARGS:-} -v "$DOCS:/src:ro" -w /docs "${DOCS_PYTHON_IMAGE:-python:3.12-slim}" bash -c '
    set -euo pipefail
    # A copy: the build writes caches next to the sources, which stay read-only
    cp -R /src/. /docs
    pip install --quiet --disable-pip-version-check --root-user-action=ignore -r docs/requirements.txt
    mkdocs build --strict --site-dir /tmp/site
    echo "$(find /tmp/site -name "*.html" | wc -l) pages built"'
