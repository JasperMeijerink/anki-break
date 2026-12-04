# Anki-Break

Turn waiting for Claude into flashcard time. Anki-Break is a Claude Code plugin for macOS, with experimental Windows support: when Claude has been working for 10 seconds, Anki opens. When Claude is done or needs you, you are switched back to your terminal, and Anki waits in the background for the next turn.

Anki-Break is not affiliated with or endorsed by Anki or Ankitects.

## Why

Agents make you wait: twenty seconds here, three minutes there. That is the perfect length for a few reviews, but switching apps by hand means you either never start or forget to come back. Anki-Break does the switching for you.

## How it works

- You send a prompt. If Claude is still working after the delay (10 seconds by default), Anki opens, as long as you are not typing and are still in the app you prompted from.
- Claude finishes, asks you something or needs permission. As soon as you pause, your terminal comes back to the front. Anki stays open in the background, ready for the next turn. Anki-Break can also quit Anki instead (see Settings).
- Quick answers never open Anki at all.
- An Anki you opened yourself is never quit, only sent to the back.
- Focus only moves after 1.5 seconds without typing, so your keys never land in the wrong window.
- With several Claude sessions, a session that needs you still brings its terminal back, and Anki does not open over a session that stopped in the last minute. With `when_done` set to `quit`, Anki is only quit when the last session is done.
- Runs without a terminal or editor behind them, such as cron jobs or SSH sessions, never open Anki.

## Requirements

