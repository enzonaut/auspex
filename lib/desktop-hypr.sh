# shellcheck shell=bash
# shellcheck disable=SC2016 # The $ names in the single quotes are jq variables.
# Helpers for the auspex display and window commands. Source it after
# lib/common.sh and lib/desktop.sh, and call desktop_init first. Every
# hyprctl call goes through desktop_hyprctl, so each command exits 4 on KDE
# or when no Hyprland instance is live.

HYPR_YESNO='def yesno: if . then "yes" else "no" end;'

# The text row of 1 window object. window list prints it as a table, and a
# selector that fails prints the candidates in this form.
HYPR_ROW='[.address, (.focused | yesno), .workspace, (.monitor // "-"), .class, (.title | .[:60])]'

# hypr_ctl <args...>: run desktop_hyprctl. desktop_hypr reads a missing
# hyprctl as no instance, so check the tool first to exit 3, not 4. On KDE,
# desktop_hypr exits 4 before this matters.
hypr_ctl() {
    [[ "${XDG_CURRENT_DESKTOP:-}" == *KDE* ]] || desktop_tool hyprctl >/dev/null || exit $?
    desktop_hyprctl "$@"
}

# hypr_json <args...>: print the output of "hyprctl -j <args...>". Exit 1
# when it is not JSON.
hypr_json() {
    local out
    out="$(hypr_ctl -j "$@")" || exit $?
    desktop_jq -e 'type == "array" or type == "object"' >/dev/null 2>&1 <<<"$out" ||
        desktop_die 1 "hyprctl -j $* gave output that is not JSON"
    printf '%s\n' "$out"
}

# hypr_monitors: print a JSON array of the monitors, enabled or not.
hypr_monitors() {
    local out
    out="$(hypr_json monitors all)" || exit $?
    # "* 1" turns 1.00 and 60.00000 from hyprctl into 1 and 60, as jq 1.7
    # keeps a number literal as it was written.
    desktop_jq -c '[.[] | {name, description, width, height, refresh: (.refreshRate * 1),
        scale: (.scale * 1), x, y, focused, vrr, disabled, dpms: .dpmsStatus,
        workspace: (.activeWorkspace.name // null)}]' <<<"$out"
}

# hypr_windows: print a JSON array of the mapped windows. monitor is the
# monitor name, and focused marks the active window.
hypr_windows() {
    local clients active monitors
    clients="$(hypr_json clients)" || exit $?
    active="$(hypr_json activewindow)" || exit $?
    monitors="$(hypr_json monitors all)" || exit $?
    desktop_jq -c --argjson a "$active" --argjson m "$monitors" '
        ($m | map({key: (.id | tostring), value: .name}) | from_entries) as $names
        | (if ($a | type) == "object" then $a.address // "" else "" end) as $fa
        | [.[] | select(.mapped)
            | {address, class: (.class // ""), title: (.title // ""),
               workspace: (.workspace.name // ""),
               monitor: $names[(.monitor | tostring)],
               focused: (.address == $fa), floating, fullscreen, pid}]' <<<"$clients"
}

# hypr_match <selector> <windows json>: print the array of the windows that
# the selector (spec 6.7) matches.
hypr_match() {
    desktop_jq -c --arg s "$1" '
        def lc: ascii_downcase;
        def class_is($t): map(select((.class | lc) == $t));
        def title_has($t): map(select(.title | lc | contains($t)));
        ($s | lc) as $l
        | if $l | startswith("address:") then map(select((.address | lc) == $l[8:]))
          elif $l | startswith("class:") then class_is($l[6:])
          elif $l | startswith("title:") then title_has($l[6:])
          elif $l | startswith("pid:") then map(select((.pid | tostring) == $l[4:]))
          else class_is($l) as $c | if ($c | length) > 0 then $c else title_has($l) end
          end' <<<"$2"
}

# hypr_select <selector>: set HYPR_WINDOW to the window object of the 1
# mapped window that the selector names. On 0 or 2+ matches, print the
# candidates and exit 5. Do not call it in $(...): read HYPR_WINDOW after.
hypr_select() {
    local windows matches
    windows="$(hypr_windows)" || exit $?
    matches="$(hypr_match "$1" "$windows")" || exit $?
    [[ "$(desktop_jq length <<<"$matches")" == 1 ]] ||
        desktop_match_fail "$1" "$matches" "$HYPR_YESNO $HYPR_ROW | join(\"  \")"
    # shellcheck disable=SC2034 # The commands and auspex look read it.
    HYPR_WINDOW="$(desktop_jq -c '.[0]' <<<"$matches")"
}

# hypr_window_at <address>: print the window object at this address, read
# again from clients. Exit 1 when the window is gone.
hypr_window_at() {
    local windows out
    windows="$(hypr_windows)" || exit $?
    out="$(desktop_jq -c --arg a "$1" 'map(select(.address == $a)) | first // empty' <<<"$windows")"
    [[ -n "$out" ]] || desktop_die 1 "window $1 is gone"
    printf '%s\n' "$out"
}

# hypr_dispatch <lua>: run "hyprctl dispatch <lua>". With the 0.57 Lua
# config, dispatch takes an hl.dsp call, not the old "focuswindow x" form.
# Exit 1 when the output is not "ok".
hypr_dispatch() {
    local out
    out="$(hypr_ctl dispatch "$1")" || exit $?
    [[ "$out" == ok ]] || desktop_die 1 "hyprctl dispatch $1 failed: ${out:-no output}"
}

# hypr_address <address>: exit 1 unless it is a hex window address. The
# address goes into a Lua string, so check it first.
hypr_address() {
    [[ "$1" =~ ^0x[0-9a-fA-F]+$ ]] || desktop_die 1 "window address $1 is not valid"
}

# hypr_focus <address>: focus the window at this address.
hypr_focus() {
    hypr_address "$1"
    hypr_dispatch "hl.dsp.focus({ window = 'address:$1' })"
}

# hypr_move <address> <workspace>: move the window to a numbered workspace
# and keep the focus where it is.
hypr_move() {
    hypr_address "$1"
    [[ "$2" =~ ^[1-9][0-9]*$ ]] || desktop_die 1 "workspace $2 is not valid"
    hypr_dispatch "hl.dsp.window.move({ window = 'address:$1', workspace = '$2', follow = false })"
}
