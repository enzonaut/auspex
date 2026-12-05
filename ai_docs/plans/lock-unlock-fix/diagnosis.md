# Lock screen unlock: diagnosis

Ticket: `ai_docs/plans/lock-unlock-fix/ticket.md` (T-2).
Versions: hyprlock 0.9.7-2, Hyprland 0.57.2-1, pam 1.7.3-1.
Source read: hyprlock 0.9.7 (`src/core/hyprlock.cpp`, `src/auth/Pam.cpp`,
`src/auth/Auth.cpp`, `src/renderer/widgets/PasswordInputField.cpp`,
`src/config/ConfigManager.cpp`).

## Cause

The cause is proven with the journal and the source. It is a chain of four parts.

1. **hyprlock drops keys during the PAM check.** `CHyprlock::onKey`
   (hyprlock.cpp:633) returns early while `g_pAuth->checkWaiting()` is true.
   `checkWaiting` is `m_bBlockInput || waitingForPamAuth` (Pam.cpp:189). It
   stays true from Enter until PAM asks again, which includes the ~2 s
   pam_unix fail delay. A password typed during that time is lost and
   nothing shows it.
2. **The check state was invisible.** The template set
   `check_color = bg_dark`, which is the same as `inner_color`, and had no
   `check_text`. The operator could not see that input was blocked.
3. **An empty Enter is a real PAM attempt.** `general:ignore_empty_input`
   defaults to 0 (ConfigManager.cpp:245). An Enter on an empty buffer goes to
   PAM, and pam_faillock counts it as a failure.
4. **faillock locks the account after 3 failures.** `/etc/security/faillock.conf`
   has defaults: deny 3, unlock_time 600, fail_interval 900. After the lock,
   the correct password also fails for 10 minutes. The template showed only
   `LOGIN FAILED`, so the faillock text "(N minutes left to unlock)" never
   appeared. hyprlock puts that text in `$FAIL` (Pam.cpp conv, PAM_TEXT_INFO
   that contains "left to unlock").

So the operator types the password again during the check, the keys are
lost, Enter sends an empty buffer, and three failures lock the account. The
screen gives no reason, so the only exit the operator saw was a reboot.

### Evidence: journal, 2026-12-04, hyprlock PID 1416671

Rule used: unix_chkpwd logs "password check failed" only for a non-empty
password. With `nullok`, an empty password fails in pam_unix without a
unix_chkpwd line. A pam_unix failure without a unix_chkpwd line is
therefore an empty submit.

| Time | Event |
|---|---|
| 18:07:00 | Output events: the display wakes |
| 18:07:13 | unix_chkpwd failure: non-empty wrong password |
| 18:07:17 | pam_unix failure, no unix_chkpwd: empty submit |
| 18:07:20 | pam_unix failure, no unix_chkpwd: empty submit. faillock locks the account |
| 18:07:22, :24, :33, :36, :39 | pam_faillock: "temporarily locked out" |
| 18:07:23, :31, :36 | more pam_unix failures. Only 18:07:35 has a unix_chkpwd line |
| 18:07:54 | operator powers off |
| 18:08:57 | SDDM login works with the same password |

2026-12-03 19:51:32 shows the same pattern: an empty submit, then a
non-empty failure at 19:51:38.

Each submit is 3 to 4 s after the one before. That is the 2 s PAM delay
plus the time to retype. The tally was empty when this diagnosis was written
(`faillock --user $USER` shows no entries).

## Hypotheses

| # | Hypothesis | Result |
|---|---|---|
| H1 | Numlock differs between SDDM and the lock screen | Not proven. SDDM has `Numlock=none` (`/usr/lib/sddm/sddm.conf.d/default.conf`). Hyprland has `numlock_by_default = false`. Both keep the kernel state, so they agree. This matters only if the password uses the numpad. The fix adds a `[ NUM ]` indicator and a `numlock_color` so the state is visible. |
| H2 | kb_layout or kb_options differ | Rejected. Hyprland uses `us` with `terminate:ctrl_alt_bksp` (`config/hypr/hyprland.lua:15,17`). SDDM uses the default `us`. hyprlock uses the compositor keymap. |
| H3 | The key that wakes the display goes into the password buffer | Plausible for the first wrong attempt only. The display woke at 18:07:00 and the first non-empty failure was at 18:07:13. hyprlock has no wake-key filter. It does not explain the lockout, which came from the empty submits. Not proven. |
| H4 | An input-field option changes or hides input | Partly confirmed. No option changed the typed text. `check_color = bg_dark` hid the check state, and `fail_text = LOGIN FAILED` hid the PAM reason. Both are part of the cause. |
| H5 | A known hyprlock 0.9.7 bug with Hyprland 0.57 | No bug found. The dropped keys are the designed behavior in 0.9.7 (hyprlock.cpp:633), not a regression. SDDM worked with the same password, so PAM and the password are correct. |

## Fix (templates/hypr/hyprlock.conf.tpl)

- `general { ignore_empty_input = true }`: an empty Enter no longer goes to PAM.
- `general { fail_timeout = 8000 }`: the fail reason stays up for 8 s. Any key
  clears it (hyprlock.cpp:641), and it does not block input (Auth.cpp:93).
