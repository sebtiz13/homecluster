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
