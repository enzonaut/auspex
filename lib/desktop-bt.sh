# shellcheck shell=bash
# shellcheck disable=SC2016 # The $ names in the single quotes are jq variables.
# Helpers for the auspex bt commands. Source it after lib/common.sh and
# lib/desktop.sh, and call desktop_init first.

# bt_exec <args...>: run bluetoothctl with its time limit and print its
# stdout. bluetoothctl writes its errors to stdout and its exit status is not
# reliable, so a nonzero status is not a failure here. The caller reads the
# output. A timeout or a missing tool exits as desktop_run does.
bt_exec() {
    local path secs rc=0
    path="$(desktop_tool bluetoothctl)" || exit $?
    secs="$(desktop_timeout bluetoothctl "$@")"
    timeout "$secs" "$path" "$@" 2>/dev/null || rc=$?
    ((rc == 124)) &&
        desktop_die 1 "bluetoothctl did not answer (is bluetooth.service running?)"
    return 0
}

# bt_powered: print true or false for the default controller. Exit 1 when
# there is no controller.
bt_powered() {
    local out
    out="$(bt_exec show)" || exit $?
    [[ "$out" == *"No default controller available"* ]] &&
        desktop_die 1 "no Bluetooth controller (No default controller available)"
    case "$(sed -n 's/^[[:space:]]*Powered: //p' <<<"$out" | head -n 1)" in
        yes) echo true ;;
        no) echo false ;;
        *) desktop_die 1 "bluetoothctl show gave no Powered line: $(head -n 1 <<<"$out")" ;;
    esac
}

# bt_devices <Paired|Connected>: print a JSON array of {mac, name}.
bt_devices() {
    local out
    out="$(bt_exec devices "$1")" || exit $?
    desktop_jq -Rsc '
        split("\n")
        | map(capture("^Device (?<mac>([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}) ?(?<name>.*)$")?
              | {mac: (.mac | ascii_upcase), name})' <<<"$out"
}

# bt_list: print {powered, devices}. devices are the paired devices with a
# connected flag.
bt_list() {
    local powered paired connected
    powered="$(bt_powered)" || exit $?
    paired="$(bt_devices Paired)" || exit $?
    connected="$(bt_devices Connected)" || exit $?
    desktop_jq -cn --argjson p "$powered" --argjson a "$paired" --argjson c "$connected" '
        ($c | map(.mac)) as $on
        | {powered: $p,
           devices: [$a[] | . + {connected: (.mac as $m | $on | index($m) != null)}]}'
}

# bt_match <selector> <devices json>: print the array of devices that match.
# A MAC matches the address with any case. Other text matches part of the
# name with any case.
bt_match() {
    desktop_jq -c --arg s "$1" '
        if ($s | test("^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$"))
        then map(select(.mac == ($s | ascii_upcase)))
        else map(select(.name | ascii_downcase | contains($s | ascii_downcase)))
        end' <<<"$2"
}

# bt_connected <mac>: print yes, no or an empty line from "info <mac>".
bt_connected() {
    local out
    out="$(bt_exec info "$1")" || exit $?
    sed -n 's/^[[:space:]]*Connected: //p' <<<"$out" | head -n 1
}

# bt_change <connect|disconnect> <selector>: run the action on the 1 device
# that matches and check the result with info. Print the device object with
# --json, else "<action>ed <name> (<mac>)". Do not call it in $(...): on 0
# or 2+ matches it prints the candidates on stdout and exits 5.
bt_change() {
    local action="$1" selector="$2" powered list want matches out mac name state reason
    powered="$(bt_powered)" || exit $?
    if [[ "$action" == connect ]]; then
        [[ "$powered" == true ]] || desktop_die 1 "Bluetooth is off"
        list="$(bt_devices Paired)" || exit $?
        want=yes
    else
        list="$(bt_devices Connected)" || exit $?
        want=no
    fi
    matches="$(bt_match "$selector" "$list")" || exit $?
    [[ "$(desktop_jq length <<<"$matches")" == 1 ]] ||
        desktop_match_fail "$selector" "$matches" '"\(.mac)  \(.name)"'
    out="$(desktop_jq -c '.[0]' <<<"$matches")"
    mac="$(desktop_jq -r .mac <<<"$out")"
    name="$(desktop_jq -r .name <<<"$out")"
    reason="$(bt_exec "$action" "$mac")" || exit $?
    state="$(bt_connected "$mac")" || exit $?
    if [[ "$state" != "$want" ]]; then
        reason="$(grep -m 1 -E 'Failed|not available|Not connected' <<<"$reason" || true)"
        desktop_die 1 "could not $action $name ($mac)${reason:+: $reason}"
    fi
    out="$(desktop_jq -c --argjson c "$([[ $want == yes ]] && echo true || echo false)" \
        '. + {connected: $c}' <<<"$out")"
    desktop_json_or_text "$out" "\"${action}ed \\(.name) (\\(.mac))\""
}
