# Shared setup, sourced by every script. Reads gollum.conf and works out the
# list of enabled services. Must stay bash 3.2 compatible (macOS /bin/bash).

GOLLUM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# The user the services run as, and their home directory. Under sudo this is
# the invoking user, not root.
RUN_USER="${SUDO_USER:-$(id -un)}"
RUN_GROUP="$(id -gn "$RUN_USER")"
RUN_HOME="$(dscl . -read "/Users/$RUN_USER" NFSHomeDirectory 2>/dev/null | awk '{print $2}')"
RUN_HOME="${RUN_HOME:-$HOME}"

CONF="$GOLLUM_DIR/gollum.conf"
if [ ! -f "$CONF" ]; then
  echo "Missing $CONF. Copy gollum.conf.example to gollum.conf and edit it." >&2
  exit 1
fi

# Source the config with $HOME pointing at the service user's home.
_saved_home="$HOME"
HOME="$RUN_HOME"
# shellcheck source=/dev/null
source "$CONF"
HOME="$_saved_home"
unset _saved_home

: "${LABEL_PREFIX:=local.gollum}"
: "${BIND_HOST:=127.0.0.1}"
: "${LOG_DIR:=$RUN_HOME/Library/Logs/gollum}"
: "${PRIVATE_NAME:=private}"
: "${PRIVATE_ROOT:=/}"
: "${PUBLIC_NAME:=public}"
: "${PUBLIC_ROOT:=public}"
: "${AUTH:=none}"
: "${AUTH_NAME:=oauth2-proxy}"
: "${AUTH_PORT:=4180}"
: "${NGINX_SERVERS_DIR:=/opt/homebrew/etc/nginx/servers}"
: "${NGINX_PID:=/opt/homebrew/var/run/nginx.pid}"
: "${CERT_DIR:=/etc/letsencrypt/live}"

case "$AUTH" in
  github|none) ;;
  *) echo "gollum.conf: AUTH must be 'github' or 'none' (got '$AUTH')" >&2; exit 1 ;;
esac
if [ -z "$WIKI_PATH" ]; then
  echo "gollum.conf: WIKI_PATH is not set" >&2
  exit 1
fi

# Enabled services, as "name|port|kind" (kind: private, auth, public).
SERVICES=()
[ -n "$PRIVATE_PORT" ] && SERVICES+=("$PRIVATE_NAME|$PRIVATE_PORT|private")
[ -n "$PRIVATE_PORT" ] && [ "$AUTH" = github ] && SERVICES+=("$AUTH_NAME|$AUTH_PORT|auth")
[ -n "$PUBLIC_PORT" ] && SERVICES+=("$PUBLIC_NAME|$PUBLIC_PORT|public")

label_for() { echo "$LABEL_PREFIX.$1"; }
plist_for() { echo "/Library/LaunchDaemons/$(label_for "$1").plist"; }
stdout_log() { echo "$LOG_DIR/$1.stdout.log"; }
stderr_log() { echo "$LOG_DIR/$1.stderr.log"; }

service_names() {
  local entry names=()
  for entry in "${SERVICES[@]}"; do names+=("${entry%%|*}"); done
  echo "${names[*]}"
}

# find_service NAME: sets SVC_NAME, SVC_PORT, SVC_KIND; returns 1 if not enabled.
find_service() {
  local entry
  for entry in "${SERVICES[@]}"; do
    IFS='|' read -r SVC_NAME SVC_PORT SVC_KIND <<< "$entry"
    [ "$SVC_NAME" = "$1" ] && return 0
  done
  return 1
}

# Run the given function once per selected service: all of them with no
# argument, or just the named one.
for_services() {
  local fn=$1 only=$2 entry name port kind
  if [ -n "$only" ] && ! find_service "$only"; then
    echo "Unknown or disabled service: $only (enabled: $(service_names))" >&2
    exit 1
  fi
  for entry in "${SERVICES[@]}"; do
    IFS='|' read -r name port kind <<< "$entry"
    [ -z "$only" ] || [ "$only" = "$name" ] || continue
    "$fn" "$name" "$port" "$kind"
  done
}

require_root() {
  if [ "$(id -u)" -ne 0 ]; then
    echo "Run with sudo: sudo $0 $*" >&2
    exit 1
  fi
}
