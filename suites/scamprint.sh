# shellcheck shell=bash
# Suite scamprint: the referential of ScamPrint (bsl-fr.yaml of Carbure-scamprint) is
# read by the YAML reader of the Carbure server of this run (Carbure\Lib\Yaml, a subset
# of YAML: the server refuses the whole file otherwise), in the server's image.

require_docker
SCAMPRINT=$(repo_dir Carbure-scamprint)
SERVER=$(repo_dir Carbure)
log "ScamPrint: $(describe "$SCAMPRINT") ($SCAMPRINT)"
log "Server: $(describe "$SERVER")"

server_image "$SERVER"
docker run --rm --entrypoint php -v "$SERVER:/carbure:ro" -v "$SCAMPRINT:/scamprint:ro" "$CARBURE_IMAGE" -r '
    require "/carbure/src/lib/Yaml.php";
    $data = Carbure\Lib\Yaml::parse(file_get_contents("/scamprint/bsl-fr.yaml"));
    if (empty($data["entries"])) {
        fwrite(STDERR, "No entries read by the server\n");
        exit(1);
    }
    echo count($data["entries"]), " entries read by the server\n";'
