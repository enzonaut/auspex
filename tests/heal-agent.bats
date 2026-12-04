#!/usr/bin/env bats
# The heal agent mode of auspex-agent and its settings file.

load test_helper

setup() {
    auspex_test_setup
    unset HYPRLAND_INSTANCE_SIGNATURE AUSPEX_HEAL_RUN
    SETTINGS="$AUSPEX/claude/heal-settings.json"
    INPUT="$TEST_TMP/input.md"
    REPORT="$TEST_TMP/report.md"
    printf 'fault: unit-failed herdr-desktop.service\nline 2 of the input\n' >"$INPUT"
    make_fake claude 'printf "actor=%s run=%s pwd=%s\n" "${AUSPEX_ACTOR:-}" "${AUSPEX_HEAL_RUN:-}" "$PWD"
printf "%s" "${!#}" >"$TEST_TMP/claude-prompt"'
}

teardown() {
    auspex_test_teardown
}

# run_args: put the words of the dry-run "run:" line in the array ARGS.
run_args() {
    local line
    line="$(grep '^run: ' <<<"$output")"
    eval "ARGS=(${line#run: })"
}

# allow_rules / deny_rules: print the rules of heal-settings.json, 1 per line.
allow_rules() { jq -r '.permissions.allow[]' "$SETTINGS"; }
deny_rules() { jq -r '.permissions.deny[]' "$SETTINGS"; }

@test "--heal --dry-run prints the heal command, the env and the repo cwd" {
    run auspex agent --heal --prompt-file "$INPUT" --report "$REPORT" --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"mode: heal"* ]]
    [[ "$output" == *"cwd: $HOME/repos/auspex"* ]]
    [[ "$output" == *"env: AUSPEX_ACTOR=agent"* ]]
    [[ "$output" == *"env: AUSPEX_HEAL_RUN=heal-"* ]]
    [[ "$output" == *"run: claude -p --settings $HOME/.config/auspex/claude/heal-settings.json "* ]]
    [[ "$output" == *"report: $REPORT"* ]]
    refute_grep -e '--disallowedTools' <<<"$output"
}

@test "--heal keeps the run id of the caller" {
    AUSPEX_HEAL_RUN=run-from-caller run auspex agent --heal --prompt-file "$INPUT" --report "$REPORT" --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"env: AUSPEX_HEAL_RUN=run-from-caller"* ]]
}

@test "the heal prompt is heal-prompt.md, a blank line, then the input file" {
    run auspex agent --heal --prompt-file "$INPUT" --report "$REPORT" --dry-run
    [ "$status" -eq 0 ]
    run_args
    [ "${#ARGS[@]}" -eq 5 ]
    [ "${ARGS[0]} ${ARGS[1]} ${ARGS[2]}" = "claude -p --settings" ]
    expected="$(cat "$AUSPEX/agent/heal-prompt.md")"$'\n\n'"$(cat "$INPUT")"
    [ "${ARGS[4]}" = "$expected" ]
}

@test "--heal runs claude in the repo and writes its output to the report" {
    mkdir -p "$HOME/repos/auspex"
    AUSPEX_HEAL_RUN=r1 run auspex agent --heal --prompt-file "$INPUT" --report "$TEST_TMP/out/report.md"
    [ "$status" -eq 0 ]
    [[ "$output" == *"report: $TEST_TMP/out/report.md"* ]]
    grep -qx "actor=agent run=r1 pwd=$HOME/repos/auspex" "$TEST_TMP/out/report.md"
    grep -q 'line 2 of the input' "$TEST_TMP/claude-prompt"
    fake_calls claude | grep -q -e "--settings $HOME/.config/auspex/claude/heal-settings.json"
    refute_grep -e '--disallowedTools' "$CALLS/claude"
}

@test "--heal with no --prompt-file fails" {
    run auspex agent --heal --report "$REPORT" --dry-run
    [ "$status" -ne 0 ]
    [[ "$output" == *"--heal needs --prompt-file"* ]]
}

@test "--heal with no --report fails" {
    run auspex agent --heal --prompt-file "$INPUT" --dry-run
    [ "$status" -ne 0 ]
    [[ "$output" == *"--heal needs --report"* ]]
}

@test "--heal with a prompt file that is not there fails" {
    run auspex agent --heal --prompt-file "$TEST_TMP/none.md" --report "$REPORT" --dry-run
    [ "$status" -ne 0 ]
    [[ "$output" == *"cannot read $TEST_TMP/none.md"* ]]
}

@test "--heal with --headless fails" {
    run auspex agent --heal --headless --prompt-file "$INPUT" --report "$REPORT" --dry-run
    [ "$status" -ne 0 ]
    [[ "$output" == *"use only 1 of --here, --window, --headless and --heal"* ]]
}

