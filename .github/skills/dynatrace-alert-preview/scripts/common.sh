# Sourced by the other scripts. Env vars win; otherwise the alert_preview: block in
# repositories.local.yaml; otherwise the defaults below.
script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../../scripts" && pwd)
. "$script_dir/roots.sh"   # sets data_root (the workbench)
workbench=$data_root
registry=$workbench/repositories.local.yaml

setting() {
    [[ -f $registry ]] || return 0
    awk -v key="$1" '
        /^alert_preview:/ { inside = 1; next }
        inside && /^[^ #]/ { exit }
        inside && $1 == key ":" { sub(/^[^:]*: */, ""); sub(/ *#.*/, ""); print; exit }
    ' "$registry"
}

repo_path() {  # relative paths resolve against repos_root, like repositories: entries
    local p=$1 root
    [[ -z $p || $p == /* ]] && { echo "$p"; return; }
    root=$(sed -n 's/^repos_root: *//p' "$registry" 2>/dev/null | sed 's/ *#.*//')
    echo "${root:+$root/}$p"
}

APP_REPO=${APP_REPO:-$(repo_path "$(setting app_repo)")}
RULES_REPO=${RULES_REPO:-$(repo_path "$(setting rules_repo)")}
APP_COMPOSE_FILE=${APP_COMPOSE_FILE:-$(setting compose_file)}
APP_COMPOSE_FILE=${APP_COMPOSE_FILE:-docker/docker-compose.yml}
APP_COMPOSE_PROJECT=${APP_COMPOSE_PROJECT:-$(setting compose_project)}
RULES_TEMPLATE=${RULES_TEMPLATE:-$(setting rules_template)}
export RULES_TEMPLATE=${RULES_TEMPLATE:-modules/shared/dynatrace/main.tf}
KEY_ATTRS=${KEY_ATTRS:-$(setting key_attrs)}
export KEY_ATTRS=${KEY_ATTRS:-correlationId}

if [[ -z ${DOCKER_HOST:-} && -S $HOME/.rd/docker.sock ]]; then  # Rancher Desktop
    export DOCKER_HOST=unix://$HOME/.rd/docker.sock
fi
