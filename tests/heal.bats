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
    export AUSPEX_HEAL_REMEDY_WAIT=0
    export AUSPEX_HEAL_CHECK="$AUSPEX_REPO/tests/fixtures/heal/bin/heal-check-stub"
    export PATH="$AUSPEX_REPO/tests/fixtures/heal/bin:$PATH"
    cp "$AUSPEX_REPO/tests/fixtures/heal/bin/auspex-agent" "$AUSPEX/bin/auspex-agent"
    cp "$AUSPEX_REPO/tests/fixtures/heal/bin/auspex-system-prepare" "$AUSPEX/bin/auspex-system-prepare"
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

@test "run: prunes run dirs by the time in the name, not the file time" {
    one_instance sigA $$
    local d
    d="$(heal_dir)"
    mkdir -p "$d/20261215T080000Z" "$d/20261215T080000Z-2" "$d/20261217T080000Z" "$d/faults"
    touch -d @1800000000 "$d/20261215T080000Z" "$d/20261215T080000Z-2"
    touch -d @$((1800000000 - 90 * 86400)) "$d/20261217T080000Z" "$d/faults"
    run auspex heal run
    [ "$status" -eq 0 ]
    [ ! -e "$d/20261215T080000Z" ]
    [ ! -e "$d/20261215T080000Z-2" ]
    [ -d "$d/20261217T080000Z" ]
    [ -d "$d/faults" ]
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

git_repo() {
    mkdir -p "$AUSPEX/manifest"
    printf '# test manifest\n' >"$AUSPEX/manifest/user.tsv"
    git -C "$AUSPEX" init -q -b main
    git -C "$AUSPEX" add -A
    git -C "$AUSPEX" -c user.name=auspex-test -c user.email=test@example.invalid \
        commit -q -m fixture
}

hypr_error='equator.lua:1: cannot open sigils.lua'

hypr_fault() {
    one_instance sigA $$
    configerrors "[\"$hypr_error\"]"
}

log_count() {
    grep -cP "$1" "$(heal_dir)/heal.log" || true
}

@test "R7 debounce: an error that clears by itself gives no reload, no agent, 1 transient line" {
    hypr_fault
    printf '[""]\n' >"$STUB/configerrors.next"
    git_repo
    run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls 'hyprctl -i sigA reload')" -eq 0 ]
    [ "$(count_calls auspex-agent)" -eq 0 ]
    [ "$(count_calls notify-send)" -eq 0 ]
    [ "$(log_count '\thypr-config:[0-9a-f]{12}\tdebounce\ttransient$')" -eq 1 ]
}

@test "R7 remedy: an error that clears after the reload gives 1 reload, no agent, 1 low notification" {
    hypr_fault
    printf '[""]\n' >"$STUB/configerrors-after-reload.json"
    git_repo
    run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls 'hyprctl -i sigA reload')" -eq 1 ]
    [ "$(count_calls auspex-agent)" -eq 0 ]
    [ "$(count_calls notify-send)" -eq 1 ]
    grep -qxF "notify-send --app-name=auspex -u low auspex fixed: equator.lua: $hypr_error. Reloaded Hyprland." \
        "$BATS_TEST_TMPDIR/calls"
    [ "$(log_count '\tremedy\tfixed$')" -eq 1 ]
    grep -q 'Reloaded Hyprland' "$(heal_dir)/$run_dir/report.md"
    id="$(cut -f1 "$(heal_dir)/$run_dir/probe-before.txt")"
    [ -f "$(heal_dir)/$run_dir/$id/probe-after.txt" ]
    jq -e '.last_remedy == 1800000000' "$(heal_dir)/faults/$id.json"
}

