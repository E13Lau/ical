# ical-scripts

[中文版](README_CN.md)

**An AI Agent Skill that gives your coding assistant full control over macOS Calendar and Reminders.**

Drop it into [Cursor](https://cursor.com) or [opencode](https://opencode.ai), then manage your schedule with natural language — no context-switching, no manual CLI invocations.

## Why This Exists

AI coding assistants can write code, run tests, and search docs — but they can't touch your calendar. When you're deep in a coding session and need to check tomorrow's meetings, create a reminder for a code review, or reschedule a standup, you have to leave your editor.

**ical-scripts** bridges that gap. It's a pair of zero-dependency Swift scripts that talk directly to macOS EventKit, packaged as an Agent Skill so your AI assistant discovers and invokes them automatically.

## What It Can Do

| Domain | Operations |
|--------|-----------|
| **Calendar Events** | List (by day or date range), create, update, delete, search |
| **Reminders** | List (incomplete / completed / all), create, mark complete, delete, search |

Additional capabilities:
- Flexible date input: `today`, `tomorrow`, `+3d`, `-1w`, `2026-03-15 09:30`
- Rich event fields: location, notes, URL, alerts, all-day flag
- Reminder priorities (0–9) and due dates
- Human-readable output for display, `--json` for programmatic parsing

## Use Cases

- **"What's on my calendar this week?"** — The agent runs `list --from today --to +7d` and summarizes your schedule.
- **"Remind me to review the PR by Friday"** — Creates a reminder with the correct due date and priority.
- **"Move the 2pm meeting to 3pm"** — Searches for the event, then updates its start/end time.
- **"Clear all my events for tomorrow"** — Lists tomorrow's events and deletes them one by one (with confirmation).
- **"Show me all reminders about deployment"** — Searches reminders by keyword.

You just talk; the agent figures out which script, subcommand, and arguments to use.

## Setup

### Requirements

- **macOS 14.0+** (Sonoma or later)
- **Swift 5.9+** (ships with Xcode 15+)
- **Cursor** or **opencode** (or any AI agent that supports skill descriptors)

### Installation

```bash
git clone https://github.com/<you>/ical-scripts.git
```

**For Cursor** — copy (or symlink) the skill into your project:

```bash
mkdir -p /path/to/your-project/skills/ical
cp -r ical-scripts/skills/ical/* /path/to/your-project/skills/ical/
```

**For opencode** — copy into `.opencode/skills/`:

```bash
mkdir -p /path/to/your-project/.opencode/skills/ical
cp -r ical-scripts/skills/ical/* /path/to/your-project/.opencode/skills/ical/
```

### Granting Permissions

On first run, macOS will prompt for Calendar and Reminders access. Grant permission in:

**System Settings → Privacy & Security → Calendars / Reminders**

This is a one-time step. The scripts read/write through the official EventKit API — they never export data or send it anywhere.

## How It Works

```
You (natural language) → AI Agent → reads SKILL.md → runs Swift script → EventKit → macOS Calendar/Reminders
```

1. The AI agent reads `SKILL.md` to understand available commands and their syntax.
2. It translates your natural-language request into the correct `swift` invocation.
3. The Swift script calls EventKit directly — no intermediate server, no API keys, no network requests.
4. Results come back as structured JSON (for the agent) or human-readable text (for display).

## Advantages

- **Zero dependencies** — Pure Swift scripts using only system frameworks. No `brew install`, no `npm`, no Python venv.
- **Native integration** — Reads and writes the same data as Apple Calendar and Reminders apps. Changes sync via iCloud automatically.
- **Privacy-first** — Everything runs locally. Your calendar data never leaves your machine.
- **Instant setup** — No build step. `swift script.swift` just works.
- **Agent-native design** — The `SKILL.md` descriptor tells the AI agent exactly what's available, with full syntax and examples. The `--json` flag gives structured output the agent can parse reliably.

## Limitations

- **macOS only** — Depends on the EventKit framework; won't work on Linux or Windows.
- **No recurring event batch ops** — `update` and `delete` affect a single occurrence, not the entire series.
- **Text search only** — Search matches against title and notes; no regex or fuzzy matching.
- **Single-user** — Operates on the local user's calendars. No multi-user or team calendar support.
- **Permission required** — macOS must grant Calendar/Reminders access; the script cannot bypass system privacy controls.

## Project Structure

```
skills/ical/
├── SKILL.md                      # Skill descriptor (the agent reads this)
└── scripts/
    ├── ical-calendar.swift       # Calendar event operations
    └── ical-reminder.swift       # Reminder operations
```

Full CLI reference (all subcommands, options, date formats, output schema) lives in [`SKILL.md`](skills/ical/SKILL.md).

## License

[MIT](LICENSE)
