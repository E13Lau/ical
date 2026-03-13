---
name: ical-scripts
description: Manage macOS native Calendar events and Reminders via Swift scripts. Supports querying, creating, updating, deleting, and searching. Use when the user mentions calendars, events, reminders, schedules, due dates, or asks to CRUD calendar/reminder items.
---

# ical-scripts: macOS Calendar & Reminders CLI

Two self-contained Swift scripts that read/write macOS EventKit directly — no third-party dependencies required.

## Capabilities

- Calendar events: query (by day / date range), create, update, delete, search
- Reminders: query (incomplete / completed / all), create, mark complete, delete, search
- Supports alerts, location, notes, URL, and other auxiliary fields
- Human-readable output and JSON structured output

## How to Use

**Run scripts** (from the project root):

```bash
swift scripts/ical-calendar.swift <subcommand> [options]
swift scripts/ical-reminder.swift <subcommand> [options]
```

> On first run the system will prompt for permissions (System Settings → Privacy & Security).

### Date Formats

| Syntax | Meaning |
|--------|---------|
| `2026-03-15` | Absolute date |
| `today` / `tomorrow` / `yesterday` | Relative keywords |
| `+3d` / `-1w` | Relative offset (d = days, w = weeks) |
| `today 14:00` / `2026-03-15 09:30` | Date with time |

### ical-calendar.swift Subcommands

```bash
# List events (defaults to today)
swift scripts/ical-calendar.swift list [-d DATE] [--from DATE --to DATE] [-c CALENDAR] [--json]

# Create an event
swift scripts/ical-calendar.swift add "title" -s "start" -e "end" \
  [-c CALENDAR] [-l LOCATION] [-n NOTES] [--url URL] [--alert MINUTES] [--all-day] [--json]

# Update an event
swift scripts/ical-calendar.swift update <id> [-t TITLE] [-s START] [-e END] \
  [-l LOCATION] [-n NOTES] [--url URL] [--json]

# Delete an event
swift scripts/ical-calendar.swift delete <id> [--json]

# Search events (defaults to ±30 days, limit 20)
swift scripts/ical-calendar.swift search "keyword" [--from DATE] [--to DATE] [--limit N] [--json]
```

### ical-reminder.swift Subcommands

```bash
# List reminders (defaults to incomplete)
swift scripts/ical-reminder.swift list [-l LIST] [--all | --completed] \
  [--due-from DATE] [--due-to DATE] [--json]

# Create a reminder
swift scripts/ical-reminder.swift add "title" [-l LIST] [-d DUE_DATE] \
  [-n NOTES] [-p PRIORITY(0-9)] [--alert MINUTES] [--json]

# Mark complete (--undo to revert)
swift scripts/ical-reminder.swift complete <id> [--undo] [--json]

# Delete a reminder
swift scripts/ical-reminder.swift delete <id> [--json]

# Search reminders (defaults to ±30 days, limit 20)
swift scripts/ical-reminder.swift search "keyword" [--from DATE] [--to DATE] [--limit N] [--json]
```

### Output Format

Default is human-readable; add `--json` for structured data:

```json
{ "success": true, "data": { ... } }
{ "success": false, "error": { "code": "NOT_FOUND", "message": "..." } }
```

Exit codes: `0` success · `1` permission denied · `2` not found · `3` validation / save error

## Example Usage

```bash
# List all events for the coming week
swift scripts/ical-calendar.swift list --from today --to +7d

# Create a meeting tomorrow at 2 PM with a 15-minute alert
swift scripts/ical-calendar.swift add "Team standup" -s "tomorrow 14:00" -e "tomorrow 15:00" --alert 15

# List all incomplete reminders
swift scripts/ical-reminder.swift list

# Create a high-priority reminder due in 2 days
swift scripts/ical-reminder.swift add "Submit report" -d "+2d" -p 1

# Get today's events as JSON (for programmatic parsing)
swift scripts/ical-calendar.swift list -d today --json
```

## Scripts

- `scripts/ical-calendar.swift`: Calendar event script (execute / read)
- `scripts/ical-reminder.swift`: Reminder script (execute / read)

Read the corresponding file under `scripts/` when you need to inspect full parameter implementations, output field structures, or modify script behavior.

## Limitations

- macOS only (depends on the EventKit framework)
- Recurring event batch operations are not supported (`update`/`delete` affect a single occurrence only)
- Search matches against title and notes text only; regex is not supported
