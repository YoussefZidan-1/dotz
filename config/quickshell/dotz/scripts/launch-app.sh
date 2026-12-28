#!/usr/bin/env bash
# Launch a desktop app, terminal command, or URL inside an isolated systemd user
# transient .scope (app.slice) so:
#   1. Restarting dotz.service (SUPER+SHIFT+R) or a shell crash NEVER kills user apps.
#   2. Wrapper/forking launchers (e.g. zeditor, code, steam, flatpak) can exit right
#      after spawning their GUI process without systemd killing the child cgroup!
# Falls back cleanly on non-systemd environments.
set -u

UNIT_HINT="app"
WORKDIR=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --hint)
      [ "$#" -ge 2 ] || break
      UNIT_HINT="$2"
      shift 2
      ;;
    --cwd)
      [ "$#" -ge 2 ] || break
      WORKDIR="$2"
      shift 2
      ;;
    --)
      shift
      break
      ;;
    *)
      break
      ;;
  esac
done

[ "$#" -gt 0 ] || exit 1

if command -v systemd-run >/dev/null 2>&1 && [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
  safe="$(printf '%s' "$UNIT_HINT" | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9-' | cut -c1-36)"
  [ -n "$safe" ] || safe="app"
  ts="$(date +%s%N 2>/dev/null | cut -c1-13)"
  unit="app-dotz-${safe}-$$-${ts:-0}"
  args=(--user --scope --collect --quiet --slice=app.slice "--unit=$unit")
  if [ -n "$WORKDIR" ] && [ -d "$WORKDIR" ]; then
    cd "$WORKDIR" || true
  fi
  exec systemd-run "${args[@]}" -- "$@"
fi

if [ -n "$WORKDIR" ] && [ -d "$WORKDIR" ]; then
  cd "$WORKDIR" || true
fi
exec "$@"
