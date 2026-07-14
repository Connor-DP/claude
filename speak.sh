#!/bin/bash
# Claude Code Stop hook: read the final assistant response aloud via macOS `say`.
#
# The Stop payload includes the response text directly (last_assistant_message),
# so we speak that — no transcript races, correct per-session. A newer response
# interrupts any speech still in progress. Fallback for payloads without the
# field: poll the transcript for the newest end_turn message.

flag_off="$HOME/claude/.speak-off"
state="$HOME/claude/.speak-last"
log="$HOME/claude/.speak.log"

log_line() { printf '%s %s\n' "$(date '+%H:%M:%S')" "$*" >> "$log"; }

strip_markdown() {
  awk '
    /^[[:space:]]*```/ { if (!inblock) print "Code block omitted."; inblock = !inblock; next }
    !inblock { print }
  ' | sed -E '
    s/`([^`]*)`/\1/g
    s/^#{1,6}[[:space:]]+//
    s/\*\*([^*]+)\*\*/\1/g
    s/__([^_]+)__/\1/g
    s/(^|[[:space:]])\*([^*]+)\*/\1\2/g
    s/(^|[[:space:]])_([^_]+)_/\1\2/g
    s/!?\[([^]]*)\]\([^)]*\)/\1/g
    s/^>[[:space:]]?//
    s/^[[:space:]]*[-*+][[:space:]]+//
    s/^[[:space:]]*[0-9]+\.[[:space:]]+//
    s/^\|.*\|$//
    s/^[[:space:]]*([-*_][[:space:]]*){3,}$//
  '
}

speak_text() {
  clean=$(printf '%s\n' "$1" | strip_markdown)
  if [ -n "$(printf '%s' "$clean" | tr -d '[:space:]')" ]; then
    log_line "speaking: $(printf '%s' "$clean" | head -c 80 | tr '\n' ' ')"
    pkill -x say 2>/dev/null
    printf '%s\n' "$clean" | nohup say >/dev/null 2>&1 &
  fi
}

# ---- Fallback worker: poll transcript for an unspoken end_turn message ----
if [ "$1" = "--worker" ]; then
  transcript_path="$2"
  last_hash=$(cat "$state" 2>/dev/null)
  for _ in $(seq 1 20); do
    [ -f "$flag_off" ] && exit 0
    text=$(jq -rs '
      [ .[]
        | select(.type == "assistant")
        | select(.message.stop_reason == "end_turn")
        | .message.content
        | if type == "array"
          then [ .[] | select(.type == "text") | .text ] | join("\n")
          else . end
        | select(type == "string" and length > 0)
      ] | last // empty
    ' "$transcript_path" 2>/dev/null)
    if [ -n "$text" ]; then
      hash=$(printf '%s' "$text" | /usr/bin/shasum | cut -d' ' -f1)
      if [ "$hash" != "$last_hash" ]; then
        printf '%s' "$hash" > "$state"
        speak_text "$text"
        exit 0
      fi
    fi
    sleep 0.5
  done
  log_line "worker: timed out, no new end_turn message"
  exit 0
fi

# ---- Dispatcher: called by the Stop hook ----
[ -f "$flag_off" ] && exit 0

# Keep the debug log from growing unbounded
[ -f "$log" ] && [ "$(wc -c < "$log")" -gt 100000 ] && tail -n 100 "$log" > "$log.tmp" && mv "$log.tmp" "$log"

input=$(cat)

# Primary path: the Stop payload carries the response text itself
sid=$(printf '%s' "$input" | jq -r '.session_id // "unknown" | .[0:8]')
cwd=$(printf '%s' "$input" | jq -r '.cwd // "?"')
text=$(printf '%s' "$input" | jq -r '.last_assistant_message // empty')
if [ -n "$text" ]; then
  log_line "[$sid $cwd]"
  speak_text "$text"
  exit 0
fi

# Fallback: older payloads without last_assistant_message
log_line "no last_assistant_message in payload, using transcript fallback"
transcript_path=$(printf '%s' "$input" | jq -r '.transcript_path // empty')
[ -n "$transcript_path" ] && [ -f "$transcript_path" ] || exit 0
pkill -f "speak.sh --worker" 2>/dev/null
nohup "$0" --worker "$transcript_path" >/dev/null 2>&1 &
exit 0
