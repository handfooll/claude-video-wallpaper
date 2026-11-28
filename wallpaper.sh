#!/bin/zsh
# Live video wallpaper for Claude Desktop (macOS). Usage: ./wallpaper.sh on [video.mp4] | off | copy [video.mp4]
set -euo pipefail
DIR=${0:A:h}
PORT=${CVW_PORT:-8787}
STATE=${TMPDIR:-/tmp}/claude-video-wallpaper
PIDFILE=$STATE/server.pid
DEVSET="$HOME/Library/Application Support/Claude/developer_settings.json"
mkdir -p "$STATE"

die() { print -u2 "error: $*"; exit 1; }

stop_server() {
  [[ -f $PIDFILE ]] && kill "$(<$PIDFILE)" 2>/dev/null || true
  rm -f "$PIDFILE"
}

start_server() {
  local video=$1
  [[ -f $video ]] || die "video not found: $video"
  stop_server
  python3 -I "$DIR/serve.py" "$video" "$PORT" >"$STATE/server.log" 2>&1 &
  local pid=$!
  print $pid >"$PIDFILE"
  for _ in {1..30}; do
    sleep 0.1
    kill -0 $pid 2>/dev/null || die "video server exited (port $PORT busy? set CVW_PORT). See $STATE/server.log"
    curl -sf -o /dev/null -r 0-0 "http://127.0.0.1:$PORT/video.mp4" && return 0
  done
  die "video server did not start (see $STATE/server.log)"
}

dev_menu_ready() {
  osascript -e 'tell application "System Events" to tell process "Claude" to exists menu item "Show Dev Tools" of menu 1 of menu bar item "Developer" of menu bar 1' 2>/dev/null | grep true >/dev/null
}

ensure_dev_mode() {
  ps -axo comm | grep "/Claude.app/Contents/MacOS/Claude$" >/dev/null || die "Claude is not running"
  dev_menu_ready && return 0
  if ! grep -q '"allowDevTools": *true' "$DEVSET" 2>/dev/null; then
    die "Developer Mode is off. Enable it in Claude: Help > Troubleshooting > Enable Developer Mode (Claude restarts), then run this again."
  fi
  die "Developer Mode is on but Claude has not restarted since (or this terminal lacks Accessibility permission). Quit and reopen Claude, then run this again."
}

# Paste $1 (a file) into the main window's DevTools console, then close DevTools.
run_in_console() {
  local js=$1 old
  old=$(pbpaste 2>/dev/null || true)
  pbcopy <"$js"
  osascript <<'OSA' || { print -r -- "$old" | pbcopy; die "automation failed (see message above). Needs Accessibility permission for this terminal; or use: ./wallpaper.sh copy"; }
-- Every keystroke is guarded: it only goes out while claude.ai's DevTools is the focused window,
-- so nothing can ever be typed into Claude's message box.
on devToolsFocused()
  tell application "System Events"
    if not (frontmost of process "Claude") then return false
    tell process "Claude"
      try
        set t to value of attribute "AXTitle" of (value of attribute "AXFocusedWindow")
      on error
        -- in macOS full screen the DevTools window is invisible to Accessibility: no focused window
        return true
      end try
      if t starts with "Developer Tools - https://claude.ai" then return true
      -- full screen again: focus reads as the empty title strip; the main window itself says "Claude"
      return t is ""
    end tell
  end tell
end devToolsFocused
on waitDevTools()
  -- require 3 consecutive positive readings so a focus transition can't pass the check
  set hits to 0
  repeat 30 times
    if devToolsFocused() then
      set hits to hits + 1
      if hits is 3 then return
    else
      set hits to 0
    end if
    delay 0.25
  end repeat
  error "claude.ai DevTools did not get focus; nothing was typed"
end waitDevTools

tell application "Claude" to activate
delay 0.4
tell application "System Events" to tell process "Claude"
  -- "Show Dev Tools" targets the focused web view. The Command Palette lives in the claude.ai
  -- page, so opening and closing it moves keyboard focus there first.
  click menu item "Command Palette…" of menu 1 of menu bar item "View" of menu bar 1
  delay 0.7
  key code 53
  delay 0.3
  click menu item "Show Dev Tools" of menu 1 of menu bar item "Developer" of menu bar 1
end tell
waitDevTools()
tell application "System Events"
  keystroke "p" using {command down, shift down} -- DevTools command menu
  delay 0.4
  my waitDevTools()
  keystroke "Show Console"
  delay 0.6
  key code 36
  delay 0.6
  my waitDevTools()
  -- paste; Chrome blocks the first paste per profile until "allow pasting" is typed, so after a
  -- blocked paste type it and paste again. The injector is idempotent, so a double run is harmless.
  keystroke "v" using {command down}
  delay 0.4
  my waitDevTools()
  key code 36
  delay 0.6
  my waitDevTools()
  keystroke "allow pasting"
  key code 36
  delay 0.4
  my waitDevTools()
  keystroke "v" using {command down}
  delay 0.4
  my waitDevTools()
  key code 36
  delay 1.0
  if my devToolsFocused() then keystroke "w" using {command down}
end tell
OSA
  print -r -- "$old" | pbcopy
}

build_injector() {
  sed "s#__CVW_SRC__#http://127.0.0.1:$PORT/video.mp4#" "$DIR/inject.js" >"$STATE/inject.js"
}

case ${1:-} in
  on)
    video=${2:-${CVW_VIDEO:-}}
    [[ -n $video ]] || die "usage: $0 on /path/to/video.mp4"
    ensure_dev_mode
    start_server "${video:A}"
    build_injector
    run_in_console "$STATE/inject.js"
    print "wallpaper on (lasts until Claude reloads or restarts). Turn off: $0 off"
    ;;
  off)
    if dev_menu_ready; then
      print 'window.__cvw?.off()' >"$STATE/off.js"
      run_in_console "$STATE/off.js"
    else
      print "Developer menu not available; restart Claude to remove the wallpaper."
    fi
    stop_server
    print "wallpaper off"
    ;;
  copy)
    video=${2:-${CVW_VIDEO:-}}
    [[ -n $video ]] || die "usage: $0 copy /path/to/video.mp4"
    start_server "${video:A}"
    build_injector
    pbcopy <"$STATE/inject.js"
    print "Injector copied. In Claude: Developer > Show Dev Tools > Console, paste, press Return."
    ;;
  *)
    print "usage: $0 on <video.mp4> | off | copy <video.mp4>"; exit 1 ;;
esac
