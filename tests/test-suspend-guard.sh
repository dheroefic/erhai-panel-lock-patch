#!/usr/bin/env bash
set -euo pipefail
DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/bin"
cat > "$TMP/bin/busctl" <<'MOCK'
#!/usr/bin/env bash
if [[ ${MOCK_PREPARE} == unavailable ]]; then exit 1; fi
printf 'b %s\n' "$MOCK_PREPARE"
MOCK
cat > "$TMP/bin/systemctl" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$MOCK_STATES"
exit "${MOCK_SYSTEMCTL_RC:-0}"
MOCK
chmod +x "$TMP/bin/"*
export PATH="$TMP/bin:$PATH"
# Run the real script's entry guard in isolation when an action should pass;
# stop before any hardware/compositor code. For suppressed actions, also run
# the complete script to prove it exits at the guard, not at the hardware layer.
sed '/^PARK_WAIT=/,$d' "$DIR/erhai-panel-power.sh" > "$TMP/guard.sh"
printf '\nprintf "PASS_TO_ACTION\\n"\n' >> "$TMP/guard.sh"
run_case() {
    local expect=$1 action=$2 prepare=$3 states=$4 rc=${5:-0} out
    local -a args=()
    [[ $action == default ]] || args+=("$action")
    export MOCK_PREPARE="$prepare" MOCK_STATES="$states" MOCK_SYSTEMCTL_RC="$rc"
    out=$(bash "$TMP/guard.sh" "${args[@]}")
    if [[ $expect == skip ]]; then
        [[ $out == *'skipped '* && $out != *PASS_TO_ACTION* ]]
        out=$(bash "$DIR/erhai-panel-power.sh" "${args[@]}")
        [[ $out == *'skipped '* ]]
    else
        [[ $out == PASS_TO_ACTION ]]
    fi
    printf 'PASS %s %s (prepare=%s states=%q)\n' "$expect" "$action" "$prepare" "$states"
}
run_case skip default true $'inactive\ninactive'
run_case skip toggle false $'activating\ninactive'
run_case skip reassert false $'inactive\nactive'
run_case skip wake false $'inactive\ndeactivating'
run_case skip toggle unavailable $'active\ninactive'
run_case skip reassert false $'inactive\nactive' 1
run_case pass default false $'inactive\ninactive'
run_case pass toggle unavailable '' 1
run_case pass on true $'active\nactive'
run_case pass off true $'active\nactive'
