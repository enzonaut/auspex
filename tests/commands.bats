#!/usr/bin/env bats

load test_helper

setup() {
    auspex_test_setup
    make_repo_copy
    FIXTURES="$BATS_TEST_DIRNAME/fixtures/commands"
}

# add_fixture <fixture>: install tests/fixtures/commands/<fixture> as
# bin/auspex-zz-yy.
add_fixture() {
    cp "$FIXTURES/$1" "$AUSPEX/bin/auspex-zz-yy"
    chmod +x "$AUSPEX/bin/auspex-zz-yy"
}

teardown() {
    auspex_test_teardown
}

@test "--check passes on the repo commands" {
    AUSPEX="$AUSPEX_REPO" run "$AUSPEX_REPO/bin/auspex" commands --check
    [ "$status" -eq 0 ]
}

@test "--check fails on a command that is not executable" {
    add_command auspex-zz
    chmod -x "$AUSPEX/bin/auspex-zz"
    run auspex commands --check
    [ "$status" -eq 1 ]
    [[ "$output" == *"auspex-zz"*"not executable"* ]]
}

@test "--check fails on each missing header" {
    local key
    for key in summary args level requires-sudo effect example; do
        add_command auspex-zz
        sed -i "/^# auspex:$key=/d" "$AUSPEX/bin/auspex-zz"
        run auspex commands --check
        [ "$status" -eq 1 ]
        [[ "$output" == *"auspex-zz"*"auspex:$key"* ]]
    done
}

@test "--check fails on a bad level or sudo value" {
    add_command auspex-zz 4
    run auspex commands --check
    [ "$status" -eq 1 ]
    [[ "$output" == *"auspex:level"* ]]

    add_command auspex-zz 1
    sed -i 's/^# auspex:requires-sudo=false/# auspex:requires-sudo=maybe/' "$AUSPEX/bin/auspex-zz"
    run auspex commands --check
    [ "$status" -eq 1 ]
    [[ "$output" == *"auspex:requires-sudo"* ]]
}

@test "--check fails when 2 commands route to the same words" {
    add_command auspex-zz-yy
    add_command auspex-zz_yy
    run auspex commands --check
    [ "$status" -eq 1 ]
    [[ "$output" == *"collision"* ]]
}

@test "--check fails on a command that the router cannot reach" {
    add_command auspex-help
    run auspex commands --check
    [ "$status" -eq 1 ]
    [[ "$output" == *"auspex-help"* ]]
}

@test "--markdown lists every command in a table" {
    add_command auspex-zz-yy 2
    run auspex commands --markdown
    [ "$status" -eq 0 ]
    [[ "${lines[0]}" == "| Command | Args | Level | Effect | Sudo | Summary |" ]]
    # shellcheck disable=SC2016 # The backticks are Markdown, not a command.
    [[ "$output" == *'| `auspex zz yy` | `[<x>]` | 2 | read | false | Test command auspex-zz-yy |'* ]]
    local f n
    for f in "$AUSPEX"/bin/auspex-*; do
        n="${f##*/auspex-}"
        [[ "$output" == *"\`auspex ${n//-/ }\`"* ]]
    done
}

@test "--markdown escapes a pipe in the args" {
    add_command auspex-zz
    sed -i 's/^# auspex:args=.*/# auspex:args=[--a | --b]/' "$AUSPEX/bin/auspex-zz"
    run auspex commands --markdown
    [[ "$output" == *'`[--a \| --b]`'* ]]
}

@test "an unknown option exits 2" {
    run auspex commands --nope
    [ "$status" -eq 2 ]
}

@test "--check fails on a bad effect value" {
    add_command auspex-zz
    sed -i 's/^# auspex:effect=read/# auspex:effect=write/' "$AUSPEX/bin/auspex-zz"
    run auspex commands --check
    [ "$status" -eq 1 ]
    [[ "$output" == *"bad value auspex:effect=write"* ]]
}

