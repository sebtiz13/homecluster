#!/usr/bin/env bash
#MISE hide=true
#MISE raw=true
APPLICATIONS_FILE="$MISE_PROJECT_ROOT/.mise/assets/applications.yaml"

jaq -r '.applications | to_entries[] | .key' "$APPLICATIONS_FILE"