@test "R7 agent: an error that never clears gives 1 reload and 1 agent call" {
    hypr_fault
    git_repo
    run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls 'hyprctl -i sigA reload')" -eq 1 ]
    [ "$(count_calls auspex-agent)" -eq 1 ]
    id="$(cut -f1 "$(heal_dir)/$run_dir/probe-before.txt")"
    grep -qxF "auspex-agent --heal --prompt-file $(heal_dir)/$run_dir/$id/input.md --report $(heal_dir)/$run_dir/$id/agent.md" \
        "$BATS_TEST_TMPDIR/calls"
    grep -qxF "env: AUSPEX_HEAL_RUN=$run_dir" "$BATS_TEST_TMPDIR/agent-env"
    jq -e --arg run "$run_dir" '.attempts | length == 1 and .[0].run == $run and .[0].time == 1800000000' \
        "$(heal_dir)/faults/$id.json"
    [ "$(count_calls notify-send)" -eq 1 ]
    grep -q "$id" "$(heal_dir)/$run_dir/report.md"
}

@test "R7 remedy: a failed unit that the restart clears gives no agent and 1 low notification" {
    one_instance sigA $$
    echo failed >"$STUB/is-failed/herdr-desktop.service"
    touch "$STUB/restart-clears"
    git_repo
    run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls 'systemctl --user reset-failed herdr-desktop.service')" -eq 1 ]
    [ "$(count_calls 'systemctl --user restart herdr-desktop.service')" -eq 1 ]
    [ "$(count_calls auspex-agent)" -eq 0 ]
    grep -qxF 'notify-send --app-name=auspex -u low auspex fixed: herdr-desktop.service: failed. Restarted herdr-desktop.service.' \
        "$BATS_TEST_TMPDIR/calls"
}

@test "remedy limit: 2 runs 1 h apart give 1 reload" {
    hypr_fault
    run auspex heal run
    AUSPEX_HEAL_NOW=$((1800000000 + 3600)) run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls 'hyprctl -i sigA reload')" -eq 1 ]
}

@test "remedy limit: 2 runs 25 h apart give 2 reloads" {
    hypr_fault
    run auspex heal run
    AUSPEX_HEAL_NOW=$((1800000000 + 25 * 3600)) run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls 'hyprctl -i sigA reload')" -eq 2 ]
}

@test "input.md: has the fault id, the triggers and the git log, and no env value" {
    hypr_fault
    git_repo
    run auspex heal kick apply:7
    SECRET_TEST=xyz run auspex heal run
    [ "$status" -eq 0 ]
    id="$(cut -f1 "$(heal_dir)/$run_dir/probe-before.txt")"
    input="$BATS_TEST_TMPDIR/agent-input.md"
    grep -qF "$id" "$input"
    grep -qF 'apply:7' "$input"
    grep -qF "$hypr_error" "$input"
    grep -qE '^[0-9a-f]{7,} fixture$' "$input"
    refute_grep xyz "$input"
    cmp -s "$input" "$(heal_dir)/$run_dir/$id/input.md"
}

@test "repo busy: a dirty manifest gives no agent call and 1 repo busy notification" {
    hypr_fault
    git_repo
    echo '# changed' >>"$AUSPEX/manifest/user.tsv"
    run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls auspex-agent)" -eq 0 ]
    [ "$(count_calls notify-send)" -eq 1 ]
    grep -qxF "notify-send --app-name=auspex -u normal auspex found: equator.lua: $hypr_error. Not fixed: the repo has uncommitted changes. Commit them, then auspex heal run" \
        "$BATS_TEST_TMPDIR/calls"
    [ "$(log_count '\tagent\trepo busy$')" -eq 1 ]
    id="$(cut -f1 "$(heal_dir)/$run_dir/probe-before.txt")"
    jq -e '.attempts | length == 0' "$(heal_dir)/faults/$id.json"
}

