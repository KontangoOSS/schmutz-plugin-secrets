#!/usr/bin/env bash
# =============================================================================
# secrets — Woodpecker CI Plugin
# =============================================================================
# Declarative secret retrieval from multiple backends. Provide a manifest of
# the secrets you need and your credentials — get back standard key=value
# pairs regardless of the underlying provider.
#
# Supported providers: phase, vaultwarden, env (passthrough)
# =============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/lib/plugin-core.sh"
source "${SCRIPT_DIR}/lib/secrets-phase.sh"
source "${SCRIPT_DIR}/lib/secrets-vaultwarden.sh"
source "${SCRIPT_DIR}/lib/secrets-env.sh"
source "${SCRIPT_DIR}/lib/secrets-bao.sh"

# ── Plugin metadata ──────────────────────────────────────────────────────
# shellcheck disable=SC2034  # read by the core (show_version)
PLUGIN_NAME="secrets"
# shellcheck disable=SC2034
PLUGIN_VERSION="1.0.0"

# ── Settings schema ──────────────────────────────────────────────────────
settings_schema() {
  require_setting "ACTION"       "The action to perform"
  require_setting "PROVIDER"     "Secret backend: phase, vaultwarden, env"
  require_setting "PRIVATE_KEY"  "Authentication key/token for the provider"
  require_setting "OBJECTS"      "Comma-separated list of secret keys to retrieve"
  optional_setting "PROVIDER_URL" ""
  optional_setting "NAMESPACE"    ""
  optional_setting "APP"          ""
  optional_setting "ENV"          "Production"
  optional_setting "PATH"         "/"
  optional_setting "OUTPUT_FILE"  ".secrets.env"
  optional_setting "FORMAT"       "env"
  optional_setting "SKIP_VERIFY"  "false"
  optional_setting "DEBUG"        "false"
  optional_setting "FAIL_ON_MISSING" "true"
}

# ── Provider dispatch ────────────────────────────────────────────────────
_resolve_provider() {
  case "${PLUGIN_PROVIDER}" in
    phase)       _fetch_phase ;;
    vaultwarden) _fetch_vaultwarden ;;
    env)         _fetch_env ;;
    bao|openbao) _fetch_bao ;;
    *)           log_fatal "Unknown provider '${PLUGIN_PROVIDER}'. Supported: phase, vaultwarden, bao, env" ;;
  esac
}

# ── Actions ──────────────────────────────────────────────────────────────

action_fetch() {
  log_info "Provider: ${PLUGIN_PROVIDER}"
  log_info "Objects:  ${PLUGIN_OBJECTS}"

  # Parse requested objects into an array
  IFS=',' read -ra _REQUESTED_KEYS <<< "${PLUGIN_OBJECTS}"
  for i in "${!_REQUESTED_KEYS[@]}"; do
    _REQUESTED_KEYS[$i]=$(echo "${_REQUESTED_KEYS[$i]}" | xargs)
  done

  log_info "Requesting ${#_REQUESTED_KEYS[@]} secret(s)"

  # Fetch all available secrets from provider into associative array
  declare -A _FETCHED_SECRETS
  _resolve_provider

  # Write requested secrets to output
  local out="${PLUGIN_OUTPUT_FILE}"
  local found=0 missing=0

  echo "# secrets-plugin v${PLUGIN_VERSION} — $(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$out"

  for key in "${_REQUESTED_KEYS[@]}"; do
    if [[ -v "_FETCHED_SECRETS[$key]" ]]; then
      echo "${key}=${_FETCHED_SECRETS[$key]}" >> "$out"
      found=$((found + 1))
      log_debug "Found: ${key}"
    else
      missing=$((missing + 1))
      log_warn "Missing: ${key}"
    fi
  done

  chmod 600 "$out"

  log_info "Result: ${found} found, ${missing} missing → ${out}"
  output_var "SECRETS_FOUND" "$found"
  output_var "SECRETS_MISSING" "$missing"
  output_var "SECRETS_FILE" "$out"

  if [[ $missing -gt 0 && "${PLUGIN_FAIL_ON_MISSING}" == "true" ]]; then
    log_fatal "Missing ${missing} required secret(s)"
  fi
}

action_list() {
  log_info "Provider: ${PLUGIN_PROVIDER}"
  log_info "Listing available secrets (keys only)"

  declare -A _FETCHED_SECRETS
  _resolve_provider

  local count=0
  for key in "${!_FETCHED_SECRETS[@]}"; do
    echo "  ${key}"
    count=$((count + 1))
  done

  log_info "Available: ${count} secret(s)"
  output_var "SECRETS_AVAILABLE" "$count"
}

action_validate() {
  log_info "Provider: ${PLUGIN_PROVIDER}"
  log_info "Validating requested secrets exist"

  IFS=',' read -ra _REQUESTED_KEYS <<< "${PLUGIN_OBJECTS}"
  for i in "${!_REQUESTED_KEYS[@]}"; do
    _REQUESTED_KEYS[$i]=$(echo "${_REQUESTED_KEYS[$i]}" | xargs)
  done

  declare -A _FETCHED_SECRETS
  _resolve_provider

  local ok=0 fail=0
  for key in "${_REQUESTED_KEYS[@]}"; do
    if [[ -v "_FETCHED_SECRETS[$key]" ]]; then
      log_info "  PASS: ${key}"
      ok=$((ok + 1))
    else
      log_error "  FAIL: ${key}"
      fail=$((fail + 1))
    fi
  done

  log_info "Validation: ${ok} pass, ${fail} fail"
  output_var "VALIDATE_PASS" "$ok"
  output_var "VALIDATE_FAIL" "$fail"

  [[ $fail -gt 0 ]] && exit $EXIT_SETTINGS
}

# ── Run ──────────────────────────────────────────────────────────────────
plugin_run "$@"
