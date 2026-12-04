#!/usr/bin/env bats

load test_helper

HYPR_LUA="$AUSPEX_REPO/config/hypr/hyprland.lua"

# Prints the first line number that has the fixed string $2 in file $1.
first_line() {
    grep -nF -m1 -- "$2" "$1" | cut -d: -f1
}

# Passes when the config.reloaded hook in file $1 is above the first dofile( and kicks the heal.
assert_reload_hook() {
    local file=$1 hook dofile
    hook=$(first_line "$file" 'hl.on("config.reloaded"')
    dofile=$(first_line "$file" 'dofile(')
    [ -n "$hook" ] || { echo "no config.reloaded hook in $file"; return 1; }
    [ -n "$dofile" ] || { echo "no dofile( in $file"; return 1; }
    [ "$hook" -lt "$dofile" ] || { echo "hook line $hook is not above dofile line $dofile"; return 1; }
    sed -n "${hook},\$p" "$file" | sed '/^end)/q' | grep -qF 'auspex heal kick hypr-reload' ||
        { echo "the hook does not run auspex heal kick hypr-reload"; return 1; }
}

@test "the config.reloaded hook is above the first dofile and kicks the heal" {
    run assert_reload_hook "$HYPR_LUA"
    [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "the check fails when the hook is below the first dofile" {
    local copy="$BATS_TEST_TMPDIR/hyprland.lua"
    grep -vF 'hl.on("config.reloaded"' "$HYPR_LUA" >"$copy.body"
    { cat "$copy.body"; printf '%s\n' 'hl.on("config.reloaded", function()' \
        '  hl.exec_cmd(os.getenv("HOME") .. "/.local/bin/auspex heal kick hypr-reload")' 'end)'; } >"$copy"
    run assert_reload_hook "$copy"
    [ "$status" -ne 0 ]
    [[ $output == *"is not above dofile"* ]]
}

@test "the check fails when the hook does not kick the heal" {
    local copy="$BATS_TEST_TMPDIR/hyprland.lua"
    printf '%s\n' 'hl.on("config.reloaded", function()' '  hl.exec_cmd("true")' 'end)' \
        'dofile(config_dir .. "equator.lua")' 'hl.exec_cmd("auspex heal kick hypr-reload")' >"$copy"
    run assert_reload_hook "$copy"
    [ "$status" -ne 0 ]
    [[ $output == *"does not run auspex heal kick"* ]]
}