@test "hand-edit: 2 runs give no agent and 1 notification" {
    one_instance sigA $$
    seed_target .config/demo/a.conf one copy
    printf 'two\n' >"$HOME/.config/demo/a.conf"
    git_repo
    run auspex heal run
    AUSPEX_HEAL_NOW=$((1800000000 + 3600)) run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls auspex-agent)" -eq 0 ]
    [ "$(count_calls notify-send)" -eq 1 ]
    grep -qxF 'notify-send --app-name=auspex -u normal auspex: ~/.config/demo/a.conf differs from the last apply (hand edit?). Not changed. Report: auspex heal log' \
        "$BATS_TEST_TMPDIR/calls"
    jq -e '.state == "hand-edit"' "$(heal_dir)"/faults/apply-drift:*.json
}

@test "missing: a missing target gives 1 agent call" {
    one_instance sigA $$
    seed_target .config/demo/a.conf one copy
    rm "$HOME/.config/demo/a.conf"
    git_repo
    run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls auspex-agent)" -eq 1 ]
}

@test "cooldown: 3 runs 10 min apart give 1 agent call" {
    hypr_fault
    git_repo
    run auspex heal run
    AUSPEX_HEAL_NOW=$((1800000000 + 600)) run auspex heal run
    AUSPEX_HEAL_NOW=$((1800000000 + 1200)) run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls auspex-agent)" -eq 1 ]
}

@test "1 agent per run: 2 faults give 1 agent call, and the other is also seen" {
    hypr_fault
    echo failed >"$STUB/is-failed/herdr-desktop.service"
    git_repo
    run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls auspex-agent)" -eq 1 ]
    grep -qF 'Also seen' "$BATS_TEST_TMPDIR/agent-input.md"
    grep -qF 'herdr-desktop.service' "$BATS_TEST_TMPDIR/agent-input.md"
}

@test "R2: 4 trigger lines of different kinds for 1 fault give 1 agent call and 1 report" {
    hypr_fault
    git_repo
    run auspex heal kick apply:7
    run auspex heal kick undo:6
    run auspex heal kick theme:avgvr
    run auspex heal kick unit-failed:herdr-desktop.service
    run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls auspex-agent)" -eq 1 ]
    [ "$(find "$(heal_dir)" -name report.md | wc -l)" -eq 1 ]
}

@test "R10: a system-step fault gets 1 prepare and 1 critical notification, no agent; a 2nd run does neither" {
    one_instance sigA $$
    stub_system_steps 1 'FAIL 020-b: bad'
    git_repo
    run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls 'auspex-system-prepare 020-b')" -eq 1 ]
    [ "$(count_calls auspex-agent)" -eq 0 ]
    [ "$(count_calls hyprctl\ -i\ sigA\ reload)" -eq 0 ]
    [ "$(count_calls notify-send)" -eq 1 ]
    grep -qxF 'notify-send --app-name=auspex -u critical auspex: system step 020-b needs you. Run: auspex system apply 020-b' "$BATS_TEST_TMPDIR/calls"
    id="$(auspex-heal check | cut -f1)"
    [ "$(jq -r .state "$(heal_dir)/faults/$id.json")" = system ]
    grep -qF "$id" "$(heal_dir)/$run_dir/report.md"
    AUSPEX_HEAL_NOW=$((1800000000 + 3600)) run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls auspex-system-prepare)" -eq 1 ]
    [ "$(count_calls notify-send)" -eq 1 ]
    [ "$(count_calls auspex-agent)" -eq 0 ]
}

heal_at() {
    AUSPEX_HEAL_NOW=$((1800000000 + $1 * 60)) auspex heal run >/dev/null
}

hypr_fault_json() {
    local id
    id="$(auspex-heal check | cut -f1)"
    cat "$(heal_dir)/faults/$id.json"
}

