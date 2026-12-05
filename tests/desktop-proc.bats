#!/usr/bin/env bats
load test_helper
bats_require_minimum_version 1.5.0

FIX="$BATS_TEST_DIRNAME/fixtures/desktop"

setup() {
    auspex_test_setup
    export AUSPEX_PROC="$FIX/proc-a"
    export AUSPEX_PROC_AFTER="$FIX/proc-b"
    export AUSPEX_PROC_NOSLEEP=1
    export AUSPEX_PROC_INTERVAL=1
    make_fake getconf 'echo 100'
    # shellcheck disable=SC2016 # The fake expands $2 at run time.
    make_fake getent 'case "$2" in
0) echo "root:x:0:0::/root:/bin/bash" ;;
1000) echo "lordvader:x:1000:1000::/home/lordvader:/bin/bash" ;;
*) exit 2 ;;
esac'
}

teardown() { auspex_test_teardown; }

top() { run "$AUSPEX/bin/auspex-proc-top" "$@"; }

names() { jq -r '.processes[].name' <<<"$output" | paste -sd, -; }

@test "proc top: --by ram sorts by VmRSS and is the default" {
    top --json
    [ "$status" -eq 0 ]
    [ "$(names)" = "firefox,Web) Content,systemd,bash" ]
    [ "$(jq -r .by <<<"$output")" = ram ]
    [ "$(jq -r '.processes[0].ram_mib' <<<"$output")" = 512 ]
    [ "$(jq -r '.processes[1].ram_mib' <<<"$output")" = 200 ]
}

@test "proc top: --by cpu uses the deltas from proc-a and proc-b" {
    top --by cpu --json
    [ "$status" -eq 0 ]
    [ "$(names)" = "firefox,Web) Content,bash,systemd" ]
    [ "$(jq -c '[.processes[].cpu]' <<<"$output")" = '[150,25,1,0]' ]
}

@test "proc top: the interval divides the cpu percent" {
    AUSPEX_PROC_INTERVAL=2 top --by cpu --json
    [ "$status" -eq 0 ]
    [ "$(jq -r .interval <<<"$output")" = 2 ]
    [ "$(jq -c '[.processes[].cpu]' <<<"$output")" = '[75,12.5,0.5,0]' ]
}

@test "proc top: a pid missing from proc-b is skipped" {
    top --json
    [ "$status" -eq 0 ]
    [ "$(jq '[.processes[] | select(.pid == 1500)] | length' <<<"$output")" -eq 0 ]
}

@test "proc top: a kernel thread with no VmRSS is skipped" {
    top --by cpu --json
    [ "$status" -eq 0 ]
    [ "$(jq '[.processes[] | select(.pid == 42)] | length' <<<"$output")" -eq 0 ]
}

@test "proc top: user is the getent name or the uid" {
    top --json
    [ "$status" -eq 0 ]
    [ "$(jq -r '.processes[] | select(.pid == 1200) | .user' <<<"$output")" = lordvader ]
    [ "$(jq -r '.processes[] | select(.pid == 1) | .user' <<<"$output")" = root ]
    [ "$(jq -r '.processes[] | select(.pid == 1400) | .user' <<<"$output")" = 54321 ]
}

@test "proc top: --count 3 gives 3 rows" {
    top --count 3 --json
    [ "$status" -eq 0 ]
    [ "$(jq '.processes | length' <<<"$output")" -eq 3 ]
    top --count 3
    [ "$status" -eq 0 ]
    [ "${#lines[@]}" -eq 4 ]
}

@test "proc top: the JSON has the keys by, interval and processes" {
    top --json
    [ "$status" -eq 0 ]
    [ "$(jq -c 'keys' <<<"$output")" = '["by","interval","processes"]' ]
    [ "$(jq -c '.processes[0] | keys' <<<"$output")" = '["cpu","name","pid","ram_mib","user"]' ]
    [ "$(jq -r '.processes[0].pid | type' <<<"$output")" = number ]
}

@test "proc top: text output has the header and aligned rows" {
    top --by cpu
    [ "$status" -eq 0 ]
    [[ "${lines[0]}" =~ ^PID\ +USER\ +CPU%\ +RAM_MIB\ +NAME$ ]]
    [[ "${lines[1]}" =~ ^1200\ +lordvader\ +150\.0\ +512\ +firefox$ ]]
    [[ "${lines[2]}" =~ ^1300\ +lordvader\ +25\.0\ +200\ +Web\)\ Content$ ]]
    [[ "${lines[4]}" =~ ^1\ +root\ +0\.0\ +12\ +systemd$ ]]
}

@test "proc top: --count 0 exits 2" {
    top --count 0
    [ "$status" -eq 2 ]
}

@test "proc top: --count 51 exits 2" {
    top --count 51
    [ "$status" -eq 2 ]
}

@test "proc top: a bad --by exits 2" {
    top --by disk
    [ "$status" -eq 2 ]
}

@test "proc top: a missing option value exits 2" {
    top --count
    [ "$status" -eq 2 ]
}

@test "proc top: an extra argument exits 2" {
    top extra
    [ "$status" -eq 2 ]
}

@test "proc top: a bad interval exits 2" {
    AUSPEX_PROC_INTERVAL=abc top
    [ "$status" -eq 2 ]
}
