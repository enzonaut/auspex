#!/usr/bin/env bats

load test_helper

setup() {
    auspex_test_setup
    make_repo_copy
    cp -a "$AUSPEX_REPO/agent" "$AUSPEX_REPO/claude" "$AUSPEX_REPO/config" "$AUSPEX_REPO/manifest" "$AUSPEX_REPO/system" "$AUSPEX_REPO/systemd" "$AUSPEX_REPO/templates" "$AUSPEX_REPO/themes" "$AUSPEX/"
    AGENT="$AUSPEX/claude/agent-settings.json"
    mkdir -p "$HOME/.claude"
    printf '{"permissions":{"allow":["Bash(ls*)"]}}\n' >"$HOME/.claude/settings.json"
}

teardown() {
    auspex_test_teardown
}

# add_prompt_command <name>: add bin/<name>, a level 2 change command with prompt=true.
add_prompt_command() {
    local name="$1" words="${1#auspex-}"
    cat >"$AUSPEX/bin/$name" <<EOF
#!/usr/bin/env bash
# auspex:summary=Test prompt command $name
# auspex:args=[<x>]
# auspex:level=2
# auspex:requires-sudo=false
# auspex:effect=change
# auspex:prompt=true
# auspex:example=auspex ${words//-/ }
echo "$name \$*"
EOF
    chmod +x "$AUSPEX/bin/$name"
}

# agent_rules <jq filter>: change claude/agent-settings.json in the repo copy.
agent_rules() {
    jq --indent 2 "$1" "$AGENT" >"$TEST_TMP/agent.json"
    mv "$TEST_TMP/agent.json" "$AGENT"
}

@test "a prompt command with an ask rule and no allow rule passes" {
    add_prompt_command auspex-audio-volume
    run "$AUSPEX/bin/auspex-check-permissions"
    [ "$status" -eq 0 ]
    [ "$output" = "permissions ok" ]
}

@test "a prompt command covered by a group allow rule fails" {
    add_prompt_command auspex-audio-volume
    agent_rules '.permissions.allow += ["Bash(auspex audio*)"]'
    run "$AUSPEX/bin/auspex-check-permissions"
    [ "$status" -eq 1 ]
    [[ "$output" == *"prompt command 'auspex audio volume' has an allow rule in claude/agent-settings.json"* ]]
}

@test "a prompt command with no ask rule fails" {
    add_prompt_command auspex-zap-set
    run "$AUSPEX/bin/auspex-check-permissions"
    [ "$status" -eq 1 ]
    [[ "$output" == *"prompt command 'auspex zap set' has no ask rule in claude/agent-settings.json"* ]]
}

@test "a prompt command allowed in the live settings fails" {
    add_prompt_command auspex-audio-volume
    printf '{"permissions":{"allow":["Bash(auspex audio volume*)"]}}\n' >"$HOME/.claude/settings.json"
    run "$AUSPEX/bin/auspex-check-permissions"
    [ "$status" -eq 1 ]
    [[ "$output" == *"level 2 command 'auspex audio volume' has an allow rule in ~/.claude/settings.json"* ]]
}

@test "a read command with an ask rule fails" {
    add_command auspex-audio-list 1
    agent_rules '.permissions.ask += ["Bash(auspex audio list*)"]'
    run "$AUSPEX/bin/auspex-check-permissions"
    [ "$status" -eq 1 ]
    [[ "$output" == *"read command 'auspex audio list' has an ask rule in claude/agent-settings.json"* ]]
}
