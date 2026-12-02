#!/bin/zsh
# Live video wallpaper for Claude Desktop (macOS). Usage: ./wallpaper.sh on [video.mp4] | off | copy [video.mp4]
set -euo pipefail
DIR=${0:A:h}
PORT=${CVW_PORT:-8787}
[[ $PORT == <1024-65535> ]] || { print -u2 "error: CVW_PORT must be a number from 1024 to 65535"; exit 1; }
STATE=${TMPDIR:-/tmp}/claude-video-wallpaper
PIDFILE=$STATE/server.pid
DEVSET="$HOME/Library/Application Support/Claude/developer_settings.json"
mkdir -p "$STATE"
[[ -O $STATE && ! -L $STATE ]] || { print -u2 "error: $STATE is not a folder owned by you"; exit 1; }
chmod 700 "$STATE"
TOKEN_FILE=$STATE/token

die() { print -u2 "error: $*"; [[ -n ${STARTED:-} ]] && stop_server; exit 1; }

stop_server() {
  local pid
  pid=$(cat "$PIDFILE" 2>/dev/null || true)
  # only kill it if that PID is still our server (PIDs get reused)
  if [[ $pid == <-> ]] && ps -p "$pid" -o command= 2>/dev/null | grep -F "$DIR/serve.py" >/dev/null; then
    kill "$pid" 2>/dev/null || true
  fi
  # macOS purges old files in $TMPDIR, so the PID file can vanish while the server runs: find it by command line too
  pkill -f -- "-I $DIR/serve.py " 2>/dev/null || true
  rm -f "$PIDFILE"
}

start_server() {
  local video=$1
  [[ -f $video ]] || die "video not found: $video"
  stop_server
  # an unguessable path: websites can't probe for the server, and a stranger on the port can't pass the check below
  openssl rand -hex 16 >"$TOKEN_FILE"
  python3 -I "$DIR/serve.py" "$video" "$PORT" "$(<$TOKEN_FILE)" >"$STATE/server.log" 2>&1 &
  local pid=$!
  print $pid >"$PIDFILE"
  STARTED=1
  for _ in {1..30}; do
    sleep 0.1
    kill -0 $pid 2>/dev/null || die "video server exited (port $PORT busy? set CVW_PORT). See $STATE/server.log"
    curl -sf -o /dev/null -r 0-0 "http://127.0.0.1:$PORT/$(<$TOKEN_FILE).mp4" && return 0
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
  local js=$1
  # The clipboard is used to paste; afterwards it is cleared, not restored: restoring could
  # re-copy something a password manager had already wiped.
  trap 'pbcopy </dev/null; [[ -n ${STARTED:-} ]] && stop_server; exit 130' INT TERM
  pbcopy <"$js"
  osascript <<'OSA' || { pbcopy </dev/null; die "automation failed (see message above). Needs Accessibility permission for this terminal; or use: ./wallpaper.sh copy"; }
-- Every keystroke is guarded: it only goes out while claude.ai's DevTools is the focused window,
-- so nothing can ever be typed into Claude's message box.
on devToolsFocused()
  tell application "System Events"
    if not (frontmost of process "Claude") then return false
    tell process "Claude"
      set t to missing value
      try
        set fw to value of attribute "AXFocusedWindow"
        set t to value of attribute "AXTitle" of fw
      end try
      if t is not missing value and t starts with "Developer Tools - https://claude.ai" then return true
      -- macOS full screen: claude.ai's DevTools window is invisible to Accessibility, so focus reads
      -- as nothing or as the main window's empty 33px title strip. Accept that only when the main
      -- window is full screen and no other window (Quick Entry etc.) exists that could take keys.
      if t is not missing value and t is not "" then return false
      if t is "" and (item 2 of (value of attribute "AXSize" of fw)) > 60 then return false
      try
        if not (value of attribute "AXFullScreen" of window "Claude") then return false
      on error
        return false
      end try
      repeat with w in windows
        set n to name of w
        if not (n is "" or n is "Claude" or n starts with "Developer Tools - ") then return false
      end repeat
      return true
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
  my waitDevTools()
  key code 36
  delay 0.4
  my waitDevTools()
  keystroke "v" using {command down}
  delay 0.4
  my waitDevTools()
  key code 36
  delay 1.0
  -- best effort: the paste already ran, so failing to close DevTools is not a failure
  try
    my waitDevTools()
    keystroke "w" using {command down} -- close DevTools
  on error
    log "DevTools left open; close it yourself"
  end try
end tell
OSA
  pbcopy </dev/null
  trap - INT TERM
}

build_injector() {
  sed "s#__CVW_SRC__#http://127.0.0.1:$PORT/$(<$TOKEN_FILE).mp4#" "$DIR/inject.js" >"$STATE/inject.js"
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
    stop_server # the page already holds the video in memory; the server is only needed to load it
    if dev_menu_ready; then
      print 'window.__cvw?.off()' >"$STATE/off.js"
      run_in_console "$STATE/off.js"
    else
      print "Developer menu not available; restart Claude to remove the wallpaper."
    fi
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
