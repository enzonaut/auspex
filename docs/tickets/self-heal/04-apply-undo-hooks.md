# 04 Post-apply and post-undo kick hooks

<!-- horch-ticket: 1 -->
**Persona:** primary `sonnet-feature`
**Kind:** feature
**Review:** light
**Check:** `bats tests/heal-hooks.bats`
**Own:** `hooks/post-apply.d/90-heal-kick`, `hooks/post-undo.d/90-heal-kick`, `tests/heal-hooks.bats`
**Do not touch:** `lib/heal.sh`, `bin/`, `hooks/post-apply.d/10-reload-hyprland`, `hooks/post-apply.d/20-systemd-user`, `hooks/post-apply.d/30-mako`, `hooks/post-apply.d/40-kglobalaccel`, `hooks/post-undo.d/40-kglobalaccel`, `systemd/`, `manifest/`, `claude/`, `agent/`, `config/`, `system/`, `themes/`, `config/kde/`, `~/.config/`, `~/.local/state/auspex/`, `~/.local/share/Steam/`, `~/.config/lutris/`, `~/.config/heroic/`

## GOAL

After every `auspex apply` the hook `90-heal-kick` runs `auspex heal kick apply:<gen>`. After every `auspex undo` it runs `auspex heal kick undo:<gen>`. The hooks never fail an apply or an undo.

Requirement: R3 (apply and undo kick).

## CONTEXT

- Spec: `docs/specs/self-heal.md` sections 5 and 5.1. If the spec is missing, send BLOCKED.
- A hook gets the generation number as `$1`, as `hooks/post-apply.d/20-systemd-user` does. Read it and look at how `bin/auspex-apply` and `bin/auspex-undo` call the hooks before you write the new ones.
- The hooks are last (`90-`), so `10-reload-hyprland` has run before them.
- They kick also when `AUSPEX_ACTOR=agent`. The heal run drops its own kicks (ticket 08), and a generation that another agent made gets its normal check.
- Call the kick through the repo: `"$AUSPEX/bin/auspex" heal kick apply:"$1"`, as the other hooks find their tools. Check how they find the repo first, and copy that.
- A kick always exits 0 (ticket 02). Add `|| true` so a missing or broken `bin/auspex-heal` cannot fail the apply.
- With `heal/off` or `AUSPEX_HEAL=0`, `auspex heal kick` records nothing (ticket 02). The hook does not need its own test of that, but the R3 accept test checks it end to end.
- Tests: `tests/heal-hooks.bats` is a new file. Use `auspex_test_setup` and `make_fake systemctl` from `tests/test_helper.bash`. Run the real `bin/auspex apply` and `bin/auspex undo` in the temp `HOME` and `AUSPEX_STATE`, as `tests/apply.bats` does. Set `XDG_CURRENT_DESKTOP=Hyprland` and give a fake `hyprctl` whose `instances -j` gives 1 live entry, so the kick does not exit with "not Hyprland".
- **Verify at build:** confirm that `bin/auspex-undo` runs `hooks/post-undo.d/*` with the new generation number as `$1`. If it passes another value, write the hook for what it passes and say so in the report.

## PRIOR WORK

Ticket 02 added `auspex heal kick`. The orchestrator adds its summary here.

## STEPS

1. Write the 2 hooks. Check: `shellcheck` on both is clean, and both are executable.
2. Write the R3 accept test. Check: after `bin/auspex apply` in the sandbox, the fake `systemctl` log has `--user start --no-block auspex-heal.service`, and `heal/triggers` has 1 `apply:<n>` line for the new generation.
3. Add the undo test and the off test. Check: after `bin/auspex undo`, `heal/triggers` has 1 `undo:<n>` line. With `heal/off` present, an apply adds no trigger line and no `start` call. A fake `bin/auspex-heal` that exits 1 does not make the apply fail. Then `bats tests/heal-hooks.bats` passes.

## CONSTRAINTS

- Warning: do not run `auspex apply`, `auspex undo`, `systemctl --user` (start, enable, restart or daemon-reload), `hyprctl dispatch`, a real `claude` or `auspex-agent` session, or sudo. Run `bin/auspex apply` and `bin/auspex undo` only inside `auspex_test_setup`.
- No new package. No new resident process. No KDE change.
- Keep `tests/hooks.bats`, `tests/apply.bats` and all other bats tests green.

## DONE WHEN

- `bats tests/heal-hooks.bats`, `bin/auspex check kde-untouched` and `bin/auspex check --no-display` pass.
- `git diff --name-only` of the branch shows only paths in **Own**.

## REPORT

- `horch ledger progress` after steps 1 and 3.
- The `horch ledger done` summary gives the result of the verify item.
