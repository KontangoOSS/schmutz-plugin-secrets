#!/usr/bin/env bash
# =============================================================================
# secrets-vaultwarden.sh — Vaultwarden/Bitwarden backend
# =============================================================================
# Fetches secrets from Vaultwarden using the Bitwarden CLI.
#
# Required settings:
#   PRIVATE_KEY  — Master password for the vault
#   PROVIDER_URL — Vaultwarden host (e.g. http://vaultwarden.example.com:8080)
#
# Optional settings:
#   APP          — Collection name to filter (e.g. "apps/myapp")
#   BW_EMAIL     — Vault login email (defaults to admin@example.com)
# =============================================================================

_fetch_vaultwarden() {
  local host="${PLUGIN_PROVIDER_URL}"
  local password="${PLUGIN_PRIVATE_KEY}"
  local email="${PLUGIN_BW_EMAIL:-admin@example.com}"
  local collection="${PLUGIN_APP:-}"

  if [[ -z "$host" ]]; then
    log_fatal "Vaultwarden: provider_url is required"
  fi

  # Ensure bw CLI is available
  if ! command -v bw &>/dev/null; then
    log_info "Vaultwarden: installing Bitwarden CLI..."
    npm install -g @bitwarden/cli@2024.6.0 >/dev/null 2>&1
  fi

  # Authenticate
  bw config server "${host}" 2>/dev/null
  local session
  session=$(bw login "${email}" "${password}" --raw --nointeraction 2>/dev/null) || true
  if [[ -z "${session:-}" ]]; then
    session=$(bw unlock "${password}" --raw --nointeraction 2>/dev/null) || true
  fi
  if [[ -z "${session:-}" ]]; then
    log_fatal "Vaultwarden: authentication failed"
  fi

  export BW_SESSION="${session}"
  bw sync >/dev/null 2>&1

  local items

  if [[ -n "$collection" ]]; then
    # Fetch from specific collection
    local org_id
    org_id=$(bw list organizations | jq -r '.[0].id')
    local col_id
    col_id=$(bw list org-collections --organizationid "${org_id}" \
      | jq -r --arg name "$collection" \
        '.[] | select(.name | ascii_downcase == ($name | ascii_downcase)) | .id')

    if [[ -z "$col_id" || "$col_id" == "null" ]]; then
      log_warn "Vaultwarden: collection '${collection}' not found"
      bw logout >/dev/null 2>&1 || true
      return 0
    fi

    items=$(bw list items --collectionid "${col_id}" 2>/dev/null)
  else
    items=$(bw list items 2>/dev/null)
  fi

  bw logout >/dev/null 2>&1 || true

  if [[ -z "$items" || "$items" == "[]" ]]; then
    log_warn "Vaultwarden: no items found"
    return 0
  fi

  # Parse custom fields into _FETCHED_SECRETS
  local count=0
  while IFS='=' read -r key value; do
    [[ -z "$key" ]] && continue
    _FETCHED_SECRETS["$key"]="$value"
    count=$((count + 1))
  done < <(echo "$items" | jq -r '
    .[] | select(.fields != null) | .fields[] |
    select(.name != null and .value != null) |
    "\(.name)=\(.value)"' 2>/dev/null)

  # Also parse secure notes that contain KEY=VALUE lines
  while IFS='=' read -r key value; do
    [[ -z "$key" || "$key" =~ ^# ]] && continue
    _FETCHED_SECRETS["$key"]="$value"
    count=$((count + 1))
  done < <(echo "$items" | jq -r '.[] | select(.type == 2) | .notes // empty' \
    | grep -E '^[A-Za-z_][A-Za-z0-9_]*=.' 2>/dev/null || true)

  log_info "Vaultwarden: loaded ${count} secret(s)"
}
