# shellcheck shell=bash
set -euo pipefail

# shellcheck disable=SC2016 # sessionizer sends exactly this string
inventory_command='"$HOME/bin/sessionizer" --inventory'

case ${SSH_ORIGINAL_COMMAND:-} in
deploy-trigger) exec deploy-trigger ;;
"$inventory_command") exec "$DEPLOY_GATE_SESSIONIZER" --inventory ;;
health-report)
  if [ -x "$DEPLOY_GATE_HEALTH_REPORT" ]; then
    exec "$DEPLOY_GATE_HEALTH_REPORT"
  fi
  echo "deploy-gate: not allowed: health-report is not installed here" >&2
  exit 1
  ;;
*)
  echo "deploy-gate: not allowed: ${SSH_ORIGINAL_COMMAND:-interactive login}" >&2
  exit 1
  ;;
esac