@test "R8: a fault that never clears: agent at 0 and 40 min, given-up at 80 min with 1 notification, none at 90" {
    hypr_fault
    git_repo
    heal_at 0
    [ "$(count_calls auspex-agent)" -eq 1 ]
    heal_at 10
    [ "$(count_calls auspex-agent)" -eq 1 ]
    heal_at 40
    [ "$(count_calls auspex-agent)" -eq 2 ]
    before="$(count_calls notify-send)"
    heal_at 80
    [ "$(count_calls auspex-agent)" -eq 2 ]
    [ "$(count_calls notify-send)" -eq $((before + 1)) ]
    grep -qF 'notify-send --app-name=auspex -u critical auspex stopped trying: ' "$BATS_TEST_TMPDIR/calls"
    [ "$(hypr_fault_json | jq -r .state)" = given-up ]
    heal_at 90
    [ "$(count_calls auspex-agent)" -eq 2 ]
    [ "$(count_calls notify-send)" -eq $((before + 1)) ]
}

@test "fault json: has first_seen, last_seen, attempts and state" {
    hypr_fault
    git_repo
    heal_at 0
    heal_at 10
    json="$(hypr_fault_json)"
    [ "$(jq -r .first_seen <<<"$json")" -eq 1800000000 ]
    [ "$(jq -r .last_seen <<<"$json")" -eq 1800000600 ]
    [ "$(jq -r '.attempts | length' <<<"$json")" -eq 1 ]
    [ "$(jq -r '.attempts[0] | "\(.time) \(.outcome)"' <<<"$json")" = "1800000000 not fixed" ]
    [ "$(jq -r .state <<<"$json")" = open ]
}

@test "daily cap: 7 faults over 7 runs in 1 day give 6 agent calls and 6 agent-starts lines" {
    one_instance sigA $$
    git_repo
    for i in 1 2 3 4 5 6 7; do
        configerrors "[\"equator.lua:1: cannot open s$i.lua\"]"
        heal_at $((i * 60))
    done
    [ "$(count_calls auspex-agent)" -eq 6 ]
    [ "$(wc -l <"$(heal_dir)/agent-starts")" -eq 6 ]
    [ "$(log_count '\tagent\tdaily cap')" -eq 1 ]
    grep -qF 'daily cap' "$BATS_TEST_TMPDIR/calls"
}

@test "daily cap: a start older than 24 h does not count" {
    one_instance sigA $$
    git_repo
    for i in 1 2 3 4 5 6; do
        configerrors "[\"equator.lua:1: cannot open s$i.lua\"]"
        heal_at $((i * 60))
    done
    configerrors '["equator.lua:1: cannot open s7.lua"]'
    heal_at $((25 * 60 + 60))
    [ "$(count_calls auspex-agent)" -eq 7 ]
}

@test "also seen: the report names the other fault" {
    hypr_fault
    echo failed >"$STUB/is-failed/herdr-desktop.service"
    git_repo
    heal_at 0
    [ "$(count_calls auspex-agent)" -eq 1 ]
    grep -qF 'Also seen' "$(heal_dir)/$run_dir/report.md"
    grep -qF 'herdr-desktop.service' "$(heal_dir)/$run_dir/report.md"
}

@test "own kick: an apply line for a generation the agent made gives no 2nd pass" {
    hypr_fault
    git_repo
    mkdir -p "$AUSPEX_STATE/generations/0004"
    echo 5 >"$STUB/agent-makes-gen"
    heal_at 0
    [ "$(count_calls auspex-agent)" -eq 1 ]
    [ ! -e "$(heal_dir)/$run_dir-2" ]
    [ "$(count_calls auspex-check-system-steps)" -eq 1 ]
    refute_grep 'apply:5' "$(heal_dir)/triggers"
}

@test "own kick: an apply line for another generation stays and gives 1 more pass" {
    hypr_fault
    git_repo
    mkdir -p "$AUSPEX_STATE/generations/0004"
    echo 5 >"$STUB/agent-makes-gen"
    mkdir -p "$(heal_dir)"
    printf 'x\tapply:4\n' >"$(heal_dir)/triggers.later"
    # shellcheck disable=SC2016 # the stub expands $AUSPEX_STATE
    stub_system_steps_script 'cat "$AUSPEX_STATE/heal/triggers.later" >>"$AUSPEX_STATE/heal/triggers" 2>/dev/null; rm -f "$AUSPEX_STATE/heal/triggers.later"; echo ok'
    heal_at 0
    [ -d "$(heal_dir)/$run_dir-2" ]
    grep -qxP 'x\tapply:4' "$(heal_dir)/$run_dir-2/triggers"
    refute_grep 'apply:5' "$(heal_dir)/$run_dir-2/triggers"
}

