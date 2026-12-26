#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$DIR/common.sh"

SRC="$DIR/erhai-panel-power.sh"

require_root "$@"

if [[ -f "$DIR/backup/SHA256SUMS" ]]; then
    (cd "$DIR/backup" && sha256sum -c SHA256SUMS)
fi

bash -n "$SRC"

echo "Disclaimer: apply.sh overrides /usr/local/sbin/erhai-panel-power.sh."
echo "Back up your device yourself first. Script snapshots can fail or be incomplete."
echo "Any data loss, broken boot, or device damage is not the developer's responsibility."
echo ""

TS="$(date +%Y%m%d-%H%M%S)"
SYSBACKUP="/var/backups/erhai-panel-lock-$TS"
echo "Backing up current panel script and display.conf to $SYSBACKUP"
backup_current_state "$SYSBACKUP"

install -m 0755 -o root -g root "$SRC" "$PANEL_TARGET"
ensure_lock_param

echo ""
echo "Overrode $PANEL_TARGET"
echo "POWER_BUTTON_LOCK is set in $CONF_PATH (default 1)."
echo "Backup saved at: $SYSBACKUP"
echo "Remove with: sudo $DIR/uninstall.sh"