- `swap_font_color = true` with `check_color = gold` and
  `check_text = CHECKING · WAIT`: during the PAM check the field shows a gold
  "CHECKING · WAIT". The field stays `bg_dark`, so the SDDM look is kept.
- `fail_text = LOGIN FAILED · $FAIL · ATTEMPT $ATTEMPTS`: the PAM reason,
  including the faillock lockout time, and the attempt count are shown.
- `placeholder_text = TYPE PASSWORD · ENTER` at 50% alpha: the field shows
  that it is ready for input.
- `capslock_color = accent`, `numlock_color = text`: with swap_font_color,
  the dots change color when Caps Lock or Num Lock is on.
- The caps label also shows `[ NUM ]` when the numlock LED is on.

The placeholder has no color value. hyprlang reads `#` as the start of a
comment, so a rendered `#RRGGBB` would cut the line. A test checks this.

hyprlock still drops keys during the check. That is in hyprlock itself, and
no option changes it. The gold CHECKING text now shows when that happens.

## Nested test

- A nested Hyprland (Wayland backend, `-c` with a temp Lua config) started on
  `wayland-2`. hyprlock ran with `WAYLAND_DISPLAY=wayland-2` and the rendered
  config.
- Result: hyprlock parsed the config with no config errors and locked the
  nested session. The log shows
  `Updating placeholder text: <span alpha="50%">TYPE PASSWORD · ENTER</span>`.
- Not verified: the visual result of the widgets. The nested window opened on
  host workspace 2 while the operator was on workspace 1, so the compositor
  sent no frames. The first grim capture showed only the backdrop, and the
  second grim hung. A headless nested Hyprland (`HYPRLAND_HEADLESS_ONLY=1`)
  aborted with `CBackend::create() failed`.
- No password was sent. `wtype` is not installed.
- The nested hyprlock was stopped with `kill -USR1 <pid>` and the nested
  Hyprland with `kill <pid>`.

## faillock recommendation (operator decides)

Recommended for `/etc/security/faillock.conf`:

```
deny = 10
unlock_time = 60
```

- `deny = 10` allows mistakes without a lockout but still stops guessing.
- `unlock_time = 60` makes a lockout end in 1 minute, not 10.
- `fail_interval` can stay at 900.

No system step is written. The template fix does not need a change in
`/etc/`, and the ticket says to write a step for faillock only in that case.

## Operator steps

1. Run `auspex apply` to install the new `~/.config/hypr/hyprlock.conf`.
2. Lock with SUPER + Escape. Check that the field shows
   "TYPE PASSWORD · ENTER" and dots when you type.
3. Type a wrong password once. Check that "CHECKING · WAIT" shows in gold, and
   then "LOGIN FAILED · Authentication failed · ATTEMPT 1" in the accent color.
4. Type the correct password. The session unlocks.
5. Optional: set the faillock values above.
6. If the lock screen does not accept the password, use the recovery steps in
   `agent/skills/auspex/reference/hyprland.md` ("Locked out of the lock
   screen"). Do not reboot.

## 2nd lockout (2026-12-04 18:38)

Ticket: T-10, `ai_docs/plans/lock-band-visible/`.

### Evidence (journal, hyprlock PID 213358)

| Time | Line | Meaning |
|---|---|---|
| 18:38:37 | `unix_chkpwd` failure, then `pam_unix ... authentication failure` | 1 wrong, non-empty password |
| 18:38:39 | `pam_unix ... authentication failure`, no `unix_chkpwd` line | empty submit |
| 18:38:43 | same as 18:38:39 | empty submit |
| 18:38:43 | `pam_faillock ... Consecutive login failures ... account temporarily locked` | 3rd failure: locked for 600 s |
| 18:38:46 to 18:39:26 | `pam_faillock ... User lordvader is temporarily locked out due to 3 consecutive failed login attempts` (6 lines) | more attempts while locked. The operator saw no fail text. |
| 18:40:53 | `pam_unix ... conversation failed` | hyprlock stopped (likely `kill -USR1`) |

### Cause

1. The live `~/.config/hypr/hyprlock.conf` (mtime 2026-12-04 07:34) is older
   than the T-2 fix. It has no `ignore_empty_input`, `fail_timeout`,
   `check_text` or `zindex`. So the 2 empty submits counted as failures.
2. The band shape covered the password field, the labels and the clock.
   hyprlock 0.9.7 sorts widgets by zindex with an unstable sort, and every
   widget except the background had zindex 0. The operator could not see the
   field, the fail text or the check text. Details:
   `ai_docs/plans/lock-band-visible/diagnosis.md`.

### Fix

`templates/hypr/hyprlock.conf.tpl` sets a zindex on each widget: backdrop -1,
band 0, trims/underline/mark/rails 1, input-field 2, gold underline 3,
labels 4. The T-2 fix (`ignore_empty_input`, `fail_timeout`) is in the same
template. Both take effect only after the orchestrator applies the merged
work.

### A USR1 stop adds 1 faillock failure

`kill -USR1 <pid>` ends the pending PAM conversation. PAM logs
"conversation failed", and faillock counts 1 failure. After a USR1 stop, run
`faillock --user $USER --reset` (no sudo needed).
