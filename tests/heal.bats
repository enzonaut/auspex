#!/usr/bin/env bats
# Tests for auspex heal (docs/specs/self-heal.md, section 17.1). Each test
# runs against a copy of the repo, a temp HOME and AUSPEX_STATE, and the
# stubs in tests/fixtures/heal/bin. No test needs a display.

load test_helper

setup() {
    auspex_test_setup
    make_repo_copy
    cp -a "$AUSPEX_REPO/systemd" "$AUSPEX/"
    unset HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY DISPLAY
    export XDG_CURRENT_DESKTOP=Hyprland
    export AUSPEX_HEAL_DEBOUNCE=0
    export AUSPEX_HEAL_NOW=1800000000
    export PATH="$AUSPEX_REPO/tests/fixtures/heal/bin:$PATH"
    STUB="$BATS_TEST_TMPDIR/stub"
    mkdir -p "$STUB/is-failed"
    : >"$BATS_TEST_TMPDIR/calls"
    stub_system_steps 0 'ok 010-example'
}

teardown() {
    auspex_test_teardown
}

# stub_system_steps <exit> <output>: replace the system-steps check in the
# repo copy, so the system-step probe reads canned output.
stub_system_steps() {
    cat >"$AUSPEX/bin/auspex-check-system-steps" <<EOF
#!/usr/bin/env bash
printf 'auspex-check-system-steps %s\n' "\$*" >>"\$BATS_TEST_TMPDIR/calls"
printf '%s\n' "$2"
exit $1
EOF
    chmod +x "$AUSPEX/bin/auspex-check-system-steps"
}

# one_instance <sig> <pid> [<time>]: hyprctl instances -j gives 1 entry.
one_instance() {
    printf '[{"instance":"%s","time":%s,"pid":%s,"wl_socket":"wayland-1"}]\n' \
        "$1" "${3:-100}" "$2" >"$STUB/instances.json"
}

# configerrors <json array>: the answer of hyprctl -i <sig> -j configerrors.
configerrors() {
    printf '%s\n' "$1" >"$STUB/configerrors.json"
}

@test "stubs: hyprctl answers instances, fails with no -i, answers configerrors with -i" {
    one_instance sigA $$
    run hyprctl instances -j
    [ "$status" -eq 0 ]
    [[ "$output" == *'"instance":"sigA"'* ]]
    run hyprctl -j configerrors
    [ "$status" -eq 1 ]
    run hyprctl -i sigA -j configerrors
    [ "$status" -eq 0 ]
    [ "$output" = '[""]' ]
    grep -qx 'hyprctl -j configerrors' "$BATS_TEST_TMPDIR/calls"
}

@test "stubs: systemctl is-failed answers from the stub dir" {
    echo failed >"$STUB/is-failed/herdr-desktop.service"
    run systemctl --user is-failed herdr-desktop.service
    [ "$status" -eq 0 ]
    [ "$output" = failed ]
    run systemctl --user is-failed auspex-update-check.service
    [ "$status" -ne 0 ]
    [ "$output" = active ]
}

# seed_target <rel> <content> <mode>: write ~/<rel> and its index row.
seed_target() {
    mkdir -p "$(dirname "$HOME/$1")"
    printf '%s\n' "$2" >"$HOME/$1"
    printf '%s\t%s\t%s\n' "$(auspex_hash_string "$2"$'\n')" "$3" "$1" >>"$AUSPEX_STATE/targets.tsv"
}

# auspex_hash_string from lib/common.sh, for seed_target.
auspex_hash_string() {
    local out
    out="$(printf '%s' "$1" | sha256sum)"
    printf '%s\n' "${out%% *}"
}

