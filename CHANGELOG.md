# Changelog

## Unreleased

- Period stats show the last 7 and last 30 days instead of this week and this month

## 0.2.0

- Hover over the trend and period charts to see the time and value at that point
- Legend for the session dot colors
- Chart axis labels follow the in-app language
- Japanese, Chinese (Simplified and Traditional), Spanish, Portuguese (Brazil), German, and French

## 0.1.0

First release.

- Menu bar gauge of PPH (prompts per hour) and AI Intensity across all Claude Code sessions
- Counts only prompts you type: scheduled tasks, background notifications, agent messages, and `claude -p` runs are excluded
- Dashboard with active and open sessions, a two-hour trend, and today, this week, and this month stats
- Click PPH or AI Intensity to see how the value was calculated
- Registers its Claude Code hook on first launch and repairs the path after updates
- English and Korean, with an in-app language setting
- Universal app for Apple Silicon and Intel Macs
- Daily update check with a one-click `brew upgrade` for Homebrew installs
