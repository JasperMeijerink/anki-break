# Privacy

Anki-Break collects nothing, sends nothing and never reads your Anki collection.

## What it runs

A POSIX shell script, `scripts/anki-break.sh`, runs on your computer when Claude Code fires a hook event. On a Mac it uses these macOS commands:

- `open`, to open Anki and to bring your terminal app back
- `lsappinfo`, to see which app is in front and whether Anki is running
- `ioreg`, to see how long ago you last typed or moved the mouse (only the time, never what you typed)
- `mdfind`, to find Anki when it is not in the Applications folder
- `defaults`, to read Anki's bundle id from the app
- `osascript`, only to send Anki the standard quit command, and only when `when_done` is set to `quit`

On Windows the same script runs in Git Bash and calls a PowerShell helper, `scripts/win.ps1`, which uses:

- the Windows window functions, to see which window is in front, to bring Anki or your terminal forward, and to see how long ago you last typed or moved the mouse (only the time, never what you typed)
- the process list, to see whether Anki is running and whether a window runs Claude Code
- the uninstall entries in the registry, to find Anki when it is not in its default folder
- `Start-Process`, to start Anki, and the standard close-window message, only to close Anki when `when_done` is set to `quit`

## What it stores

In the plugin's data folder, which Claude Code deletes when you uninstall the plugin:

- one small file per working Claude session, holding a turn token made of the time and a process id, deleted when the turn ends or after 24 hours at the latest
- one small file per session with the time of its last stop, deleted after 24 hours
- while a chat is paused, one small file with the end of the pause, deleted when the pause or the chat ends (after 7 days at the latest)
- a flag with Anki's process id while an Anki that Anki-Break opened is running
- a log of its own actions, trimmed to the last 200 lines whenever it passes 400

## What it sends

Nothing. Anki-Break makes no network connections.

## Questions

Open an issue at https://github.com/JasperMeijerink/anki-break/issues.
