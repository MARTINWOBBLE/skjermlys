# Skjermlys 🌙

A lightweight Windows tray app that lets you instantly dim all your monitors — great for dark rooms, eye strain, or focus sessions.

## Features

- **3-step brightness cycle** — tap once for soft dim, once more for near-blackout, once more to restore
- **Multi-monitor support** — covers all connected displays with a click-through black overlay
- **System tray icon** — lives quietly in your notification area, no taskbar clutter
- **Keyboard shortcut** — `Ctrl+Shift+D` to cycle, `ESC` to instantly restore
- **Runs on startup** — auto-starts with Windows via the Task Scheduler

## How it works

| Press | State |
|-------|-------|
| 1× | Hardware brightness → 1% |
| 2× | Hardware brightness → 0% + 97% black overlay on all monitors |
| 3× | Restore to original brightness |

## Requirements

```
pip install screen-brightness-control keyboard pystray pillow
```

Python 3.8+ on Windows.

## Installation

1. Clone or download this repo
2. Install dependencies above
3. Run once manually to test:
   ```
   pythonw skjermlys.py
   ```
4. To auto-start with Windows, add `start.vbs` to your startup folder:
   - Press `Win+R`, type `shell:startup`, press Enter
   - Copy `start.vbs` into that folder

## Files

| File | Description |
|------|-------------|
| `skjermlys.py` | Main application |
| `start.vbs` | Silent launcher (no console window) |
| `pin_to_taskbar.ps1` | Optional: pins a shortcut to the taskbar |
