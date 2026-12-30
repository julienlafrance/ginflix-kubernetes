# shellcheck shell=bash
# Pinned containers used by the checks. Sourced.

YQ=mikefarah/yq@sha256:fa87b3ad7c976c0bed64906caf15d7038da29b47d70259a613aa7694de6dc71b # 4.55.1
yq_json()     { docker run --rm -i "$YQ" -o=json '.'; }
yq_select()   { docker run --rm -i "$YQ" "select($1)"; }
kubeconform() { docker run --rm -i ghcr.io/yannh/kubeconform@sha256:0925177fb05b44ce18574076141b5c3d83235e1904d3f952182ac99ddc45762c "$@"; } # 0.6.7
yamllint()    { docker run --rm -v "$ROOT:/data:ro" cytopia/yamllint@sha256:3e9eb827ab2b12a5ea5f49d4257bb3aca94bba9f1ba427c8bc7f2456385a5204 "$@"; } # 1.32.0
shellcheck()  { docker run --rm -v "$ROOT:/mnt:ro" koalaman/shellcheck@sha256:c9a9cafadb136460fb5a362f6d111427486be1762adb3493d80a56a53c1cc00f "$@"; } # 0.12.0

# Debian Chromium, which decodes H.264, behind a WebDriver server. It shares the network of this
# machine because the application only listens on 127.0.0.1.
CHROMIUM=selenium/standalone-chromium@sha256:d0e779c70b1a656007100111274aebef9e40075a24bb6c138de2025de092e1b3 # 156
start_chromium() { # <container name> <port of the WebDriver server>
  docker run --rm --detach --name "$1" --network host --shm-size 2g --entrypoint chromedriver "$CHROMIUM" \
    --port="$2" >/dev/null
}
