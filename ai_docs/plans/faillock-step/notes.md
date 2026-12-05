# Notes: live /etc/security/faillock.conf (read only, 2026-12-05)

- Owner: package pam 1.7.3-1. Mode 644, root:root.
- sha256: 662303cf89938c12d95a7fc59d92cbe76c398312527fa908894fb319809093b3
- The file sets no active line. Every line is a comment.
- So pam_faillock uses its built-in defaults. The commented lines show them:
  - line 32: `# deny = 3`
  - line 38: `# fail_interval = 900`
  - line 45: `# unlock_time = 600`
  - line 49: `# even_deny_root`
  - line 55: `# root_unlock_time = 900`

## What step 090 does

- apply copies the file to `/var/lib/auspex/090-faillock.conf.orig` (only when no backup exists).
- apply replaces each active `deny` / `unlock_time` line, or appends one when there is none.
  With the live file it appends `deny = 10` and `unlock_time = 60`. The comment lines stay.
- undo restores the backup byte for byte and removes it.