@test "probe hypr-config: configerrors [\"\"] gives no fault" {
    one_instance sigA $$
    run auspex-heal check
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "probe hypr-config: 1 error gives 1 fault with the named file as subject" {
    one_instance sigA $$
    configerrors '["equator.lua:1: cannot open sigils.lua"]'
    run auspex-heal check
    [ "$status" -eq 1 ]
    [ "${#lines[@]}" -eq 1 ]
    IFS=$'\t' read -r id class subject text <<<"${lines[0]}"
    [[ "$id" =~ ^hypr-config:[0-9a-f]{12}$ ]]
    [ "$class" = hypr-config ]
    [ "$subject" = equator.lua ]
    [ "$text" = "equator.lua:1: cannot open sigils.lua" ]
}

@test "probe hypr-config: an error with no file name has hyprland.lua as subject" {
    one_instance sigA $$
    configerrors '["config error: bad value"]'
    run auspex-heal check
    [ "$status" -eq 1 ]
    [ "$(cut -f3 <<<"$output")" = hyprland.lua ]
}

@test "probe hypr-config: the same error at another line gives the same id" {
    one_instance sigA $$
    configerrors '["equator.lua:1: cannot open sigils.lua"]'
    run auspex-heal check
    first="$(cut -f1 <<<"$output")"
    configerrors '["equator.lua:42:7: cannot open sigils.lua"]'
    run auspex-heal check
    [ "$(cut -f1 <<<"$output")" = "$first" ]
    configerrors '["equator.lua:1: cannot open other.lua"]'
    run auspex-heal check
    [ "$(cut -f1 <<<"$output")" != "$first" ]
}

@test "probe hypr-config: every hyprctl call has -i <sig> of the newest instance" {
    printf '%s\n' "[{\"instance\":\"old\",\"time\":100,\"pid\":$$},{\"instance\":\"new\",\"time\":200,\"pid\":$$}]" >"$STUB/instances.json"
    configerrors '["equator.lua:1: cannot open sigils.lua"]'
    run auspex-heal check
    [ "$status" -eq 1 ]
    grep -qx 'hyprctl -i new -j configerrors' "$BATS_TEST_TMPDIR/calls"
    while IFS= read -r call; do
        [[ "$call" == "hyprctl instances -j" || "$call" == "hyprctl -i new "* ]]
    done < <(grep '^hyprctl ' "$BATS_TEST_TMPDIR/calls")
}

@test "probe hypr-config: no instance is no Hyprland and no fault" {
    run auspex-heal check
    [ "$status" -eq 0 ]
    refute_grep configerrors "$BATS_TEST_TMPDIR/calls"
}

@test "probe hypr-config: a stale instance (pid not alive) is no Hyprland and no fault" {
    sleep 0 &
    dead=$!
    wait "$dead"
    one_instance sigA "$dead"
    configerrors '["equator.lua:1: cannot open sigils.lua"]'
    run auspex-heal check
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    refute_grep configerrors "$BATS_TEST_TMPDIR/calls"
}

@test "probe hypr-config: a failed socket call is no Hyprland and no fault" {
    one_instance sigA $$
    configerrors '["equator.lua:1: cannot open sigils.lua"]'
    touch "$STUB/hyprctl-fail"
    run auspex-heal check
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "probe unit-failed: a failed herdr-desktop.service gives 1 fault" {
    echo failed >"$STUB/is-failed/herdr-desktop.service"
    run auspex-heal check
    [ "$status" -eq 1 ]
    [ "${#lines[@]}" -eq 1 ]
    IFS=$'\t' read -r id class subject text <<<"${lines[0]}"
    [[ "$id" =~ ^unit-failed:[0-9a-f]{12}$ ]]
    [ "$class" = unit-failed ]
    [ "$subject" = herdr-desktop.service ]
    [ "$text" = failed ]
}

@test "probe unit-failed: only auspex units count; a failed app-steam@x.service is ignored" {
    echo failed >"$STUB/is-failed/app-steam@x.service"
    echo failed >"$STUB/is-failed/auspex-heal.service"
    run auspex-heal check
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    grep -qx 'systemctl --user is-failed herdr-desktop.service' "$BATS_TEST_TMPDIR/calls"
    grep -qx 'systemctl --user is-failed auspex-update-check.service' "$BATS_TEST_TMPDIR/calls"
    refute_grep -e 'app-steam' -e 'auspex-heal' -e '--failed' "$BATS_TEST_TMPDIR/calls"
}

@test "probe unit-failed: heal units and template units are not in the unit list" {
    touch "$AUSPEX/systemd/user/auspex-heal.service" "$AUSPEX/systemd/user/auspex-heal-kick@.service" "$AUSPEX/systemd/user/other@.service"
    echo failed >"$STUB/is-failed/auspex-heal.service"
    run auspex-heal check
    [ "$status" -eq 0 ]
    refute_grep -e 'auspex-heal' -e '@' "$BATS_TEST_TMPDIR/calls"
}

@test "probe apply-drift: a missing target gives missing, a changed target gives hand-edit" {
    seed_target .config/a.conf one copy
    seed_target .config/b.conf two render
    seed_target .config/c.conf three copy
    seed_target .config/d.json four merge:x
    rm "$HOME/.config/b.conf"
    echo changed >"$HOME/.config/c.conf"
    echo changed >"$HOME/.config/d.json"
    run auspex-heal check
    [ "$status" -eq 1 ]
    [ "${#lines[@]}" -eq 2 ]
    [[ "${lines[0]}" =~ ^apply-drift:[0-9a-f]{12}$'\t'apply-drift$'\t'~/.config/b.conf$'\t'missing$ ]]
    [[ "${lines[1]}" =~ ^apply-drift:[0-9a-f]{12}$'\t'apply-drift$'\t'~/.config/c.conf$'\t'hand-edit$ ]]
}

@test "probe apply-drift: no index is no fault" {
    run auspex-heal check
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "probe system-step: a failing step gives 1 system-step fault" {
    stub_system_steps 1 $'ok 010-a\nFAIL 020-b: no check function'
    run auspex-heal check
    [ "$status" -eq 1 ]
    [ "${#lines[@]}" -eq 1 ]
    IFS=$'\t' read -r id class subject text <<<"${lines[0]}"
    [[ "$id" =~ ^system-step:[0-9a-f]{12}$ ]]
    [ "$class" = system-step ]
    [ "$subject" = 020-b ]
    [ "$text" = "no check function" ]
    grep -qx 'auspex-check-system-steps --static' "$BATS_TEST_TMPDIR/calls"
}

@test "probe system-step: no steps (exit 77) is no fault" {
    stub_system_steps 77 ''
    run auspex-heal check
    [ "$status" -eq 0 ]
}

@test "check: all 4 probes report together and nothing is written outside the heal dir" {
    one_instance sigA $$
    configerrors '["equator.lua:3: x"]'
    echo failed >"$STUB/is-failed/herdr-desktop.service"
    seed_target .config/a.conf one copy
    rm "$HOME/.config/a.conf"
    stub_system_steps 1 'FAIL 020-b: bad'
    before="$(find "$HOME" "$AUSPEX_STATE" -printf '%p %s %T@\n' | sort)"
    run auspex-heal check
    [ "$status" -eq 1 ]
    [ "$(cut -f2 <<<"$output" | tr '\n' ' ')" = "hypr-config unit-failed apply-drift system-step " ]
    after="$(find "$HOME" "$AUSPEX_STATE" -path "$AUSPEX_STATE/heal" -prune -o -printf '%p %s %T@\n' | sort)"
    [ "$before" = "$after" ]
}
