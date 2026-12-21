#!/usr/bin/env bash
#MISE hide=true
APPLICATIONS_FILE="$MISE_PROJECT_ROOT/.mise/assets/applications.yaml"

# Validate DOMAIN_NAME
# Usage: validate_args <environment> [domain]
validate_args() {
  local env="$1"
  local domain="$2"
  # Fallback domain in dev to apply regex
  if [[ "$env" == "dev" && -z "$domain" ]]; then
    domain="${VM_DOMAIN_NAME:-local.vm}"
  fi

  if [[ "$env" == "production" && -z "$domain" ]]; then
    log_error "<domain> is required in production environment"
    exit 1
  fi

  local regex='^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,63}$'
  if [[ ! "$domain" =~ $regex ]]; then
    log_error "<domain> ($domain) is not a valid domain name"
    exit 1
  fi
}

# Resolve domain name with development fallback
# Usage: resolve_domain <environment> [domain]
resolve_domain() {
  local env="$1"
  local domain="$2"

  if [[ "$env" == "dev" && -z "$domain" ]]; then
    echo "${VM_DOMAIN_NAME:-local.vm}"
  else
    echo "$domain"
  fi
}

# Build --limit flag if host is defined
# Usage: limit_flag [hostname]
limit_flag() {
  local host="$1"
  if [[ "$host" != "all" ]]; then
    echo "--limit localhost,$host"
  fi
}

# Run ansible playbook
# Usage: run_ansible <step> <environment> [domain] [rest]
run_ansible() {
  local git_branch
  local rest

  # Handle rest arg
  if [[ "${3:-}" == -* ]]; then
    IFS=" " read -r -a rest <<< "${3:-}"
  else
    git_branch=$(git rev-parse --abbrev-ref HEAD)
    # shellcheck disable=SC2089
    IFS=" " read -r -a rest <<< "${4:-}"
    rest+=(--extra-vars "root_domain=$3" --extra-vars "git_branch=$git_branch")
  fi

  cd "$ANSIBLE_DIR" && ansible-playbook --inventory "inventories/$2" "${rest[@]}" "$1.yaml"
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
# Usage: get_application <application> <domain_name>
# Add `name` field, builds the `host` field (<subdomain>.<domain_name>) and
# replaces every `$HOST` occurrence in `get_fields.*`, `oidc.redirect_uris[*]`
# and `oidc.post_logout_redirect_uris[*]`
get_application() {
  if [[ $# -ne 2 || -z ${1:-} || -z ${2:-} ]]; then
      printf 'Usage : get_application <application> <domain_name>\n' >&2
      return 2
  fi

  local application domain_name
  application="$1"
  domain_name="$2"

  if ! jaq -e --arg app "$application" \
    '.applications[$app] != null' "$APPLICATIONS_FILE" >/dev/null; then
    log_error "Application '$application' not found in $APPLICATIONS_FILE"
    return 1
  fi

  jaq -e --arg app "$application" --arg domain "$domain_name" '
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
# Usage: get_application_host <application> <domain_name>
get_application_host() {
  if [[ $# -ne 2 || -z ${1:-} || -z ${2:-} ]]; then
      printf 'Usage : get_application_host <application> <domain_name>\n' >&2
      return 2
  fi

  local application domain_name
  application="$1"
  domain_name="$2"

  if ! jaq -e --arg app "$application" \
    '.applications[$app] != null' "$APPLICATIONS_FILE" >/dev/null; then
    log_error "Application '$application' not found in $APPLICATIONS_FILE"
    return 1
  fi

  jaq -r --arg app "$application" --arg domain "$domain_name" '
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
  fnox set -c fnox.local.toml -P "$APP_ENV" "$@"
}
fnox_get() {
  fnox get -c fnox.local.toml -P "$APP_ENV" "$@"
}