@test "extra pass: a hypr-reload line written during the run gives exactly 1 more pass" {
    one_instance sigA $$
    # shellcheck disable=SC2016 # the stub expands $AUSPEX_STATE
    stub_system_steps_script 'printf "x\thypr-reload\n" >>"$AUSPEX_STATE/heal/triggers"; echo "FAIL 020-b: bad"; exit 1'
    heal_at 0
    [ "$(count_calls auspex-check-system-steps)" -eq 2 ]
    grep -qxP 'x\thypr-reload' "$(heal_dir)/$run_dir-2/triggers"
    [ "$(grep -cP "\t$run_dir-2\t" "$(heal_dir)/heal.log")" -eq 1 ]
}

@test "recursion: with AUSPEX_HEAL_RUN set, heal run exits 0 and calls no agent" {
    hypr_fault
    git_repo
    AUSPEX_HEAL_RUN=x run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls auspex-agent)" -eq 0 ]
    [ "$(count_calls auspex-check-system-steps)" -eq 0 ]
}

agent_outcome() {
    jq -r '.attempts[-1].outcome' "$(heal_dir)"/faults/"$1".json
}

@test "R11: a stub that prints RESULT: fixed but leaves the fault gives not fixed" {
    hypr_fault
    git_repo
    echo 'RESULT: fixed' >"$STUB/agent-output"
    run auspex heal run
    [ "$status" -eq 0 ]
    id="$(cut -f1 "$(heal_dir)/$run_dir/probe-before.txt")"
    [ "$(agent_outcome "$id")" = "not fixed" ]
    grep -q "^$id"$'\t' "$(heal_dir)/$run_dir/$id/probe-after.txt"
}

@test "R11: a stub that clears the fault but adds a new unit-failed fault gives not fixed" {
    one_instance sigA $$
    echo failed >"$STUB/is-failed/herdr-desktop.service"
    git_repo
    touch "$STUB/agent-clears"
    echo auspex-update-check.service >"$STUB/agent-new-fault"
    run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls auspex-agent)" -eq 1 ]
    id="$(cut -f1 "$(heal_dir)/$run_dir/probe-before.txt")"
    [ "$(agent_outcome "$id")" = "not fixed" ]
    refute_grep "^$id" "$(heal_dir)/$run_dir/$id/probe-after.txt"
    grep -q $'\tauspex-update-check.service\t' "$(heal_dir)/$run_dir/$id/probe-after.txt"
}

@test "R11: a stub that clears the fault gives fixed, with the check run before and after" {
    hypr_fault
    git_repo
    touch "$STUB/agent-clears"
    run auspex heal run
    [ "$status" -eq 0 ]
    id="$(cut -f1 "$(heal_dir)/$run_dir/probe-before.txt")"
    [ "$(agent_outcome "$id")" = fixed ]
    [ -f "$(heal_dir)/$run_dir/$id/probe-after.txt" ]
    [ "$(count_calls heal-check-stub)" -eq 2 ]
    [ "$(log_count '\tcheck-before\tpass \([0-9]+ s\)$')" -eq 1 ]
    [ "$(log_count '\tcheck-after\tpass \([0-9]+ s\)$')" -eq 1 ]
    [ "$(log_count '\tundo\t')" -eq 0 ]
}

@test "R11: a check that passed before and fails after gives not fixed" {
    hypr_fault
    git_repo
    touch "$STUB/agent-clears" "$STUB/agent-breaks-check"
    run auspex heal run
    [ "$status" -eq 0 ]
    id="$(cut -f1 "$(heal_dir)/$run_dir/probe-before.txt")"
    [ "$(agent_outcome "$id")" = "not fixed" ]
    [ "$(log_count '\tcheck-after\tfail ')" -eq 1 ]
}