- macOS or Windows, with Claude Code running on the same computer as Anki: in a terminal, an IDE, or the Code tab of the Claude desktop app. It does nothing in cloud sessions, on Linux or in WSL, and it cannot work on iOS.
- On Windows: [Git for Windows](https://git-scm.com/downloads/win). Claude Code runs plugin hooks in Git Bash, and without it every prompt shows a hook error. Windows support is experimental: it passes the automated tests but has not been tried on a real Windows desktop yet. Please report how it works for you in [issue #4](https://github.com/JasperMeijerink/anki-break/issues/4).
- Anki desktop from [apps.ankiweb.net](https://apps.ankiweb.net). On macOS in Applications or anywhere Spotlight can find it. On Windows in its default install folder, or anywhere its installer registered it. On macOS, current releases (26.x) and releases up to 25.06 are supported. The 25.07 to 25.09 launcher builds should work but are untested.
- No Anki add-ons. AnkiConnect is not needed.
- Only Claude Code sessions. Regular chats in the Claude app or on claude.ai run on Anthropic's servers and give a plugin no signal on your computer, so Anki-Break cannot follow them.

## Install

In a Claude Code session:

```text
/plugin install anki-break --marketplace JasperMeijerink/anki-break
```

From your shell:

```bash
claude plugin marketplace add JasperMeijerink/anki-break
```

```bash
claude plugin install anki-break@anki-break
```

In the Claude desktop app, open **Customize > Plugins**, add the marketplace `JasperMeijerink/anki-break`, then add the Anki-Break plugin itself. Adding only the marketplace installs nothing.

Start a new session, or run `/reload-plugins`, after installing.

## Update

```bash
claude plugin marketplace update anki-break
```

```bash
claude plugin update anki-break@anki-break
```

Then restart Claude Code.

### Quitting Anki needs one macOS permission

By default Anki-Break only switches windows, which needs no permission. On Windows, quitting needs no permission either. On macOS, if you set `when_done` to `quit`, then the first time Anki-Break quits Anki, macOS asks whether your terminal app (Terminal, iTerm, VS Code, ...) may control Anki. Click **OK**. If you click **Don't Allow**, Anki stays open in the background after each turn. You can allow it later in **System Settings > Privacy & Security > Automation**.

## Settings

Change these in `/config`, under the plugin's options:

| Setting | Default | What it does |
|---|---|---|
| `delay_seconds` | `10` | How long Claude must be working before Anki opens, from 0 to 600. |
| `when_done` | `keep` | `keep` switches back to your terminal and leaves Anki running in the background, so it is there at once next time. `quit` also closes Anki when Claude is done, if Anki-Break opened it. |

To pause it in one chat, use `/anki-break:pause` (see Commands). To turn it off for a whole Claude Code process, start it with `ANKI_BREAK_DISABLE=1 claude`. Scheduled and cron runs are already skipped, but this also covers `claude -p` started from a terminal.

## Commands

| Command | What it does |
|---|---|
| `/anki-break:pause` | Pauses Anki-Break in this chat until you resume it or the chat ends (closing Claude Code counts as ending it). Other chats keep working. |
| `/anki-break:pause 30m` | Pauses it in this chat for a set time, from one minute up to 24 hours (`30`, `30m`, `2h`). |
| `/anki-break:resume` | Turns it back on in this chat. |
| `/anki-break:doctor` | Checks why Anki does or does not open: whether Anki is found, the settings at your last prompt, whether this chat is paused, and the recent log. |

Only you can run these. Claude cannot pause or resume Anki-Break on its own.

## Examples

1. You ask Claude to refactor a module. After 10 seconds Anki opens and you do a few reviews. Claude finishes, you pause, and your terminal is back in front, with Anki waiting behind it.
2. You ask a quick question and Claude answers in five seconds. Anki never opens.
3. Halfway through a task, Claude asks permission to run the tests. Anki goes away so you can answer. It opens again after your next prompt.
4. You were reading docs in your browser while Claude worked. Anki does not interrupt you.
5. You already had Anki open. It comes to the front while Claude works and goes back afterwards, without being quit.
6. Two Claude sessions are working. With `quit`, Anki closes only when both are done.

## What it runs and stores

- It runs a POSIX shell script on Claude Code's hook events, plus the macOS commands `open`, `lsappinfo`, `ioreg`, `mdfind`, `defaults` and, only when `when_done` is `quit`, `osascript`.
- On Windows the same script runs in Git Bash and calls a PowerShell helper, `scripts/win.ps1`, to find Anki, see which window is in front and how long ago you last typed, start Anki, switch windows and close Anki.
- It stores a few small state files and a short log in the plugin's data folder. Session files are deleted after 24 hours, and the log keeps its last 200 to 400 lines. Claude Code deletes the folder when you uninstall the plugin.
- It makes no network connections and never reads your Anki collection. See [PRIVACY.md](PRIVACY.md).

## Troubleshooting

Run `/anki-break:doctor` first. Common causes:

**Anki never opens.** Claude finished before the delay ran out, you were typing, you were in another app, or Claude Code is not running on your Mac. The doctor's "host app" line must name your terminal or editor. Lower `delay_seconds` to try it out.

**Anki does not quit.** That is the default: `when_done` is `keep`. With `quit`, check the Automation permission above. Anki-Break also leaves an Anki you opened yourself open, and does nothing while you keep typing.

**Every quit triggers a sync.** With `when_done` set to `quit`, that is Anki's "sync on close" setting. The default, `keep`, avoids it.

**Anki opened while I was typing.** It should wait for a pause of 1.5 seconds. Please open an issue with the doctor output.

**Windows: a hook error on every prompt.** Git for Windows is missing, or Claude Code does not find Git Bash. Install Git for Windows, or set `CLAUDE_CODE_GIT_BASH_PATH` to your `bash.exe`, then restart Claude Code.

**Windows: Anki opens but stays behind, or the terminal does not come back.** Windows sometimes refuses to change the window in front. Please add the doctor output to [issue #4](https://github.com/JasperMeijerink/anki-break/issues/4).

## Known limits

- After you answer a permission prompt in the middle of a turn, Anki opens again only after your next prompt.
- Windows support is experimental. Linux and WSL are not supported.
- On Windows, a scheduled Claude Code run can open Anki over a terminal while another Claude Code session runs in that terminal.
- Regular Claude chats outside Claude Code are not supported.

## Uninstall

```bash
claude plugin uninstall anki-break@anki-break
```

```bash
claude plugin marketplace remove anki-break
```

## Alternatives

Other Anki plugins for Claude Code show cards inside the terminal through AnkiConnect, for example [medan](https://github.com/avlihachev/medan) and [anki-claude-mod](https://github.com/hbkse/anki-claude-mod). Anki-Break switches to the real Anki app instead, with nothing to set up inside Anki.

## Feedback

Bugs and ideas: [open an issue](https://github.com/JasperMeijerink/anki-break/issues). See [CONTRIBUTING.md](CONTRIBUTING.md) for the development setup.

## License

[MIT](LICENSE)
