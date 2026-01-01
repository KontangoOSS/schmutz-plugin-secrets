#!/usr/bin/env bash
# =============================================================================
# secrets-bao.sh — OpenBao (Vault-compatible) Secrets Manager backend
# =============================================================================
# Fetches secrets from OpenBao KV v2 via HTTP API.
#
# Required settings:
#   PRIVATE_KEY  — Bao token
#   PROVIDER_URL — Bao address (e.g. https://bao.kontango.io)
#   PATH         — KV path (e.g. secret/apps/ticketarr/prod)
# =============================================================================

_fetch_bao() {
  local addr="${PLUGIN_PROVIDER_URL}"
  local token="${PLUGIN_PRIVATE_KEY}"
  local path="${PLUGIN_PATH:-secret/data/}"
  local namespace="${PLUGIN_NAMESPACE:-}"
  local skip_tls=""

  [[ -z "$addr" ]] && log_fatal "Bao: provider_url is required"
  [[ "${PLUGIN_SKIP_VERIFY}" == "true" ]] && skip_tls="-k"

  # Normalize path: ensure it uses the KV v2 /data/ path
  # If user passes "secret/apps/foo" → "secret/data/apps/foo"
  if [[ "$path" == secret/* && "$path" != secret/data/* ]]; then
    path="secret/data/${path#secret/}"
  fi

  # Namespace header (OpenBao/Vault Enterprise). Required when secrets live in
  # a non-root namespace — without it the API returns 404 on every path.
  local ns_header=()
  [[ -n "$namespace" ]] && ns_header=(-H "X-Vault-Namespace: ${namespace}")

  log_debug "Bao: addr=${addr} path=${path} namespace=${namespace:-<root>}"

  # Fetch secrets
  local response http_code body
  response=$(curl -s ${skip_tls} \
    -H "X-Vault-Token: ${token}" \
    "${ns_header[@]}" \
    "${addr}/v1/${path}" \
    -w '\n%{http_code}' 2>&1)

  http_code=$(echo "$response" | tail -1)
  body=$(echo "$response" | sed '$d')

  if [[ ! "$http_code" =~ ^2 ]]; then
    if [[ "$http_code" == "404" ]]; then
      log_warn "Bao: no secrets at path '${path}' (404)"
      return 0
    fi
    log_fatal "Bao: failed to read '${path}' (HTTP ${http_code})"
  fi

  # KV v2 response: .data.data contains the actual key-value pairs
  local secrets_json
  secrets_json=$(echo "$body" | jq -r '.data.data // empty')

  if [[ -z "$secrets_json" || "$secrets_json" == "null" ]]; then
    log_warn "Bao: no data at path '${path}'"
    return 0
  fi

  # Parse into _FETCHED_SECRETS associative array
  local count=0
  while IFS='=' read -r key value; do
    [[ -z "$key" ]] && continue
    _FETCHED_SECRETS["$key"]="$value"
    count=$((count + 1))
  done < <(echo "$secrets_json" | jq -r 'to_entries[] | "\(.key)=\(.value)"')

  log_info "Bao: loaded ${count} secret(s) from ${path}"
}
