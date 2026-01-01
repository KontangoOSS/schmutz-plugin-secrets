#!/usr/bin/env bash
# =============================================================================
# secrets-env.sh — Environment variable passthrough backend
# =============================================================================
# Reads secrets from the current environment. Useful for local dev, testing,
# or when secrets are already injected by Woodpecker's from_secret mechanism.
#
# The PRIVATE_KEY setting is not used for this provider but is still required
# by the plugin schema (pass any non-empty value).
# =============================================================================

_fetch_env() {
  log_debug "Env: scanning environment for requested keys"

  local count=0
  # Grab all env vars and load them as available secrets
  while IFS='=' read -r key value; do
    [[ -z "$key" || "$key" =~ ^PLUGIN_ ]] && continue
    _FETCHED_SECRETS["$key"]="$value"
    count=$((count + 1))
  done < <(env | grep -E '^[A-Za-z_][A-Za-z0-9_]*=')

  log_info "Env: loaded ${count} variable(s) from environment"
}