@test "--heal with --cwd or --prompt fails" {
    run auspex agent --heal --prompt-file "$INPUT" --report "$REPORT" --cwd /srv --dry-run
    [ "$status" -ne 0 ]
    run auspex agent --heal --prompt-file "$INPUT" --report "$REPORT" --prompt hi --dry-run
    [ "$status" -ne 0 ]
}

@test "--prompt-file with no --heal fails" {
    run auspex agent --headless --prompt hi --prompt-file "$INPUT" --dry-run
    [ "$status" -ne 0 ]
    [[ "$output" == *"--prompt-file works only with --heal"* ]]
}

@test "--headless still cannot edit" {
    run auspex agent --headless --prompt 'list failed units' --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *"run: claude -p --settings $HOME/.config/auspex/claude/headless-settings.json --disallowedTools Edit\\,Write\\,NotebookEdit list\\ failed\\ units"* ]]
    refute_grep -e 'heal-settings' <<<"$output"
}

@test "heal-settings.json denies sudo, system steps, force, adopt, git writes and hyprctl changes" {
    deny_rules >"$TEST_TMP/deny"
    for rule in \
        'Bash(sudo*)' \
        'Bash(auspex system apply*)' \
        'Bash(auspex system undo*)' \
        'Bash(auspex apply* --force*)' \
        'Bash(auspex apply* --adopt*)' \
        'Bash(git * push*)' \
        'Bash(git * add -A*)' \
        'Bash(git * add .*)' \
        'Bash(git * add --all*)' \
        'Bash(git * commit* -a*)' \
        'Bash(git * commit* --amend*)' \
        'Bash(git * reset*)' \
        'Bash(git * checkout*)' \
        'Bash(git * revert*)' \
        'Bash(hyprctl* dispatch*)' \
        'Bash(hyprctl* keyword*)' \
        'Bash(hyprctl* eval*)'; do
        grep -qxF -e "$rule" "$TEST_TMP/deny" || {
            echo "missing deny rule: $rule" >&2
            return 1
        }
    done
}

@test "heal-settings.json allows Edit and Write only in the repo, less its code" {
    allow_rules | grep -E '^(Edit|Write)' >"$TEST_TMP/allow-write"
    [ "$(wc -l <"$TEST_TMP/allow-write")" -eq 2 ]
    refute_grep -v -E '^(Edit|Write)\(~/repos/auspex/' "$TEST_TMP/allow-write"
    deny_rules >"$TEST_TMP/deny"
    for path in \
        '~/repos/auspex/system/**' \
        '~/repos/auspex/packages/**' \
        '~/.config/**' \
        '~/repos/auspex/claude/**' \
        '~/repos/auspex/hooks/**' \
        '~/repos/auspex/bin/**' \
        '~/repos/auspex/lib/**' \
        '~/repos/auspex/agent/**' \
        '~/repos/auspex/.claude/**' \
        '~/repos/auspex/systemd/user/auspex-heal*'; do
        for tool in Edit Write; do
            grep -qxF -e "$tool($path)" "$TEST_TMP/deny" || {
                echo "missing deny rule: $tool($path)" >&2
                return 1
            }
        done
    done
}

@test "heal-settings.json allows only the configerrors, reload and instances hyprctl forms" {
    allow_rules | grep '^Bash(hyprctl' >"$TEST_TMP/hypr"
    [ -s "$TEST_TMP/hypr" ]
    refute_grep -v -E '^Bash\(hyprctl (-i \* (-j )?)?(configerrors|reload|instances)\*\)$' "$TEST_TMP/hypr"
    refute_grep -xF -e 'Bash(hyprctl -i *)' "$TEST_TMP/hypr"
    refute_grep -E '^Bash\(hyprctl -i \*\*?\)$' "$TEST_TMP/hypr"
}

@test "heal-settings.json allows only the heal commit form" {
    allow_rules | grep -E '^Bash\(git.* commit' >"$TEST_TMP/commit"
    [ "$(cat "$TEST_TMP/commit")" = 'Bash(git -C ~/repos/auspex commit -m "heal *)' ]
}

@test "heal-settings.json restarts only the units of the probe list, each by exact name" {
    allow_rules | grep '^Bash(systemctl --user restart' >"$TEST_TMP/restart"
    refute_grep -F '*' "$TEST_TMP/restart"
    source "$AUSPEX/lib/common.sh"
    source "$AUSPEX/lib/heal.sh"
    heal_units | sed 's/.*/Bash(systemctl --user restart &)/' >"$TEST_TMP/units"
    diff "$TEST_TMP/units" "$TEST_TMP/restart"
}

@test "auspex system apply refuses AUSPEX_ACTOR=agent and calls no sudo" {
    make_fake sudo 'exit 0'
    run env AUSPEX_ACTOR=agent auspex system apply x
    [ "$status" -ne 0 ]
    [[ "$output" == *"refuses to run with AUSPEX_ACTOR=agent"* ]]
    [ -z "$(fake_calls sudo)" ]
}
