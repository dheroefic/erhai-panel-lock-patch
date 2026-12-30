# erhai-panel-lock-patch

Patch for the OnePlus Pad 3 (`erhai`) power-button panel script so a short press can blank the screen and wake onto the lock screen.

This package overrides `/usr/local/sbin/erhai-panel-power.sh` and adds `POWER_BUTTON_LOCK` to `/etc/erhai/display.conf`.

> **Disclaimer:** `apply.sh` **overrides** the current `/usr/local/sbin/erhai-panel-power.sh`. Back up your device yourself before running `apply.sh` or `uninstall.sh`. These scripts try to snapshot the current panel script and `display.conf`, but that backup can fail or be incomplete. Any data loss, broken boot, broken power-button blank/wake, or device damage is **not the developer's responsibility**.

## Why this is a patch

The stock panel script already blanks and wakes the display. It does not keep the session locked.

Audit of the live pad found two separate problems:

1. **Wake ignored the lock screen.** A short press turned the panel off. The next press turned it back on, but GNOME `ScreenSaver.SetActive(false)` deactivates the screen shield and clears the lock. Wake therefore returned to the unlocked desktop. `lock-enabled` was also `false`, so a blank did not lock by itself.

2. **A first lock attempt made blank and wake slow.** Calling `ScreenSaver.Lock()` after every press looked correct, but GNOME `Lock()` does not return when the lock is requested. It returns only after `lock-screen-shown`. If the lock screen is already up, that signal is not emitted again, and the call sits until the script's 10 s timeout.

Live logs on this pad, with DP-1 connected, showed:

- Before any lock change, the backlight-only path finished in about 30–40 ms.
- After the first lock change, every wake restored the backlight quickly, then waited **10.1 s** on `Lock()`.
- Off `Lock()` usually returned in about 0.6–1.0 s, and sometimes also hit the 10 s timeout.
- The power-button watcher runs the panel script inline, so during those 10 s the power key was blocked. The journal logged `panel path blocked 10.1s`, then replayed queued presses as more toggles.

This repository is a **patch** of that panel script. It keeps the original blank/wake order and adds only the lock behavior, with the hang removed:

- Lock on a power-button blank
- Keep that lock across wake
- Skip `Lock()` when `LockedHint` is already `yes`
- On the internal-panel path, lock before `SetActive true`, and re-lock while the lamp is still dark after `SetActive false`
- After `SetActive false`, wait until `LockedHint` actually clears and stays clear before calling `Lock()` again. `SetActive false` returns before the unlock finishes; skipping `Lock()` in that window left wake on the unlocked desktop. A late GNOME unlock finish can also clear a lock that was just restored, so wake re-locks if that happens
- Wait at most 3 s for `Lock()`, never the old 10 s stall
- After wake `Lock()`, GNOME emits `ActiveChanged(true)` and gsd-power blanks DSI while the backlight stays lit. Wake then unblanks that lock screen without unlocking, so the panel stays on the lock screen
- If DSI is still down, or `/run/erhai-panel.wake` is set, the next press wakes the lock screen instead of blanking the half-on panel
- If a USB-C DP display is connected, skip session `Lock()`. The original DP fallback only blanks the internal panel lamp and leaves the external screen unlocked and rendering. Locking the session would lock that second screen too
- Suppress `toggle`, `wake` and `reassert` while logind is preparing to sleep or the suspend/display-restore units are active, so power presses and compositor reasserts cannot race those transitions. Explicit `on`/`off` remain available to folio/recovery callers. No changes to the suspend script, power watcher, kernel or boot images.

## Repository layout

```text
erhai-panel-power.sh   # Patched panel blank/wake script
backup/                # Original panel script used by uninstall.sh
apply.sh               # Backs up current system state, then installs
uninstall.sh           # Restores the original panel script and display.conf
```

## Installation

```bash
sudo ./apply.sh
```

Keep your own full device backup first; do not rely only on the script snapshot.

`apply.sh` **overrides** `/usr/local/sbin/erhai-panel-power.sh`.

It:

1. Snapshots the **current** `/usr/local/sbin/erhai-panel-power.sh` and `/etc/erhai/display.conf` into `/var/backups/erhai-panel-lock-<timestamp>/`.
2. Overrides `/usr/local/sbin/erhai-panel-power.sh` with the patched panel script.
3. Adds `POWER_BUTTON_LOCK=1` to `/etc/erhai/display.conf` when that key is missing.

The next short power-button press uses the new script. No reboot is required.

## Configuration

Optional setting in `/etc/erhai/display.conf`:

| Key | Default | Description |
| --- | --- | --- |
| `POWER_BUTTON_LOCK` | `1` | `1` locks on a power-button blank and keeps the lock screen on wake. `0` restores the old unlocked toggle. With a USB-C DP display connected, lock is skipped so the external screen stays unlocked. |

You can also override it for one run with `ERHAI_POWER_BUTTON_LOCK=0`.

## Uninstall

```bash
sudo ./uninstall.sh
```

`uninstall.sh` restores the original panel script from `backup/`, and restores `display.conf` from the oldest `/var/backups/erhai-panel-lock-*` snapshot.

## License

This project is licensed under the [MIT License](LICENSE).