@test "R11: a check that failed before and fails after does not block fixed" {
    hypr_fault
    git_repo
    echo 1 >"$STUB/check-rc"
    touch "$STUB/agent-clears"
    run auspex heal run
    [ "$status" -eq 0 ]
    id="$(cut -f1 "$(heal_dir)/$run_dir/probe-before.txt")"
    [ "$(agent_outcome "$id")" = fixed ]
}

apply_repo() {
    cp -a "$AUSPEX_REPO/tests/fixtures/apply/repo/." "$AUSPEX/"
    mkdir -p "$AUSPEX/migrations" "$AUSPEX/hooks/post-apply.d" \
        "$AUSPEX/hooks/post-undo.d" "$AUSPEX/hooks/post-system-step.d" \
        "$AUSPEX/hooks/theme-set.d"
    make_fake snapper 'exit 1'
    make_fake makoctl
    make_fake pgrep 'exit 1'
    export GIT_AUTHOR_NAME=auspex-test GIT_AUTHOR_EMAIL=test@example.invalid
    export GIT_COMMITTER_NAME=auspex-test GIT_COMMITTER_EMAIL=test@example.invalid
    git -C "$AUSPEX" init -q -b main
    git -C "$AUSPEX" add -A
    git -C "$AUSPEX" commit -q -m fixture
    "$AUSPEX/bin/auspex" apply --reason base >/dev/null
    rm -f "$(heal_dir)/triggers"
}

last_gen() {
    find "$AUSPEX_STATE/generations" -mindepth 1 -maxdepth 1 -name '[0-9]*' | sort | tail -1
}

@test "R12: a failed fix is undone: undo generation, revert commit, no tree change, patch saved" {
    hypr_fault
    apply_repo
    head="$(git -C "$AUSPEX" rev-parse HEAD)"
    echo 'heal %id|config/app/app.conf|a=2' >"$STUB/agent-commits"
    touch "$STUB/agent-applies"
    printf '%s\n' 'config/tree/one.txt|one changed' 'notes.txt|new' >"$STUB/agent-dirty"
    run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(cat "$BATS_TEST_TMPDIR/agent-apply.rc")" -eq 0 ]
    id="$(cut -f1 "$(heal_dir)/$run_dir/probe-before.txt")"
    [ "$(agent_outcome "$id")" = "not fixed" ]
    [ "$(basename "$(last_gen)")" = 0003 ]
    [ "$(jq -r .kind "$(last_gen)/meta.json")" = undo ]
    [ "$(cat "$HOME/.config/app/app.conf")" = a=1 ]
    [ "$(git -C "$AUSPEX" log -1 --format=%s)" = "Revert \"heal $id\"" ]
    [ -z "$(git -C "$AUSPEX" diff "$head")" ]
    [ -z "$(git -C "$AUSPEX" status --porcelain)" ]
    grep -qx '+a=2' "$(heal_dir)/$run_dir/$id/agent.patch"
    grep -qx '+one changed' "$(heal_dir)/$run_dir/$id/agent.patch"
    [ "$(jq -r '.attempts[-1].undo' "$(heal_dir)/faults/$id.json")" = undone ]
    [ "$(log_count '\tundo\tundone$')" -eq 1 ]
    grep -q "Agent: not fixed, undone" "$(heal_dir)/$run_dir/report.md"
    [ "$(count_calls notify-send)" -eq 1 ]
    grep -qE '^notify-send --app-name=auspex -u critical auspex could not fix: .*\. Its change is undone and reverted\. Report: auspex heal log$' \
        "$BATS_TEST_TMPDIR/calls"
}

