#!/usr/bin/env bats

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

stub_system_steps() {
    cat >"$AUSPEX/bin/auspex-check-system-steps" <<EOF
#!/usr/bin/env bash
printf 'auspex-check-system-steps %s\n' "\$*" >>"\$BATS_TEST_TMPDIR/calls"
printf '%s\n' "$2"
exit $1
EOF
    chmod +x "$AUSPEX/bin/auspex-check-system-steps"
}

one_instance() {
    printf '[{"instance":"%s","time":%s,"pid":%s,"wl_socket":"wayland-1"}]\n' \
        "$1" "${3:-100}" "$2" >"$STUB/instances.json"
}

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

seed_target() {
    mkdir -p "$(dirname "$HOME/$1")"
    printf '%s\n' "$2" >"$HOME/$1"
    printf '%s\t%s\t%s\n' "$(auspex_hash_string "$2"$'\n')" "$3" "$1" >>"$AUSPEX_STATE/targets.tsv"
}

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

start_call='systemctl --user start --no-block auspex-heal.service'

count_calls() {
    grep -c "^$1" "$BATS_TEST_TMPDIR/calls" || true
}

@test "kick: appends 1 trigger line and starts the heal unit without a wait" {
    one_instance sigA $$
    run auspex heal kick apply:7
    [ "$status" -eq 0 ]
    [ "$(wc -l <"$AUSPEX_STATE/heal/triggers")" -eq 1 ]
    grep -qxP '2027-01-15T08:00:00Z\tapply:7' "$AUSPEX_STATE/heal/triggers"
    grep -qx "$start_call" "$BATS_TEST_TMPDIR/calls"
}

@test "kick: exits 0 when systemctl fails" {
    one_instance sigA $$
    touch "$STUB/systemctl-fail"
    run auspex heal kick apply:7
    [ "$status" -eq 0 ]
    grep -qx "$start_call" "$BATS_TEST_TMPDIR/calls"
    grep -qP '\tapply:7$' "$AUSPEX_STATE/heal/triggers"
}

@test "kick: unit-failed trigger adds 1 unit-failed line" {
    one_instance sigA $$
    run auspex heal kick unit-failed:herdr-desktop.service
    [ "$status" -eq 0 ]
    [ "$(grep -cP '\tunit-failed:herdr-desktop.service$' "$AUSPEX_STATE/heal/triggers")" -eq 1 ]
}

@test "kick: with AUSPEX_HEAL_RUN set, records the line and calls no systemctl" {
    one_instance sigA $$
    AUSPEX_HEAL_RUN=r1 run auspex heal kick apply:8
    [ "$status" -eq 0 ]
    grep -qP '\tapply:8$' "$AUSPEX_STATE/heal/triggers"
    [ "$(count_calls systemctl)" -eq 0 ]
}

@test "off: writes the time and the reason, and on removes it" {
    run auspex heal off --reason "game night"
    [ "$status" -eq 0 ]
    grep -qxP '2027-01-15T08:00:00Z\tgame night' "$AUSPEX_STATE/heal/off"
    run auspex heal on
    [ "$status" -eq 0 ]
    [ ! -e "$AUSPEX_STATE/heal/off" ]
}

@test "off: rejects a bad argument" {
    run auspex heal off --what
    [ "$status" -eq 2 ]
    run auspex heal on x
    [ "$status" -eq 2 ]
    run auspex heal kick
    [ "$status" -eq 2 ]
}

# stub_system_steps_script <body>: a system-steps probe stub that logs its
# call, then runs <body>. The body can sleep, add a trigger or call apply.
stub_system_steps_script() {
    cat >"$AUSPEX/bin/auspex-check-system-steps" <<EOF
#!/usr/bin/env bash
printf 'auspex-check-system-steps %s\n' "\$*" >>"\$BATS_TEST_TMPDIR/calls"
$1
EOF
    chmod +x "$AUSPEX/bin/auspex-check-system-steps"
}

heal_dir() {
    printf '%s\n' "$AUSPEX_STATE/heal"
}

run_dir='20270115T080000Z'

@test "run: 3 runs at the same time give 1 probe pass with a fault" {
    one_instance sigA $$
    stub_system_steps_script 'sleep 2; echo "FAIL 020-b: bad"; exit 1'
    auspex heal run >/dev/null 2>&1 &
    auspex heal run >/dev/null 2>&1 &
    auspex heal run >/dev/null 2>&1 &
    wait
    [ "$(count_calls auspex-check-system-steps)" -eq 1 ]
    grep -qP "^2027-01-15T08:00:00Z\t$run_dir\tsystem-step:[0-9a-f]{12}\tprobe\tfound$" "$(heal_dir)/heal.log"
}

@test "run: no fault writes 1 log line, drains the triggers and keeps no run dir" {
    one_instance sigA $$
    run auspex heal kick apply:7
    run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls auspex-check-system-steps)" -eq 1 ]
    [ "$(wc -l <"$(heal_dir)/heal.log")" -eq 1 ]
    grep -qxP "2027-01-15T08:00:00Z\t$run_dir\t-\tprobe\tno fault" "$(heal_dir)/heal.log"
    [ ! -e "$(heal_dir)/$run_dir" ]
    [ ! -s "$(heal_dir)/triggers" ]
}

@test "run: a fault keeps the run dir with the triggers and probe-before.txt" {
    one_instance sigA $$
    stub_system_steps 1 'FAIL 020-b: bad'
    run auspex heal kick apply:7
    run auspex heal run
    [ "$status" -eq 0 ]
    grep -qxP '2027-01-15T08:00:00Z\tapply:7' "$(heal_dir)/$run_dir/triggers"
    grep -qP '^system-step:[0-9a-f]{12}\tsystem-step\t020-b\tbad$' "$(heal_dir)/$run_dir/probe-before.txt"
}

