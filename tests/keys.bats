#!/usr/bin/env bats

load test_helper

setup() {
    auspex_test_setup
}

teardown() {
    auspex_test_teardown
}

keys_repo_copy() {
    make_repo_copy
    mkdir -p "$AUSPEX/config"
    cp -a "$AUSPEX_REPO/config/hypr" "$AUSPEX_REPO/config/kde" "$AUSPEX_REPO/config/agent-keys.conf" "$AUSPEX/config/"
}

# Prints each hl.bind line that has no label. A top-level bind needs a label
# on the line before it, or must be an XF86 bind directly after a covered
# XF86 bind. A bind in a loop needs a label before its for line.
unlabeled_binds() {
    local f="$1" line prev="" loop="" media=false
    while IFS= read -r line; do
        case "$line" in
            'for '*) loop=unlabeled; [[ "$prev" != '-- key: '* ]] || loop=labeled ;;
            end) loop="" ;;
        esac
        if [[ "$line" =~ ^[[:space:]]+'hl.bind(' && "$loop" != labeled ]]; then
            printf '%s: %s\n' "$f" "$line"
        fi
        if [[ "$line" == 'hl.bind('* && "$prev" != '-- key: '* ]] && ! { [[ "$line" == 'hl.bind("XF86'* ]] && $media; }; then
            printf '%s: %s\n' "$f" "$line"
        fi
        media=false
        [[ "$line" != 'hl.bind("XF86'* ]] || media=true
        prev="$line"
    done <"$AUSPEX_REPO/$f"
}

@test "every hl.bind line has a -- key: label" {
    run unlabeled_binds config/hypr/hyprland.lua
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    run unlabeled_binds config/hypr/agent-binds.lua
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    grep -q '^-- key: SUPER + / | Show all keys$' "$AUSPEX_REPO/config/hypr/hyprland.lua"
}

@test "keys render --print equals the committed keys.txt" {
    run auspex keys render --print
    [ "$status" -eq 0 ]
    want="$(printf '%s\n' "$output" | sed -n '/^==> config\/hypr\/keys.txt <==$/,/^==> /{/^==> /d;p}')"
    [ -n "$want" ]
    [ "$want" == "$(cat "$AUSPEX_REPO/config/hypr/keys.txt")" ]
    [ "$(head -n 1 "$AUSPEX_REPO/config/hypr/keys.txt")" == 'Made by auspex keys render. Do not edit.' ]
    grep -qx 'SUPER + /               Show all keys' "$AUSPEX_REPO/config/hypr/keys.txt"
}

@test "keys render fails on a bind with no label" {
    keys_repo_copy
    printf 'hl.bind("SUPER + Z", hl.dsp.exec_cmd("true"))\n' >>"$AUSPEX/config/hypr/hyprland.lua"
    cp "$AUSPEX/config/hypr/keys.txt" "$TEST_TMP/keys.before"
    run auspex keys render
    [ "$status" -ne 0 ]
    [[ "$output" == *'hl.bind has no -- key: label'* ]]
    cmp -s "$TEST_TMP/keys.before" "$AUSPEX/config/hypr/keys.txt"
}

@test "keys render fails on a bind in a loop with no label" {
    keys_repo_copy
    printf 'for i = 1, 2 do\n  hl.bind("ALT + " .. i, hl.dsp.exec_cmd("true"))\nend\n' >>"$AUSPEX/config/hypr/hyprland.lua"
    run auspex keys render --print
    [ "$status" -ne 0 ]
    [[ "$output" == *'no -- key: label on its loop'* ]]
}

@test "keys render fails on a label with no bind after it" {
    keys_repo_copy
    printf -- '-- key: SUPER + Z | Do nothing\n\nlocal x = 1\n' >>"$AUSPEX/config/hypr/hyprland.lua"
    run auspex keys render --print
    [ "$status" -ne 0 ]
    [[ "$output" == *'label has no hl.bind or for line after it'* ]]
}

@test "keys render fails on a label text longer than 40 characters" {
    keys_repo_copy
    printf -- '-- key: SUPER + Z | %s\nhl.bind("SUPER + Z", hl.dsp.exec_cmd("true"))\n' \
        "$(printf 'x%.0s' {1..41})" >>"$AUSPEX/config/hypr/hyprland.lua"
    run auspex keys render --print
    [ "$status" -ne 0 ]
    [[ "$output" == *'longer than 40 characters'* ]]
}

@test "a changed label makes check keys print is out of date" {
    keys_repo_copy
    run auspex check keys
    [ "$status" -eq 0 ]
    awk '{ if ($0 == "-- key: SUPER + L | Lock the screen") print "-- key: SUPER + L | Lock the display"; else print }' \
        "$AUSPEX/config/hypr/hyprland.lua" >"$TEST_TMP/hyprland.lua"
    cp "$TEST_TMP/hyprland.lua" "$AUSPEX/config/hypr/hyprland.lua"
    grep -q 'Lock the display' "$AUSPEX/config/hypr/hyprland.lua"
    run auspex check keys
    [ "$status" -ne 0 ]
    [[ "$output" == *'FAIL config/hypr/keys.txt is out of date'* ]]
    run auspex keys render
    [ "$status" -eq 0 ]
    run auspex check keys
    [ "$status" -eq 0 ]
}
