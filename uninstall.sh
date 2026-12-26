#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$DIR/common.sh"

require_root "$@"

FACTORY="$DIR/backup"
SRC=""
if [[ -f "$FACTORY/erhai-panel-power.sh.orig" ]]; then
    SRC="$FACTORY"
    if [[ -f "$FACTORY/SHA256SUMS" ]]; then
        (cd "$FACTORY" && sha256sum -c SHA256SUMS)
    fi
else
    SRC="$(oldest_backup_dir)"
fi

if [[ -z "${SRC:-}" ]]; then
    echo "Could not find the original erhai-panel-power.sh backup to restore." >&2
    exit 1
fi

echo "Restoring the original panel script from: $SRC"
if [[ "$SRC" == "$FACTORY" ]]; then
    restore_panel_from "$FACTORY/erhai-panel-power.sh.orig"
else
    restore_panel_from "$SRC"
fi

CONFSRC="$(oldest_backup_dir)"
if [[ -n "${CONFSRC:-}" ]]; then
    restore_conf_from "$CONFSRC"
fi

echo ""
echo "Restored $PANEL_TARGET"
echo "Timestamped apply backups remain in /var/backups/erhai-panel-lock-*."
