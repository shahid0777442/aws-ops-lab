#!/usr/bin/env bash
# healthcheck.sh - service, HTTP and disk health check
# Usage: ./healthcheck.sh [-u URL] [-s SERVICE] [-d DISK_PCT] [-r] [-h]
#   -u  health URL         (default http://localhost/health.html)
#   -s  systemd service    (default nginx)
#   -d  disk threshold %   (default 80)
#   -r  restart the service if it is down
# Exit codes: 0 = OK, 1 = WARNING, 2 = CRITICAL
set -uo pipefail

URL="http://localhost/health.html"; SERVICE="nginx"; DISK_MAX=80; RESTART=false
LOG="/var/log/healthcheck.log"

while getopts "u:s:d:rh" opt; do
  case $opt in
    u) URL=$OPTARG ;;
    s) SERVICE=$OPTARG ;;
    d) DISK_MAX=$OPTARG ;;
    r) RESTART=true ;;
    h|*) sed -n '2,10p' "$0"; exit 0 ;;
  esac
done

log() {
  local line; line="$(date -u +%FT%TZ) [$1] $2"
  echo "$line"
  echo "$line" >> "$LOG" 2>/dev/null || true
}
status=0
bump() { (( status < $1 )) && status=$1; }

command -v curl >/dev/null || { log ERROR "curl not installed"; exit 2; }
[[ "$DISK_MAX" =~ ^[0-9]+$ ]] || { log ERROR "invalid disk threshold: $DISK_MAX"; exit 2; }

# 1. Service check
if systemctl is-active --quiet "$SERVICE"; then
  log INFO "service $SERVICE is active"
else
  log ERROR "service $SERVICE is NOT active"
  bump 2
  if $RESTART; then
    log INFO "attempting restart of $SERVICE"
    if systemctl restart "$SERVICE" && sleep 2 && systemctl is-active --quiet "$SERVICE"; then
      log INFO "restart successful"; status=1
    else
      log ERROR "restart FAILED - check: journalctl -u $SERVICE -n 50"
    fi
  fi
fi

# 2. HTTP check
code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$URL") || code="000"
if [[ "$code" == "200" ]]; then
  log INFO "HTTP $code from $URL"
else
  log ERROR "HTTP check failed: got $code from $URL"
  bump 2
fi

# 3. Disk check
used=$(df --output=pcent / | tail -1 | tr -dc '0-9')
if [[ -z "$used" ]]; then
  log ERROR "could not read disk usage"; bump 2
elif (( used >= DISK_MAX )); then
  log WARN "disk usage ${used}% >= ${DISK_MAX}%"; bump 1
else
  log INFO "disk usage ${used}% (limit ${DISK_MAX}%)"
fi

exit $status
