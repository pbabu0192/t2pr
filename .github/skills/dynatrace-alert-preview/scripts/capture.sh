#!/usr/bin/env bash
# usage: capture.sh on <out-dir> | capture.sh off
# Recreates only the app's otel-lgtm container. Both directions wipe the Grafana data held in it.
set -euo pipefail
source "$(dirname "$0")/common.sh"

compose_file=$APP_REPO/$APP_COMPOSE_FILE
[[ -f $compose_file ]] || { echo "no compose file at $compose_file; set APP_REPO or alert_preview.app_repo" >&2; exit 1; }
compose=(docker compose ${APP_COMPOSE_PROJECT:+-p "$APP_COMPOSE_PROJECT"} -f "$compose_file")

wait_for_grafana() {
    for _ in $(seq 1 60); do
        curl -sf localhost:3000/api/health >/dev/null && return 0
        sleep 2
    done
    echo "grafana did not come up on :3000" >&2
    exit 1
}

case ${1:-} in
on)
    out=$(mkdir -p "${2:?out dir}" && cd "$2" && pwd)
    mkdir -p "$out/.capture/data"
    # Collector runs as a non-root user inside the container.
    chmod 777 "$out/.capture/data"
    rm -f "$out/.capture/data/otlp-logs.json" "$out/otlp-logs.json"
    cat >"$out/.capture/overlay.yaml" <<'EOF'
exporters:
  file/capture:
    path: /capture/otlp-logs.json
    flush_interval: 1s
service:
  pipelines:
    logs:
      exporters: [otlp_http/logs, file/capture]
EOF
    cat >"$out/.capture/compose.override.yml" <<EOF
services:
  otel-lgtm:
    environment:
      OTELCOL_EXTRA_ARGS: "--config=file:/capture-cfg/overlay.yaml"
    volumes:
      - $out/.capture/overlay.yaml:/capture-cfg/overlay.yaml:ro
      - $out/.capture/data:/capture
EOF
    "${compose[@]}" -f "$out/.capture/compose.override.yml" up -d --force-recreate otel-lgtm
    wait_for_grafana
    ln -sf .capture/data/otlp-logs.json "$out/otlp-logs.json"
    echo "capture on: $out/otlp-logs.json"
    ;;
off)
    "${compose[@]}" up -d --force-recreate otel-lgtm
    wait_for_grafana
    echo "capture off: otel-lgtm back to repo config"
    ;;
*)
    echo "usage: capture.sh on <out-dir> | off" >&2
    exit 2
    ;;
esac
