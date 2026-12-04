# PromptsPerHour

A macOS menu bar app that shows how actively you are driving Claude Code, in real time.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?style=flat-square)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?style=flat-square)
![License: MIT](https://img.shields.io/badge/license-MIT-blue?style=flat-square)
[![Release](https://img.shields.io/github/v/release/namioto/promptsperhour?style=flat-square)](https://github.com/namioto/promptsperhour/releases/latest)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/dashboard-dark.png">
  <img src="docs/images/dashboard-light.png" width="560" alt="PromptsPerHour dashboard opened from the menu bar, showing PPH 48 and AI Intensity 78.6">
</picture>

## Why

StarCraft players have APM (actions per minute): a live number for how fast you are commanding your units. PromptsPerHour applies the same idea to AI coding agents. It counts the prompts *you* send across every Claude Code session, and how many sessions you keep busy at once.

It does not measure productivity, code quality, or token usage. Burning more tokens does not mean you are using AI more actively, so tokens are left out on purpose. The goal is a fun, honest gauge of how hard you are working the agents.

## Install

Requires macOS 14 or later and Claude Code.

### Homebrew

```bash
brew install --cask namioto/tap/promptsperhour
```

Then open PromptsPerHour from Applications. You can also [build from source](#build-from-source).

When a new version is out, the dashboard shows an update button. For Homebrew installs it runs `brew upgrade --cask promptsperhour` and reopens the app; otherwise it opens the release page.

On first launch the app registers its Claude Code hook and adds itself to your login items; you can change both in Settings.

## What it shows

| Metric | Meaning |
|---|---|
| **PPH** (Prompts Per Hour) | Prompts you submitted in the last 60 minutes, summed over all sessions |
| **AI Intensity** | PPH with a bonus for running several sessions in parallel |
| **Peak PPH** | Highest PPH recorded |
| **Active sessions** | Sessions where the agent is working right now, or where you sent a prompt in the last 10 minutes |
| **Open sessions** | Claude Code sessions currently running |
| **Today / Last 7 days / Last 30 days** | Prompts, peak PPH, peak AI Intensity, and sessions per period |

Click PPH or AI Intensity in the dashboard to see how the current value was calculated. The app is available in English, Korean, Japanese, Chinese (Simplified and Traditional), Spanish, Portuguese (Brazil), German, and French; pick a language in Settings.

<img src="docs/images/explanation.png" width="640" alt="Popovers explaining the PPH count and the AI Intensity calculation">

### AI Intensity

```
AI Intensity = PPH × (1 + 0.4 log₂ S)
```

**S** is the average number of active sessions over the last 60 minutes (at least 1).

Each doubling of S adds 40%: two sessions count 1.4×, four count 1.8×. The same PPH is harder to reach across several sessions, since you switch context each time, and a high PPH in one session can just mean quick, small tasks on a fast model. See [How AI Intensity is scored](docs/scoring.md) for where the log shape and the 0.4 weight come from.

Subagents are left out: the agent usually decides to spawn them on its own, and you do not supervise them one by one.

## Privacy

- On first launch, PromptsPerHour adds one async `UserPromptSubmit` hook to `~/.claude/settings.json`, after backing the file up. You can remove it in Settings.
- Prompt text is never stored. Only metadata is recorded: timestamp, event name, session ID, working directory, and session title.
- Everything stays on your Mac. The only network request is a once-a-day check of the latest version number on GitHub, which you can turn off in Settings.
- The hook prints nothing, so Claude Code is never slowed down.

## Only your prompts count

Claude Code also submits prompts on its own: scheduled tasks (`/loop`), background task notifications, messages from other agents, and `claude -p` scripts. PromptsPerHour reads each prompt's origin from the session transcript and counts only the ones you sent. Prompts sent inside subagents are excluded too.

## How it works

1. **Hook**: on every launch, the app checks that its async `UserPromptSubmit` hook in `~/.claude/settings.json` points at the current app location, and fixes it after an update or a move. The hook runs the bundled `pph` CLI, which appends one line to `~/Library/Application Support/PPH/events.jsonl`. If the app has been deleted, the hook does nothing.
2. **Prompt origin**: hook input has no origin field, so the CLI looks up the prompt's `turnOrigin` in the session transcript using `prompt_id`. Only `human` prompts count toward PPH.
3. **Session state**: the app reads `~/.claude/sessions/<pid>.json`, which Claude Code keeps for each running session, to tell whether a session is open and whether the agent is busy.
4. **Dashboard**: the menu bar app recalculates every 2 seconds and records the active session count and AI Intensity once a minute, for the 60-minute average and the per-period peaks.

Your existing `settings.json` is backed up to `settings.json.pph-backup` before any change. The hook added by PromptsPerHour is identified by its command path, so your other hooks are left alone.

### Manual setup

To manage the hook yourself, remove it in Settings so the app stops adding it, then add this to `~/.claude/settings.json`:

```json
{
  "hooks": {
    "UserPromptSubmit": [
      {
        "hooks": [
          {
            "type": "command",
            "async": true,
            "command": "[ ! -x '/Applications/PromptsPerHour.app/Contents/Helpers/pph' ] || '/Applications/PromptsPerHour.app/Contents/Helpers/pph' hook"
          }
        ]
      }
    ]
  }
}
```

### Limitations

Prompt origin (`turnOrigin`) and session state (`~/.claude/sessions`) come from Claude Code internals that are not officially documented and may change between versions. If they disappear, every prompt is counted as yours and only recent input marks a session as active; the app keeps working.

## CLI

The `pph` CLI ships inside the app bundle at `PromptsPerHour.app/Contents/Helpers/pph`.

| Command | Description |
|---|---|
| `pph stats` | Print current metrics and sessions |
| `pph install` | Register the hook (the app also does this on launch) |
| `pph uninstall` | Remove only the hook added by PromptsPerHour |
| `pph hook` | Hook entry point (called by Claude Code) |

## Uninstall

```bash
/Applications/PromptsPerHour.app/Contents/Helpers/pph uninstall
pkill -x PromptsPerHour
rm -rf /Applications/PromptsPerHour.app
rm -rf ~/Library/Application\ Support/PPH   # optional: recorded data
```

If you simply move the app to the Trash or run `brew uninstall`, the hook stays in `settings.json` but does nothing. Run `pph uninstall` first to remove it as well. `brew uninstall --zap` also deletes the recorded data, settings, and the `settings.json` backup.

## Development

### Build from source

Requires the Swift 6 toolchain (Xcode Command Line Tools are enough).

```bash
git clone https://github.com/namioto/promptsperhour.git
cd promptsperhour
swift test
./Scripts/install.sh
```

`install.sh` builds the app, copies it to `/Applications/PromptsPerHour.app`, and launches it.

### Release

Changes collect under `## Unreleased` in `CHANGELOG.md`. To release, open a PR that renames that heading to the new version and bumps `Scripts/bundle.sh` (minor for features, patch for fixes), merge it, then run `Scripts/release.sh` on `main`. It builds the universal app, tags the release, uploads the zip to GitHub Releases, and opens and merges the cask update in the Homebrew tap. `Scripts/release.sh --local` builds the zip and a cask pointing at it, for testing without publishing.

### Project layout

| Path | Contents |
|---|---|
| `Sources/PPHCore` | Event model, JSONL stores, metrics, hook installer, session reader |
| `Sources/pph` | Hook entry point and CLI |
| `Sources/PPHApp` | SwiftUI menu bar dashboard and settings |
| `Resources` | App icon and translations (`*.lproj`) |
| `Scripts` | Bundling, install, and icon generation |
| `docs` | Scoring rationale and README images |

## Disclaimer

PromptsPerHour is an independent project. It is not affiliated with or endorsed by Anthropic. Claude and Claude Code are trademarks of Anthropic.

## License

[MIT](LICENSE)
