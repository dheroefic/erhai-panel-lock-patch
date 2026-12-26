#!/usr/bin/env bash
# Shared helpers for apply.sh / uninstall.sh

PANEL_TARGET="/usr/local/sbin/erhai-panel-power.sh"
CONF_PATH="/etc/erhai/display.conf"
BACKUP_GLOB="/var/backups/erhai-panel-lock-*"

require_root() {
    if [[ "$(id -u)" -ne 0 ]]; then
        echo "Run with sudo: sudo $0 $*" >&2
        exit 1
    fi
}

oldest_backup_dir() {
    ls -1dt $BACKUP_GLOB 2>/dev/null | tail -n 1 || true
}

backup_current_state() {
    local dest="$1"
    mkdir -p "$dest"

    if [[ -f "$PANEL_TARGET" ]]; then
        cp -p "$PANEL_TARGET" "$dest/erhai-panel-power.sh.orig"
    else
        echo "Current panel script is missing: $PANEL_TARGET" >&2
        return 1
    fi

    if [[ -f "$CONF_PATH" ]]; then
        cp -p "$CONF_PATH" "$dest/display.conf.orig"
        echo "CONF_PRESENT=1" > "$dest/MANIFEST"
    else
        echo "CONF_PRESENT=0" > "$dest/MANIFEST"
    fi
    echo "CREATED=$(date -Iseconds)" >> "$dest/MANIFEST"

    (cd "$dest" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum) > "$dest/SHA256SUMS"
}

ensure_lock_param() {
    mkdir -p "$(dirname "$CONF_PATH")"
    if [[ ! -f "$CONF_PATH" ]]; then
        cat > "$CONF_PATH" <<'EOF'
# Power-button lock. 1 = lock on blank/wake, 0 = old unlocked toggle.
POWER_BUTTON_LOCK=1
EOF
        chmod 0644 "$CONF_PATH"
        return 0
    fi
    if grep -qE '^[[:space:]]*POWER_BUTTON_LOCK=' "$CONF_PATH"; then
        return 0
    fi
    printf '\n# Power-button lock. 1 = lock on blank/wake, 0 = old unlocked toggle.\nPOWER_BUTTON_LOCK=1\n' >> "$CONF_PATH"
}

restore_panel_from() {
    local src="$1"
    if [[ -f "$src/erhai-panel-power.sh.orig" ]]; then
        install -m 0755 -o root -g root "$src/erhai-panel-power.sh.orig" "$PANEL_TARGET"
    elif [[ -f "$src" && "$src" == *.orig ]]; then
        install -m 0755 -o root -g root "$src" "$PANEL_TARGET"
    else
        echo "Backup is missing erhai-panel-power.sh.orig: $src" >&2
        return 1
    fi
}

restore_conf_from() {
    local src="$1"
    if [[ -f "$src/MANIFEST" ]] && grep -qx 'CONF_PRESENT=0' "$src/MANIFEST"; then
        if [[ -f "$CONF_PATH" ]]; then
            # Drop only the key this package added when no conf existed before.
            if grep -qE '^[[:space:]]*POWER_BUTTON_LOCK=' "$CONF_PATH" &&
               [[ "$(grep -cve '^[[:space:]]*$' -e '^[[:space:]]*#' "$CONF_PATH")" -eq 1 ]]; then
                rm -f "$CONF_PATH"
            else
                sed -i '/^[[:space:]]*POWER_BUTTON_LOCK=/d' "$CONF_PATH"
            fi
        fi
        return 0
    fi
    if [[ -f "$src/display.conf.orig" ]]; then
        install -m 0644 -o root -g root "$src/display.conf.orig" "$CONF_PATH"
    fi
}