@test "run: with no trigger line, the run writes a timer trigger" {
    one_instance sigA $$
    stub_system_steps 1 'FAIL 020-b: bad'
    run auspex heal run
    [ "$status" -eq 0 ]
    grep -qxP '2027-01-15T08:00:00Z\ttimer' "$(heal_dir)/$run_dir/triggers"
}

@test "run: a trigger that comes during the run gives 1 more pass, not more" {
    one_instance sigA $$
    # shellcheck disable=SC2016 # the stub expands $AUSPEX_STATE
    stub_system_steps_script 'printf "x\tapply:9\n" >>"$AUSPEX_STATE/heal/triggers"; echo "FAIL 020-b: bad"; exit 1'
    run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls auspex-check-system-steps)" -eq 2 ]
    grep -qxP 'x\tapply:9' "$(heal_dir)/$run_dir-2/triggers"
    [ "$(grep -cP "\t$run_dir-2\t" "$(heal_dir)/heal.log")" -eq 1 ]
}

@test "run: while an apply holds the apply lock past the wait, no probe runs" {
    one_instance sigA $$
    mkdir -p "$AUSPEX_STATE"
    flock "$AUSPEX_STATE/lock" sleep 3 &
    sleep 0.3
    AUSPEX_HEAL_LOCK_WAIT=1 run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls auspex-check-system-steps)" -eq 0 ]
    wait
}

@test "run: removes run dirs older than 30 days and keeps newer ones" {
    one_instance sigA $$
    mkdir -p "$(heal_dir)/20261201T000000Z" "$(heal_dir)/20270110T000000Z" "$(heal_dir)/faults"
    touch -d @$((1800000000 - 31 * 86400)) "$(heal_dir)/20261201T000000Z" "$(heal_dir)/faults"
    touch -d @$((1800000000 - 5 * 86400)) "$(heal_dir)/20270110T000000Z"
    run auspex heal run
    [ "$status" -eq 0 ]
    [ ! -e "$(heal_dir)/20261201T000000Z" ]
    [ -d "$(heal_dir)/20270110T000000Z" ]
    [ -d "$(heal_dir)/faults" ]
}

@test "off: kick calls no systemctl and run calls no probe; after on both work" {
    one_instance sigA $$
    run auspex heal off --reason test
    : >"$BATS_TEST_TMPDIR/calls"
    run auspex heal kick apply:7
    [ "$status" -eq 0 ]
    run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls systemctl)" -eq 0 ]
    [ "$(count_calls auspex-check-system-steps)" -eq 0 ]
    [ ! -e "$(heal_dir)/triggers" ]
    run auspex heal on
    run auspex heal kick apply:7
    [ "$(count_calls 'systemctl --user start --no-block auspex-heal.service')" -eq 1 ]
    run auspex heal run
    [ "$(count_calls auspex-check-system-steps)" -eq 1 ]
}

@test "AUSPEX_HEAL=0: kick and run make no call" {
    one_instance sigA $$
    AUSPEX_HEAL=0 run auspex heal kick x
    [ "$status" -eq 0 ]
    AUSPEX_HEAL=0 run auspex heal run
    [ "$status" -eq 0 ]
    [ ! -s "$BATS_TEST_TMPDIR/calls" ]
    [ ! -e "$(heal_dir)/triggers" ]
}

@test "KDE: run and kick call no hyprctl, systemctl, notify-send or agent, and exit 0" {
    one_instance sigA $$
    export XDG_CURRENT_DESKTOP=KDE
    run auspex heal kick apply:7
    [ "$status" -eq 0 ]
    run auspex heal run
    [ "$status" -eq 0 ]
    [ ! -s "$BATS_TEST_TMPDIR/calls" ]
    [ ! -e "$(heal_dir)/triggers" ]
    [ "$(grep -c $'\tgate\tnot Hyprland$' "$(heal_dir)/heal.log")" -eq 1 ]
}

@test "run: releases the apply lock, so an apply during the run can take it" {
    one_instance sigA $$
    cp -a "$AUSPEX_REPO/tests/fixtures/apply/repo/." "$AUSPEX/"
    mkdir -p "$AUSPEX/migrations" "$AUSPEX/hooks/post-apply.d" \
        "$AUSPEX/hooks/post-undo.d" "$AUSPEX/hooks/post-system-step.d" \
        "$AUSPEX/hooks/theme-set.d"
    make_fake snapper 'exit 1'
    make_fake makoctl
    make_fake pgrep 'exit 1'
    # shellcheck disable=SC2016 # the stub expands these at run time
    stub_system_steps_script '"$AUSPEX/bin/auspex" apply >"$BATS_TEST_TMPDIR/apply.out" 2>&1
echo "$?" >"$BATS_TEST_TMPDIR/apply.rc"'
    git -C "$AUSPEX" init -q -b main
    git -C "$AUSPEX" add -A
    git -C "$AUSPEX" -c user.name=auspex-test -c user.email=test@example.invalid \
        commit -q -m fixture
    run auspex heal run
    [ "$status" -eq 0 ]
    [ -e "$BATS_TEST_TMPDIR/apply.rc" ]
    refute_grep "another apply or undo holds" "$BATS_TEST_TMPDIR/apply.out"
    [ "$(cat "$BATS_TEST_TMPDIR/apply.rc")" -eq 0 ]
}
