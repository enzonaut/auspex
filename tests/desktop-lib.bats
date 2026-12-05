#!/usr/bin/env bats

load test_helper

setup() {
    auspex_test_setup
    unset XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE AUSPEX_BT_TIMEOUT
    export DESKTOP_WORDS="display list"
}

teardown() {
    auspex_test_teardown
}

# lib_run <bash code>: run code with lib/common.sh and lib/desktop.sh loaded.
lib_run() {
    run bash -c "source \"\$AUSPEX/lib/common.sh\"; source \"\$AUSPEX/lib/desktop.sh\"; $1"
}

# fake_instances <json>: a hyprctl that prints <json> for "instances -j".
fake_instances() {
    printf '%s' "$1" >"$TEST_TMP/instances.json"
    # shellcheck disable=SC2016 # The fake expands $* at run time.
    make_fake hyprctl 'if [[ "$*" == "instances -j" ]]; then cat "$TEST_TMP/instances.json"; else echo "args: $*"; fi'
}

@test "desktop_tool prints the seam path when the seam is an executable file" {
    make_fake mywpctl
    AUSPEX_WPCTL="$FAKES/mywpctl" lib_run 'desktop_tool wpctl'
    [ "$status" -eq 0 ]
    [ "$output" = "$FAKES/mywpctl" ]
}

@test "desktop_tool with a seam to a missing path exits 3 and names the package" {
    AUSPEX_WPCTL=/nonexistent lib_run 'desktop_tool wpctl'
    [ "$status" -eq 3 ]
    [ "$output" = "wpctl is not installed (package wireplumber)" ]
}

@test "desktop_tool reads the seam of a tool name with a dash" {
    AUSPEX_PW_DUMP=/nonexistent lib_run 'desktop_tool pw-dump'
    [ "$status" -eq 3 ]
    [ "$output" = "pw-dump is not installed (package pipewire)" ]
}

@test "desktop_tool exits 3 when the tool is not on PATH" {
    PATH="$FAKES:/usr/bin:/bin" lib_run 'desktop_tool grim-not-here'
    [ "$status" -eq 3 ]
    [[ "$output" == "grim-not-here is not installed"* ]]
}

@test "desktop_hypr on KDE exits 4 and names KDE Plasma" {
    fake_instances '[{"instance":"sig1","pid":'"$$"',"time":1}]'
    XDG_CURRENT_DESKTOP=KDE lib_run 'desktop_hypr'
    [ "$status" -eq 4 ]
    [ "$output" = "auspex display list works only on Hyprland; this session is KDE Plasma" ]
}

@test "desktop_hypr with no instance exits 4" {
    fake_instances '[]'
    lib_run 'desktop_hypr'
    [ "$status" -eq 4 ]
    [ "$output" = "auspex display list works only on Hyprland; no running Hyprland instance" ]
}

@test "desktop_hypr with a dead pid exits 4" {
    fake_instances '[{"instance":"sig1","pid":999999999,"time":1}]'
    lib_run 'desktop_hypr'
    [ "$status" -eq 4 ]
    [[ "$output" == *"no running Hyprland instance" ]]
}

@test "desktop_hypr prints the signature of the newest live instance" {
    fake_instances '[{"instance":"old","pid":'"$$"',"time":1},{"instance":"new","pid":'"$$"',"time":2}]'
    lib_run 'desktop_hypr'
    [ "$status" -eq 0 ]
    [ "$output" = "new" ]
}

@test "desktop_hypr does not read HYPRLAND_INSTANCE_SIGNATURE" {
    fake_instances '[]'
    HYPRLAND_INSTANCE_SIGNATURE=from-env lib_run 'desktop_hypr'
    [ "$status" -eq 4 ]
    refute_grep -q from-env <<<"$output"
}

@test "desktop_hyprctl passes the signature with -i" {
    fake_instances '[{"instance":"sig1","pid":'"$$"',"time":1}]'
    lib_run 'desktop_hyprctl -j monitors all'
    [ "$status" -eq 0 ]
    [ "$output" = "args: -i sig1 -j monitors all" ]
}

@test "desktop_run gives exit 1 with the first stderr line when the tool fails" {
    make_fake wpctl 'echo "first problem" >&2; echo "second" >&2; exit 7'
    lib_run 'desktop_run wpctl status'
    [ "$status" -eq 1 ]
    [ "$output" = "wpctl failed: first problem" ]
}

@test "the bluetoothctl time limit uses AUSPEX_BT_TIMEOUT" {
    make_fake bluetoothctl 'sleep 5'
    AUSPEX_BT_TIMEOUT=1 lib_run 'desktop_run bluetoothctl show'
    [ "$status" -eq 1 ]
    [ "$output" = "bluetoothctl did not answer (is bluetooth.service running?)" ]
}

@test "the bluetoothctl time limit is 5 s, and 20 s for connect and disconnect" {
    lib_run 'desktop_timeout bluetoothctl show; desktop_timeout bluetoothctl connect AA; desktop_timeout bluetoothctl disconnect AA; desktop_timeout wpctl status; desktop_timeout nmcli general'
    [ "$status" -eq 0 ]
    [ "$output" = $'5\n20\n20\n5\n5' ]
}

@test "desktop_init reads --json in any position and keeps the other arguments" {
    # shellcheck disable=SC2016 # lib_run expands the names after desktop_init.
    lib_run 'desktop_init a --json b; echo "$DESKTOP_JSON ${DESKTOP_ARGS[*]}"'
    [ "$status" -eq 0 ]
    [ "$output" = "1 a b" ]
}

@test "desktop_init exits 3 when jq is missing" {
    AUSPEX_JQ=/nonexistent lib_run 'desktop_init'
    [ "$status" -eq 3 ]
    [ "$output" = "jq is not installed (package jq)" ]
}

@test "desktop_table aligns the columns with 2 spaces" {
    lib_run 'printf "ID\tNAME\n57\tSpeakers\n1234\tX\n" | desktop_table'
    [ "$status" -eq 0 ]
    [ "$output" = $'ID    NAME\n57    Speakers\n1234  X' ]
}

@test "desktop_table keeps an empty cell in its column" {
    lib_run 'printf "ID\tDEFAULT\tNAME\n57\t*\tA\n63\t\tB\n" | desktop_table'
    [ "$status" -eq 0 ]
    [ "$output" = $'ID  DEFAULT  NAME\n57  *        A\n63           B' ]
}

@test "desktop_match_fail with --json prints the candidates and exits 5" {
    lib_run 'desktop_init --json; desktop_match_fail sp "[{\"id\":1},{\"id\":2}]" "\(.id)"'
    [ "$status" -eq 5 ]
    [[ "$output" == *"'sp' matches 2 items:"* ]]
    [[ "$output" == *'[{"id":1},{"id":2}]'* ]]
}

@test "desktop_match_fail with no candidate says no match" {
    lib_run 'desktop_init; desktop_match_fail zz "[]" "\(.id)"'
    [ "$status" -eq 5 ]
    [ "$output" = "no match for 'zz'" ]
}
