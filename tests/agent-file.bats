#!/usr/bin/env bats

load test_helper

setup() {
    auspex_test_setup
    AGENT_FILE="$AUSPEX/CLAUDE.md"
    NAMES="$TEST_TMP/names"
    auspex commands --json | jq -r '.[].name' >"$NAMES"
}

teardown() {
    auspex_test_teardown
}

spans() {
    grep -o '`[^`]*`' "$1" | tr -d '`' || true
}

command_words() {
    local word words=()
    for word in $1; do
        [[ "$word" == --* ]] || words+=("$word")
    done
    printf '%s\n' "${words[*]}"
}

expand_alternatives() {
    local before="${1%%|*}" after="${1#*|}"
    if [[ "$1" != *'|'* ]]; then
        printf '%s\n' "$1"
        return
    fi
    local prefix="${before%"${before##* }"}" tail=""
    [[ "$after" == *' '* ]] && tail=" ${after#* }" && after="${after%% *}"
    local alt
    for alt in "${before##* }" ${after//|/ }; do
        printf '%s%s%s\n' "$prefix" "$alt" "$tail"
    done
}

is_command_or_group() {
    awk -v name="$1" '$0 == name || index($0, name " ") == 1 { found = 1 }
        END { exit !found }' "$NAMES"
}

command_errors() {
    local span words name
    while IFS= read -r span; do
        [[ "$span" == "auspex "* ]] || continue
        words="$(command_words "${span#auspex }")"
        while IFS= read -r name; do
            is_command_or_group "$name" || printf 'no command: %s\n' "$span"
        done < <(expand_alternatives "$words")
    done < <(spans "$1")
}

path_errors() {
    local span
    while IFS= read -r span; do
        [[ "$span" == */* && "$span" != *' '* ]] || continue
        [[ -e "$AUSPEX/$span" ]] || printf 'no path: %s\n' "$span"
    done < <(spans "$1")
}

@test "CLAUDE.md exists and has 60 lines or fewer" {
    [ -f "$AGENT_FILE" ]
    [ "$(wc -l <"$AGENT_FILE")" -le 60 ]
}

@test "each auspex span is a command name or a group" {
    run command_errors "$AGENT_FILE"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "the command check rejects a command that does not exist" {
    printf 'Run `auspex audio|nosuch` and `auspex frobnicate --json`.\n' >"$TEST_TMP/bad.md"
    run command_errors "$TEST_TMP/bad.md"
    [[ "$output" == *"no command: auspex audio|nosuch"* ]]
    [[ "$output" == *"no command: auspex frobnicate --json"* ]]
    [ "${#lines[@]}" -eq 2 ]
}

@test "each backticked repo path exists" {
    run path_errors "$AGENT_FILE"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
}

@test "the path check rejects a path that does not exist" {
    printf 'Read `bin/` and `docs/nosuch.md`.\n' >"$TEST_TMP/bad.md"
    run path_errors "$TEST_TMP/bad.md"
    [ "$output" = "no path: docs/nosuch.md" ]
}

@test "sudo appears only in the sentence never run sudo" {
    run grep -io 'sudo' "$AGENT_FILE"
    local all="${#lines[@]}"
    run grep -io 'never run sudo' "$AGENT_FILE"
    [ "$all" -eq "${#lines[@]}" ]
}
