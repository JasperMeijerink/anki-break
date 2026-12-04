# Contributing

Bug reports and ideas are welcome as issues. Please include the output of `/anki-break:doctor`.

## Development setup

Load the plugin straight from your checkout:

```bash
claude --plugin-dir /path/to/anki-break
```

Run `/reload-plugins` in an open session to pick up changes.

Run the tests, which replace every macOS command with a stub, so they work on any system:

```bash
sh tests/run.sh
```

```bash
TEST_SHELL=dash dash tests/run.sh
```

```bash
TEST_SHELL="bash --posix" bash --posix tests/run.sh
```

```bash
shellcheck scripts/*.sh tests/*.sh
```

If PowerShell (`pwsh`) is installed, lint the Windows helper the way CI does:

```bash
pwsh -NoProfile -Command "Invoke-ScriptAnalyzer -Path scripts/win.ps1 -Severity Error, Warning"
```

Validate the manifests the way CI does:

```bash
claude plugin validate --strict --profile directory .
```

To try a branch the way users install it, before it is merged:

```bash
claude plugin marketplace add "JasperMeijerink/anki-break#<branch>"
```

```bash
claude plugin install anki-break@anki-break
```

Remove the marketplace and add it again without `#<branch>` afterwards, or it stays pinned to that branch.

## Manual test on a Mac

The automated tests cannot open a real Anki. Before a release, set `delay_seconds` to 3 in `/config` and check:

1. A long prompt ("count slowly to 30 using the Bash tool, one sleep per number") opens Anki after the delay.
2. When Claude finishes and you pause, the terminal comes back to the front and Anki stays open behind it. With `when_done` set to `quit`, Anki quits instead, and the first time macOS asks for Automation permission.
3. A quick question ("what is 2 + 2?") never opens Anki.
4. Typing in the terminal while the delay runs out keeps Anki closed until you pause.
5. A permission prompt mid-turn sends Anki away.
6. An Anki you opened yourself comes back to the front during a turn but is not quit.
7. `/anki-break:doctor` shows the last prompt and the log.
8. After `/anki-break:pause`, a long prompt in that chat does not open Anki, while another chat still does. `/anki-break:resume` turns it back on, and `/anki-break:pause 1m` ends by itself.

## Manual test on Windows

Windows support is experimental until someone has run this on a real Windows desktop. You need Git for Windows, Anki and Claude Code. Set `delay_seconds` to 3 and run the eight steps above, in Windows Terminal, in VS Code and in the Code tab of the Claude desktop app if you can. Step 2 needs no permission on Windows. Watch for these in particular:

- Does Anki come to the front after the delay, or does it only flash in the taskbar?
- Does the window you prompted from come back when Claude is done?
- Does the doctor's `front app` line say `claude-window` while you are in the window that runs Claude Code?

Report the results, with the doctor output, in [issue #4](https://github.com/JasperMeijerink/anki-break/issues/4).

## Layout

```
.claude-plugin/plugin.json       manifest, settings and directory listing metadata
.claude-plugin/marketplace.json  makes this repo its own marketplace
hooks/hooks.json                 the hook events
scripts/anki-break.sh            everything the hooks do
scripts/win.ps1                  Windows helper for windows, idle time and launching
skills/doctor/SKILL.md           /anki-break:doctor
skills/pause/SKILL.md            /anki-break:pause
skills/resume/SKILL.md           /anki-break:resume
tests/run.sh                     tests with stubbed macOS commands
assets/icon.svg                  directory icon
SPEC.md                          what the plugin does and why
```

## Design notes

- **Hooks return at once.** `UserPromptSubmit` stdout would become part of Claude's context, and `SessionEnd` hooks get 1.5 seconds. All waiting, opening and quitting runs in a detached background process.
- **Focus only moves when you are idle.** A switch while you type sends keys to the wrong window, which can grade cards or answer a Claude dialog. A new Anki is launched with `open -g`, so a slow start cannot take the keyboard either.
- **Bundle id from the app.** Anki changed its bundle id twice, so the script reads it from the installed `Anki.app`.
- **Host app from the environment.** `__CFBundleIdentifier` names the terminal or editor Claude Code runs in, and is missing for cron, launchd and SSH, which keeps scripted runs from opening Anki.
- **A lock with an owner.** The lock holds its owner's pid and is only broken when that process is gone.
- **No AppleScript except the quit.** `lsappinfo` and `ioreg` need no permission. Only quitting Anki sends an Apple event, so macOS asks once.
- **Only quit what we opened.** The `launched` flag holds Anki's pid, and an Anki the user opened or reopened is never quit.
- **No settings beyond two.** Everything else follows from the hooks.
- **One brain for both systems.** On Windows the same `sh` script runs in Git Bash. Only the steps that touch windows and processes go through `scripts/win.ps1`, and the `start` hook itself never starts PowerShell, so prompts stay fast.
- **No keystrokes on Windows.** Bringing a window forward uses the window APIs and, as a fallback, a mouse event of zero distance. A key press could grade a card or open Anki's menu.

## Releases

1. Bump `version` in `.claude-plugin/plugin.json`. Do not set a version in `marketplace.json`. Installed copies only update when this number changes.
2. Run the tests, shellcheck and `claude plugin validate --strict --profile directory .`.
3. Do the manual test above on a Mac, and on Windows when you can.
4. Merge to `main`.