@test "R12 guard: an operator commit during the agent gives no undo, no revert and not undone" {
    hypr_fault
    apply_repo
    printf '%s\n' 'heal %id|config/app/app.conf|a=2' 'tweak kv|config/kv/owned.kv|x=2' >"$STUB/agent-commits"
    touch "$STUB/agent-applies"
    run auspex heal run
    [ "$status" -eq 0 ]
    id="$(cut -f1 "$(heal_dir)/$run_dir/probe-before.txt")"
    [ "$(agent_outcome "$id")" = "not fixed" ]
    [ "$(basename "$(last_gen)")" = 0002 ]
    [ "$(jq -r .kind "$(last_gen)/meta.json")" = apply ]
    [ "$(git -C "$AUSPEX" log -1 --format=%s)" = "tweak kv" ]
    [ "$(cat "$HOME/.config/app/app.conf")" = a=2 ]
    grep -qx '+a=2' "$(heal_dir)/$run_dir/$id/agent.patch"
    [ "$(jq -r '.attempts[-1].undo' "$(heal_dir)/faults/$id.json")" = "not undone" ]
    [ "$(log_count '\tundo\tnot undone$')" -eq 1 ]
    grep -qE '^notify-send --app-name=auspex -u critical auspex could not fix: .*\. Not undone: you changed the repo during the attempt\. Report: auspex heal log$' \
        "$BATS_TEST_TMPDIR/calls"
}

@test "R12 abort: a revert conflict leaves no revert in progress and gives not undone" {
    hypr_fault
    apply_repo
    printf '%s\n' 'heal %id|config/app/app.conf|a=2' 'heal other|config/app/app.conf|a=3' >"$STUB/agent-commits"
    run auspex heal run
    [ "$status" -eq 0 ]
    id="$(cut -f1 "$(heal_dir)/$run_dir/probe-before.txt")"
    [ "$(agent_outcome "$id")" = "not fixed" ]
    [ ! -e "$AUSPEX/.git/REVERT_HEAD" ]
    [ ! -e "$AUSPEX/.git/sequencer" ]
    [ "$(git -C "$AUSPEX" log -1 --format=%s)" = "heal other" ]
    [ -z "$(git -C "$AUSPEX" status --porcelain)" ]
    [ "$(cat "$AUSPEX/config/app/app.conf")" = a=3 ]
    grep -qx '+a=3' "$(heal_dir)/$run_dir/$id/agent.patch"
    [ "$(jq -r '.attempts[-1].undo' "$(heal_dir)/faults/$id.json")" = "not undone" ]
}

@test "R9: a fixed heal keeps 1 heal commit with only the changed file, and nothing pushes" {
    hypr_fault
    apply_repo
    real_git="$(command -v git)"
    make_fake git "for a in \"\$@\"; do [[ \"\$a\" == push ]] && printf '%s\n' \"\$*\" >>\"\$TEST_TMP/push.log\"; done
exec $real_git \"\$@\""
    : >"$TEST_TMP/push.log"
    head="$(git -C "$AUSPEX" rev-parse HEAD)"
    echo 'heal %id: point app at a=2|config/app/app.conf|a=2' >"$STUB/agent-commits"
    touch "$STUB/agent-clears"
    run auspex heal run
    [ "$status" -eq 0 ]
    id="$(cut -f1 "$(heal_dir)/$run_dir/probe-before.txt")"
    [ "$(agent_outcome "$id")" = fixed ]
    [ -s "$CALLS/git" ]
    [[ "$(git -C "$AUSPEX" log -1 --format=%s)" == "heal $id"* ]]
    [ "$(git -C "$AUSPEX" rev-list --count "$head..HEAD")" -eq 1 ]
    [ "$(git -C "$AUSPEX" show --name-only --format= HEAD)" = config/app/app.conf ]
    [ ! -s "$TEST_TMP/push.log" ]
    grep -qE "^notify-send --app-name=auspex -u normal auspex fixed: .*\. Changed: config/app/app.conf \(commit heal $id\)\. Undo: auspex undo$" \
        "$BATS_TEST_TMPDIR/calls"
    grep -q "Changed: config/app/app.conf" "$(heal_dir)/$run_dir/report.md"
}

