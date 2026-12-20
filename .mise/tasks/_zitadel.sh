#!/usr/bin/env bash
#MISE hide=true

# shellcheck source=.mise/tasks/_lib.sh
source "$MISE_PROJECT_ROOT/.mise/tasks/_lib.sh"

# Export `ZITADEL_ADDR` and `ZITADEL_TOKEN` to use `zitadel_` functions
# Usage: zitadel_login <domain_name>
zitadel_login() {
  local domain_name=$1
  local app_info app_cluster app_namespace secret
  app_info=$(get_application zitadel "$domain_name")
  app_cluster=$(jaq -r .cluster <<< "$app_info")
  app_namespace=$(jaq -r .namespace <<< "$app_info")
  secret=$(jaq -r .token_secret <<< "$app_info")

  ZITADEL_ADDR=https://$(jaq -r .host <<< "$app_info")
  ZITADEL_TOKEN=$(kubectl --context="$app_cluster" get secret -n "$app_namespace" \
    "$secret" -o jsonpath='{.data.pat}' | base64 -d) || {
    log_error "Failed to retrieve \"$secret\" or secret is empty."
    exit 1
  }

  declare -rx ZITADEL_ADDR ZITADEL_TOKEN
}

# Perform an request to Zitadel API
# Usage: zitadel_api <method> <path> [body] [extra_header]
# Output variables: `HTTP_CODE` for HTTP code
zitadel_api() {
  local method="$1"
  local path="$2"
  local body="${3:-}"
  local extra_header="${4:-}"

  local args=(
    -sSk --connect-timeout 5 --max-time 10
    -w "\n%{http_code}"
    -X "${method}" "${ZITADEL_ADDR}${path}"
    -H "Authorization: Bearer ${ZITADEL_TOKEN}"
    -H "Connect-Protocol-Version: 1"
    -H "Content-Type: application/json"
  )
  [ -n "$extra_header" ] && args+=(-H "$extra_header")
  [ -n "$body" ] && args+=(-d "$body")

  local response
  if ! response=$(curl "${args[@]}" 2>&1); then
    log_error "Network error on $method $path: $response"
    return 1
  fi
  local http_code="${response##*$'\n'}"
  local resp_body="${response%$'\n'*}"

  # Special case if HTTP 400 with "No changes"
  if [ "$http_code" -eq 400 ] && jaq -e '(.message | ascii_downcase | contains("no changes"))' <<< "$resp_body" >/dev/null 2>&1; then
    printf '%s' "$resp_body"
    return 0
  fi

  local expected="${EXPECTED_CODES:-200}"
  if [[ ! " $expected " =~ $http_code ]]; then
    # Extract .message if exist, otherwise return classic body
    local api_msg
    api_msg=$(jaq -r '.message // empty' <<< "$resp_body" 2>/dev/null || true)
    log_error "Failed $method $path (HTTP $http_code): ${api_msg:-$resp_body}"
    return 1
  fi

  printf '%s' "$resp_body"
}

# Retrieve project ID from its name
# Usage: zitadel_get_project_id <project_name>
zitadel_get_project_id() {
  local project_name="$1"
  zitadel_api POST /zitadel.project.v2.ProjectService/ListProjects '{
    "pagination": { "limit": 1 },
    "filters": [{
      "projectNameFilter": {
        "projectName": "'"$project_name"'",
        "method": "TEXT_FILTER_METHOD_EQUALS"
      }
    }]
  }' | jaq -r '.projects[0].projectId // empty'
}

# Create zitadel user.
# Usage: zitadel_create_user <username> <given_name> <family_name> <email> <password>
# Output: This return ID when is created and empty string when is already exist
zitadel_create_user() {
  local username=$1
  local given_name=$2
  local family_name=$3
  local email=$4
  local password=$5

  EXPECTED_CODES="200 409" zitadel_api POST /v2/users/human '{
    "username": "'"$username"'",
    "profile": {
      "givenName": "'"$given_name"'",
      "familyName": "'"$family_name"'"
    },
    "email": {
      "email": "'"$email"'",
      "isVerified": true
    },
    "password": {
      "password": "'"$password"'"
    }
  }' | jaq -r '.userId // empty'
}
