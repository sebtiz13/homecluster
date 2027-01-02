#!/usr/bin/env bash
APPLICATIONS_FILE="$MISE_PROJECT_ROOT/.mise/assets/applications.yaml"
FNOX_FILE=fnox.local.toml

# Prevent loaded multiple time
[[ -n "${_HELPERS_LOADED:-}" ]] && return 0
_HELPERS_LOADED=1

# Build --limit flag if host is defined
# Usage: limit_flag [hostname]
limit_flag() {
  local host="$1"
  if [[ "$host" != "all" ]]; then
    echo "--limit localhost,$host"
  fi
}

# Run ansible playbook
# Usage: run_ansible <step> [rest...]
run_ansible() {
  local step=$1
  local raw_rest=${2-}
  local rest environment

  if [ "$APP_ENV" == "prod" ]; then
    environment=production
  else
    environment=dev
  fi

  # Handle rest arg
  IFS=" " read -r -a rest <<< "$raw_rest"
  rest+=(--extra-vars "root_domain=${DOMAIN_NAME:?}")

  cd "$ANSIBLE_DIR" && ansible-playbook --inventory "inventories/$environment" "${rest[@]}" "$step.yaml"
  cd ~- || return
}

# Check if an command is installed
# Usage: check_command <command>
check_command() {
  if ! command -v "$1" &> /dev/null; then
    log_error "You should install $1 (see docs/references/mise.md)"
    exit 1
  fi
}

# Check if array contains an element
# Usage: contains_element <element> <array>
contains_element() {
  local target="$1"
  shift
  local element
  for element in "$@"; do
    [[ "$element" == "$target" ]] && return 0
  done
  return 1
}

# Wait until command
# Usage: wait_until <timeout_sec> <cmd> [args...]
wait_until() {
  local deadline=$(( SECONDS + $1 ))
  shift

  until "$@"; do
    (( SECONDS >= deadline )) && return 1
    sleep 2
  done
}

# Generate an password like "pwgen -cnysB -r "'\"\`{}\\|""
# Usage: gen_password [length]
gen_password() {
  local length=${1:-16}

  local pwd=""
  local charset='A-HJ-NP-Za-km-z2-9!#$%&()*+,-./:;<=>?@[]^_~'
  while true; do
    pwd=$(LC_ALL=C tr -dc "$charset" < /dev/urandom | head -c "$length")
    # Ensure : 1 upper, 1 lower, 1 digit, 1 symbol
    if [[ "$pwd" =~ [A-Z] && "$pwd" =~ [a-z] && "$pwd" =~ [0-9] && "$pwd" =~ [^A-Za-z0-9] ]]; then
      printf '%s' "$pwd"
      return 0
    fi
  done
}


###
# Log methods
###

log_info() {
    printf '[INFO] %s\n' "$*" >&2
}
log_notice() {
    printf '\033[0;90m%s\033[0m\n' "$*" >&2
}
log_warn() {
    printf '\033[0;33m[WARN] %s\033[0m\n' "$*" >&2
}
log_error() {
    printf '\033[0;31m[ERROR] %s\033[0m\n' "$*" >&2
}


###
# Application config
###

