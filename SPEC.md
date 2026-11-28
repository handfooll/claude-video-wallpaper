# Spec: claude-video-wallpaper

## Objective
Play a user-supplied looping mp4 as a live wallpaper behind the Claude Desktop UI on macOS,
with panels translucent enough to see the video while text stays readable (light and dark).
Shareable: others bring their own video. No video in the repo.

## Constraints
- Nothing inside /Applications/Claude.app is modified. No login items, launch agents or env vars.
- Claude 6.28899.2 fuses disable `--inspect`/`RunAsNode`/`NODE_OPTIONS`, and the mod API
  cannot play video, so the only route is the app's own DevTools console.
- DevTools needs Claude's Developer Mode (`developer_settings.json` -> `allowDevTools: true`,
  the same file Help > Troubleshooting > Enable Developer Mode writes). The menu only appears
  after a restart.
- The injection lives in the page: it lasts until Claude reloads or restarts.
- Video is served by a localhost-only (127.0.0.1) stdlib Python server, one file, with Range support.
- Light on CPU/GPU: one `<video>`, hardware decoded, paused while the window is hidden.

## Commands
- `./wallpaper.sh on [video.mp4]` start server, open DevTools, paste the injector, close DevTools
- `./wallpaper.sh off` remove the wallpaper and stop the server (or just restart Claude)
- `./wallpaper.sh copy [video.mp4]` start server and copy the injector to the clipboard (manual paste)
- `python3 -I test_server.py` self-check for the video server

## Structure
- `wallpaper.sh` driver (zsh, osascript for the menu and keystrokes)
- `serve.py` localhost video server
- `inject.js` page script: video element, translucent surfaces, readability scrim, `off()`
- `README.md`

## Success criteria
1. `on` shows the moving video behind the UI of a running Claude; `off` removes it.
2. Text is readable in light and dark mode (verified by screenshots).
3. README lets someone else use their own video; repo has no video.
4. Screenshots of the real app back every claim in the report.

## Risks
- Claude's DOM/CSS variables change across updates (injector targets generic background vars).
- Page CSP may block 127.0.0.1 media; fallback is fetch -> blob URL.
- DevTools paste protection may need "allow pasting" once.
- macOS Accessibility permission is needed for the terminal that runs `on`/`off`.

## Boundaries
- Always: localhost-only server, clean `off`.
- Never: patch the app bundle, set REACT_PROFILE, add persistent system hooks, ship a video.

## Decisions (after testing in the real app, 2026-11-28)
- The main window is an app shell (file://) with claude.ai in a separate web view on top.
  "Show Dev Tools" targets the focused web view, so the script first opens and closes
  View > Command Palette (it lives in the claude.ai page) to move focus there.
- In macOS full screen the DevTools window is invisible to Accessibility. The keystroke guard
  therefore treats "Claude frontmost and the focused window is not the main 'Claude' window"
  as DevTools, and needs 3 consecutive readings before each keystroke.
- Chrome's first-paste guard: paste, type "allow pasting", paste again. inject.js is idempotent.
- claude.ai CSP blocks media from 127.0.0.1, but the fetch -> blob fallback works.
- With a backdrop theme active, the video goes into `[data-engine-backdrop]`, which keeps the
  app's own readability layer; otherwise full window plus a translucency pass.
