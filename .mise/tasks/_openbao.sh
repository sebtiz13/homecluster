#!/usr/bin/env bash
#MISE hide=true

# shellcheck source=.mise/tasks/_lib.sh
source "$MISE_PROJECT_ROOT/.mise/tasks/_lib.sh"

# Export `BAO_ADDR` and `BAO_TOKEN` to use `bao` command
# Usage: bao_login <domain_name>
bao_login() {
  local domain_name=$1

  BAO_ADDR=https://$(get_application_host openbao "$domain_name")
  BAO_TOKEN=$(fnox_get OPENBAO_TOKEN) || {
    log_error "OPENBAO_TOKEN not found in fnox"
    exit 1
  }
  declare -rgx BAO_ADDR BAO_TOKEN
}

ensure_bao_secret_engine() {
  local list=$1
  local path=$2
  local type=${3:-kv-v2}

  if ! jaq -e --arg p "${path%/}/" 'has($p)' <<< "$list" >/dev/null; then
    bao secrets enable -path="${path%/}" "$type" >/dev/null
    log_notice "Secret engine \"${path%/}/\" as been enabled."
  else
    log_notice "Secret engine \"${path%/}/\" is already enabled. Skip."
  fi
}

# Returns 0 if the auth method was created, 1 if it already exists
create_bao_auth_method() {
  local list=$1
  local path=$2
  local type=$3

  if ! jaq -e --arg p "${path%/}/" 'has($p)' <<< "$list" >/dev/null; then
    bao auth enable -path="${path%/}" "$type" >/dev/null
    log_notice "Auth method \"${path%/}/\" as been enabled."
  else
    log_notice "Auth method \"${path%/}/\" is already enabled. Skip."
    return 1
  fi
}

# Get an KV secret with waiting until it found
# Usage: bao_wait_kv_get <mount> <path> [max_retries] [interval]
bao_wait_kv_get() {
  local mount=$1
  local path=$2
  local max_retries=${3:-60}
  local interval=${4:-10}
  local attempt json rc

  for ((attempt = 1; attempt <= max_retries; attempt++)); do
    rc=0
    json=$(bao kv get -format=json -mount="$mount" "$path" 2>/dev/null) || rc=$?
    if [[ $rc -eq 0 || $rc -eq 2 ]]; then
        printf '%s\n' "$json"
        return 0
    fi

    log_notice "Waiting for secret \"$mount/$path\"... ($attempt/$max_retries)"
    sleep "$interval"
  done

  log_error "Could not find secret ($mount/$path)."
  return 1
}