# Retrieve the full JSON configuration of an application
# Usage: get_application <application>
# Add `name` field, builds the `host` field (<subdomain>.<domain_name>) and
# replaces every `$HOST` occurrence in `get_fields.*`, `oidc.redirect_uris[*]`
# and `oidc.post_logout_redirect_uris[*]`
get_application() {
  if [[ $# -ne 1 || -z ${1:-} ]]; then
      printf 'Usage : get_application <application>\n' >&2
      return 2
  fi

  local application="$1"

  if ! jaq -e --arg app "$application" \
    '.applications[$app] != null' "$APPLICATIONS_FILE" >/dev/null; then
    log_error "Application '$application' not found in $APPLICATIONS_FILE"
    return 1
  fi

  jaq -e --arg app "$application" --arg domain "${DOMAIN_NAME:?}" '
    .applications[$app]
    | .name = $app
    | (if (.subdomain // "") != "" then .subdomain + "." + $domain else $domain end) as $host
    | .host = $host
    | if .get_fields then
        .get_fields |= map_values(if type == "string" then gsub("\\$HOST"; $host) else . end)
      else . end
    | if .oidc then
        .oidc |= (
          if .redirect_uris then .redirect_uris |= map(gsub("\\$HOST"; $host)) else . end
          | if .post_logout_redirect_uris then .post_logout_redirect_uris |= map(gsub("\\$HOST"; $host)) else . end
        )
      else . end
  ' "$APPLICATIONS_FILE"
}

# Retrieve application host (<subdomain>.<domain_name>)
# Usage: get_application_host <application>
get_application_host() {
  if [[ $# -ne 1 || -z ${1:-} ]]; then
      printf 'Usage : get_application_host <application>\n' >&2
      return 2
  fi

  local application="$1"

  if ! jaq -e --arg app "$application" \
    '.applications[$app] != null' "$APPLICATIONS_FILE" >/dev/null; then
    log_error "Application '$application' not found in $APPLICATIONS_FILE"
    return 1
  fi

  jaq -r --arg app "$application" --arg domain "${DOMAIN_NAME:?}" '
      .applications[$app]
      | if (.subdomain // "") != "" then .subdomain + "." + $domain else $domain end
    ' "$APPLICATIONS_FILE"
}


###
# Kubernetes
###

# Check if $KUBECONFIG file exist
check_kubeconfig() {
  if [ ! -f "$KUBECONFIG" ]; then
    log_error "Kubeconfig for your environment doesn't exist. Please run \"mise run node:setup\" first."
    exit 1
  fi
}

# Ping an cluster
# Usage: ping_cluster <cluster>
ping_cluster() {
  kubectl cluster-info --request-timeout=60s --context="$1" >/dev/null 2>&1
}

# Waiting namespace to be available
# Usage: wait_namespace <namespace> <context> [wait_timeout]
wait_namespace() {
  local namespace=$1
  local context=$2
  local wait_timeout=${3:-300s}

  log_notice "Waiting namespace \"$namespace\"..."
  if ! kubectl wait --context="$context" --for=create --for=jsonpath='{.status.phase}'=Active \
      "namespace/$namespace" --timeout="$wait_timeout" >/dev/null; then
    log_error "Namespace \"$namespace\" doesn't exist after $wait_timeout"
    exit 1
  fi
}

# Waiting pod to be available
# Usage: wait_pod <namespace> <label> <context> [wait_timeout]
wait_pod() {
  local namespace=$1
  local label=$2
  local context=$3
  local wait_timeout=${4:-300s}

  log_notice "Waiting pod with label \"$label\" in namespace \"$namespace\"..."
  if ! kubectl wait --context="$context" --for=create --for=condition=Ready pod \
      -n "$namespace" -l "$label" --timeout="$wait_timeout" >/dev/null; then
    log_error "Pod with label \"$label\" doesn't exist after $wait_timeout in namespace \"$namespace\""
    exit 1
  fi
}

###
# Fnox
###

fnox_set() {
  fnox set -c "$FNOX_FILE" -P "$APP_ENV" "$@"
}

fnox_get() {
  fnox get -c "$FNOX_FILE" -P "$APP_ENV" "$@"
}

fnox_ensure_init() {
  if [ ! -f "$MISE_PROJECT_ROOT/$FNOX_FILE" ]; then
    echo "----------------------------------------"
    fnox init -c "$FNOX_FILE"
    echo -e "----------------------------------------\n"
  fi
}

###
# VM
###
# Check if resource exists
# Usage: _virsh_in_list <vm|net|pool> <name> [...args]
_virsh_in_list() {
  local type="$1" name="$2"
  shift 2
  local cmd="list"
  [[ "$type" != "vm" ]] && cmd="${type}-list"

  grep -qx "$name" <(virsh "$cmd" --name "$@")
}

# Check if resource is active
# Usage: virsh_active <vm|net|pool> <name>
virsh_active() { _virsh_in_list "$1" "$2"; }
# Check if resource is defined
# Usage: virsh_defined <vm|net|pool> <name>
virsh_defined() { _virsh_in_list "$1" "$2" --all; }

# Start an resource
# Usage: virsh_start <vm|net|pool> <name> [label]
virsh_start() {
  local type="$1" name="$2" label="${3:-$1}"

  if ! virsh_active "$type" "$name"; then
    local cmd="start"
    [[ "$type" != "vm" ]] && cmd="${type}-start"

    echo "Starting $label $name..."
    virsh "$cmd" "$name"
  else
    log_notice "$label \"$name\" is already started."
  fi
}
# Stop an resource
# Usage: virsh_stop <vm|net|pool> <name> [label]
virsh_stop() {
  local type="$1" name="$2" label="${3:-$1}"

  if virsh_active "$type" "$name"; then
    local cmd="destroy"
    [[ "$type" != "vm" ]] && cmd="${type}-destroy"

    virsh "$cmd" "$name"
  else
    log_notice "$label \"$name\" is already stopped."
  fi
}

get_vm_state() {
  local vm="$1"
  local state

  if state=$(virsh domstate "$vm" 2>/dev/null); then
    echo "$state" | tr -d '\r' | xargs
  else
    echo "not-found"
  fi
}