@test "notify fallback: a failed notify-send writes the text to the journal with logger -t auspex-heal" {
    hypr_fault
    printf '[""]\n' >"$STUB/configerrors-after-reload.json"
    git_repo
    touch "$STUB/notify-fail"
    run auspex heal run
    [ "$status" -eq 0 ]
    [ "$(count_calls notify-send)" -eq 1 ]
    grep -qxF "logger -t auspex-heal auspex fixed: equator.lua: $hypr_error. Reloaded Hyprland." "$BATS_TEST_TMPDIR/calls"
}

@test "report: the agent's RESULT and CHANGED lines go into report.md" {
    hypr_fault
    git_repo
    printf '%s\n' 'some talk' 'RESULT: fixed the config' 'CHANGED: config/hypr/x.lua' >"$STUB/agent-output"
    run auspex heal run
    [ "$status" -eq 0 ]
    grep -qx '  - RESULT: fixed the config' "$(heal_dir)/$run_dir/report.md"
    grep -qx '  - CHANGED: config/hypr/x.lua' "$(heal_dir)/$run_dir/report.md"
    refute_grep 'some talk' "$(heal_dir)/$run_dir/report.md"
}

@test "status: says on, the next run, 1 open fault with its attempts, and the last outcomes" {
    hypr_fault
    git_repo
    printf '%s\n' 'Fri 2027-01-15 08:30:00 UTC 29min left Fri 2027-01-15 08:00:00 UTC 0s ago auspex-heal.timer auspex-heal.service' >"$STUB/timers"
    auspex heal run >/dev/null
    id="$(auspex-heal check | cut -f1)"
    run auspex heal status
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "self-heal: on" ]
    [ "${lines[1]}" = "next run: Fri 2027-01-15 08:30:00 UTC" ]
    [ "$(grep -c "^  $id  open  attempts: 1$" <<<"$output")" -eq 1 ]
    grep -qE "^  .* $run_dir $id agent " <<<"$output"
}

@test "status: says off with the reason, and unknown when list-timers fails" {
    run auspex heal off --reason "testing a theme"
    touch "$STUB/systemctl-fail"
    run auspex heal status
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "self-heal: off (testing a theme)" ]
    [ "${lines[1]}" = "next run: unknown" ]
    grep -q '^systemctl --user list-timers auspex-heal.timer' "$BATS_TEST_TMPDIR/calls"
}

@test "log: prints the newest report, and log 1 prints the run before it" {
    mkdir -p "$(heal_dir)/20270114T080000Z" "$(heal_dir)/20270115T080000Z" "$(heal_dir)/faults"
    echo 'older report' >"$(heal_dir)/20270114T080000Z/report.md"
    echo 'newer report' >"$(heal_dir)/20270115T080000Z/report.md"
    run auspex heal log
    [ "$status" -eq 0 ]
    [ "$output" = 'newer report' ]
    run auspex heal log 1
    [ "$status" -eq 0 ]
    [ "$output" = 'older report' ]
    run auspex heal log 2
    [ "$status" -ne 0 ]
    run auspex heal log x
    [ "$status" -eq 2 ]
}

@test "log: after a failed run, prints the report with the fault id" {
    hypr_fault
    git_repo
    auspex heal run >/dev/null
    id="$(auspex-heal check | cut -f1)"
    run auspex heal log
    [ "$status" -eq 0 ]
    grep -qF "$id" <<<"$output"
}

@test "fixed comes back: fixed at t=0, back at t=60 gives 1 failed attempt" {
    hypr_fault
    git_repo
    touch "$STUB/agent-clears"
    heal_at 0
    [ "$(jq -r .state "$(heal_dir)"/faults/*.json)" = fixed ]
    rm -f "$STUB/agent-clears"
    hypr_fault
    heal_at 60
    json="$(hypr_fault_json)"
    [ "$(jq '[.attempts[] | select(.outcome == "came back")] | length' <<<"$json")" -eq 1 ]
}
