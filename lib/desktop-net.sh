# shellcheck shell=bash
# shellcheck disable=SC2016
# Helpers for the auspex net commands. Source it after lib/common.sh and
# lib/desktop.sh, and call desktop_init first.

# NET_SPLIT: a jq function that splits 1 line of "nmcli -t" output into its
# fields. nmcli escapes ":" as "\:" and "\" as "\\" in a field.
NET_SPLIT='def fields:
    gsub("\\\\\\\\"; "\u0001") | gsub("\\\\:"; "\u0002")
    | split(":") | map(gsub("\u0002"; ":") | gsub("\u0001"; "\\"));
def rows: split("\n") | map(select(length > 0) | fields);'

# net_rows <nmcli args...>: run nmcli in terse mode and print a JSON array
# with 1 array of fields per line.
net_rows() {
    local out
    out="$(desktop_run nmcli -t "$@")" || exit $?
    desktop_jq -Rsc "$NET_SPLIT"' rows' <<<"$out"
}

# net_state: print {state, connectivity, devices}. An empty connection is
# null.
net_state() {
    local general devices
    general="$(net_rows -f STATE,CONNECTIVITY general)" || exit $?
    devices="$(net_rows -f DEVICE,TYPE,STATE,CONNECTION device)" || exit $?
    desktop_jq -cn --argjson g "$general" --argjson d "$devices" '
        {state: ($g[0][0] // null), connectivity: ($g[0][1] // null),
         devices: [$d[] | {device: .[0], type: .[1], state: .[2],
                           connection: (if (.[3] // "") == "" then null else .[3] end)}]}'
}

# net_wifi: print the array of known Wi-Fi networks, signal high first. It
# does not start a scan. A hidden SSID is null.
net_wifi() {
    local rows
    rows="$(net_rows -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan no)" || exit $?
    desktop_jq -c '
        [.[] | {ssid: (if .[1] == "" then null else .[1] end),
                signal: (.[2] | tonumber? // null),
                security: .[3],
                in_use: (.[0] == "*")}]
        | sort_by(-(.signal // 0))' <<<"$rows"
}