@test "--check fails on a command with no effect header" {
    add_fixture no-effect
    run auspex commands --check
    [ "$status" -eq 1 ]
    [[ "$output" == *"auspex-zz-yy: missing header # auspex:effect="* ]]
}

@test "--check fails on a command with no example header" {
    add_fixture no-example
    run auspex commands --check
    [ "$status" -eq 1 ]
    [[ "$output" == *"auspex-zz-yy: missing header # auspex:example="* ]]
}

@test "--check fails on an example of another command" {
    add_fixture other-example
    run auspex commands --check
    [ "$status" -eq 1 ]
    [[ "$output" == *'auspex-zz-yy: example does not start with "auspex zz yy": auspex zz'* ]]
}

@test "--check fails on prompt=true on a read command" {
    add_fixture prompt-read
    run auspex commands --check
    [ "$status" -eq 1 ]
    [[ "$output" == *"auspex-zz-yy: auspex:prompt=true needs auspex:effect=change"* ]]
}

@test "--check passes on prompt=true on a change command, with a hyphen example" {
    add_fixture prompt-change
    run auspex commands --check
    [ "$status" -eq 0 ]
}

@test "--markdown shows a prompt command as change (prompt)" {
    add_fixture prompt-change
    run auspex commands --markdown
    [ "$status" -eq 0 ]
    # shellcheck disable=SC2016 # The backticks are Markdown, not a command.
    [[ "$output" == *'| `auspex zz yy` | `[--dry-run]` | 2 | change (prompt) | false |'* ]]
}

@test "auspex_header_all prints every example in file order" {
    # shellcheck source-path=SCRIPTDIR source=../lib/common.sh
    source "$AUSPEX/lib/common.sh"
    run auspex_header_all "$FIXTURES/prompt-change" example
    [ "$status" -eq 0 ]
    [ "${#lines[@]}" -eq 2 ]
    [ "${lines[0]}" = "auspex zz yy --dry-run" ]
    [ "${lines[1]}" = "auspex zz-yy" ]
}

@test "--json lists every repo command with the 11 keys" {
    AUSPEX="$AUSPEX_REPO" run "$AUSPEX_REPO/bin/auspex" commands --json
    [ "$status" -eq 0 ]
    local count
    count="$(find "$AUSPEX_REPO/bin" -maxdepth 1 -name 'auspex-*' | wc -l)"
    [ "$(jq length <<<"$output")" -eq "$count" ]
    jq -e 'all(.[]; keys == ["args","command","effect","examples","file","group","level","name","prompt","sudo","summary"])' <<<"$output"
    jq -e 'all(.[]; .effect == "read" or .effect == "change")' <<<"$output"
    jq -e 'all(.[]; (.examples | length) > 0)' <<<"$output"
    jq -e 'all(.[]; .command == "auspex " + .name and (.level | type) == "number")' <<<"$output"
    jq -e '. == sort_by(.name)' <<<"$output"
}

@test "--json gives the fields of 1 command" {
    add_fixture prompt-change
    run auspex commands --json
    [ "$status" -eq 0 ]
    jq -e '.[] | select(.name == "zz yy") | . == {
        name: "zz yy", command: "auspex zz yy", file: "bin/auspex-zz-yy",
        group: "zz", summary: "Test command that asks before it changes the desktop",
        args: "[--dry-run]", level: 2, sudo: false, effect: "change", prompt: true,
        examples: ["auspex zz yy --dry-run", "auspex zz-yy"]}' <<<"$output"
}

@test "--json with no jq exits 3" {
    local tool nojq="$TEST_TMP/nojq"
    mkdir -p "$nojq"
    for tool in bash dirname readlink; do
        ln -s "$(command -v "$tool")" "$nojq/$tool"
    done
    PATH="$nojq" run "$AUSPEX_REPO/bin/auspex-commands" --json
    [ "$status" -eq 3 ]
    [[ "$output" == *"jq is missing; run step 030-auspex-tools"* ]]
}

@test "--json --markdown exits 2" {
    run auspex commands --json --markdown
    [ "$status" -eq 2 ]
}
