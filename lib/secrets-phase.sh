#!/usr/bin/env bash
# =============================================================================
# secrets-phase.sh — Phase Secrets Manager backend
# =============================================================================
# Fetches secrets from Phase via HTTP API.
#
# Required settings:
#   PRIVATE_KEY  — Phase service token (pss_user:v1:...)
#   PROVIDER_URL — Phase host (defaults to https://console.phase.dev)
#   APP          — Phase app name (defaults to "master")
#   ENV          — Phase environment (defaults to "Production")
#   PATH         — Secret path prefix (defaults to "/")
# =============================================================================

_fetch_phase() {
  local host="${PLUGIN_PROVIDER_URL:-https://console.phase.dev}"
  local token="${PLUGIN_PRIVATE_KEY}"
  local app="${PLUGIN_APP:-master}"
  local env="${PLUGIN_ENV:-Production}"
  local path="${PLUGIN_PATH:-/}"
  local skip_tls=""

  [[ "${PLUGIN_SKIP_VERIFY}" == "true" ]] && skip_tls="-k"

  log_debug "Phase: host=${host} app=${app} env=${env} path=${path}"

  # Resolve app ID
  local app_id
  app_id=$(curl -sf ${skip_tls} \
    -H "Authorization: Bearer ${token}" \
    "${host}/service/public/v1/apps/" \
    | jq -r --arg name "$app" \
      '.[] | select(.name | ascii_downcase == ($name | ascii_downcase)) | .id' \
    | head -1)

  if [[ -z "$app_id" || "$app_id" == "null" ]]; then
    log_fatal "Phase: could not resolve app '${app}'"
  fi
  log_debug "Phase: app_id=${app_id}"

  # Fetch secrets at path
  local secrets_json
  secrets_json=$(curl -sf ${skip_tls} \
    -H "Authorization: Bearer ${token}" \
    "${host}/service/public/v1/secrets/?app_id=${app_id}&env=${env}&path=${path}")

  if [[ -z "$secrets_json" || "$secrets_json" == "[]" ]]; then
    log_warn "Phase: no secrets found at path ${path}"
    return 0
  fi

  # Parse into _FETCHED_SECRETS associative array
  local count=0
  while IFS='=' read -r key value; do
    [[ -z "$key" ]] && continue
    _FETCHED_SECRETS["$key"]="$value"
    count=$((count + 1))
  done < <(echo "$secrets_json" | jq -r '.[] | "\(.key)=\(.value)"')

  log_info "Phase: loaded ${count} secret(s) from ${path}"
}
