#!/usr/bin/env bash
# =============================================================================
# test.sh — Run the secrets plugin locally for testing
# =============================================================================
# Usage:
#   ./test.sh action=fetch provider=phase private_key="pss_user:v1:..." \
#     objects="DB_PASSWORD,JWT_SECRET" app=master path=/ticketarr/
#
#   ./test.sh action=fetch provider=env private_key=unused \
#     objects="HOME,USER,SHELL"
#
#   ./test.sh action=list provider=phase private_key="pss_user:v1:..." \
#     app=master path=/ticketarr/
# =============================================================================

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Parse key=value args into PLUGIN_ env vars
for arg in "$@"; do
  key="${arg%%=*}"
  val="${arg#*=}"
  export "PLUGIN_${key^^}=${val}"
done

# Defaults for local testing
export PLUGIN_DEBUG="${PLUGIN_DEBUG:-true}"

echo "=== Secrets Plugin Test Run ==="
echo "Settings:"
env | grep '^PLUGIN_' | grep -v 'PRIVATE_KEY' | sort | sed 's/^/  /'
echo "  PLUGIN_PRIVATE_KEY=<redacted>"
echo ""

exec bash "${SCRIPT_DIR}/plugin.sh"
