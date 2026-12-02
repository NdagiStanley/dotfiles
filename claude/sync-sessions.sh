#!/bin/bash
# Two-way sync of Claude Code session transcripts with Proton Drive.
#
#   PULL: Proton -> ~/.claude/projects   (sessions from other machines appear here)
#   PUSH: ~/.claude/projects -> Proton   (sessions from this machine go to the archive)
#
# Both passes use -u (--update), so a file is only replaced when the source copy is
# NEWER than the destination copy. Neither pass uses --delete. The result is a union
# merge: nothing is ever destroyed, and a live transcript being appended to locally is
# never clobbered by an older archived copy.
#
# ~/.claude/projects must be a REAL local directory, not a symlink into Proton Drive.
# It was a symlink until 2026-08-21; Claude Code's retention sweep deleting cloud-only
# files inside a Finder-Sync root triggered Proton's "deleted cloud-only files" dialog
# on every launch, and made every --resume a network download. See the README in the
# Proton claude-sessions folder.

set -uo pipefail

LOCAL="$HOME/.claude/projects/"
REMOTE="$HOME/Library/CloudStorage/ProtonDrive-stan@md.bio-folder/claude-sessions/"
LOG="$HOME/.claude/sync-sessions.log"
LOCK="$HOME/.claude/.sync-sessions.lock"

EXCLUDES=(--exclude '.DS_Store' --exclude '.git' --exclude '.sync-sessions.lock')

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"; }

# Never run two at once (rsync over a network mount can outlive the run interval)
if ! mkdir "$LOCK" 2>/dev/null; then
  exit 0
fi
trap 'rmdir "$LOCK" 2>/dev/null' EXIT

# Proton Drive not mounted (app quit, signed out, still starting up) -> do nothing.
# Without this, rsync would create a plain local directory at the mount path and
# confuse the sync client when it comes back.
if [ ! -d "$REMOTE" ]; then
  log "SKIP Proton Drive not mounted"
  exit 0
fi

[ -d "$LOCAL" ] || { log "ABORT $LOCAL missing"; exit 1; }

# Refuse to run if the old symlink setup has been restored
if [ -L "${LOCAL%/}" ]; then
  log "ABORT ${LOCAL%/} is a symlink - expected a real directory (see README)"
  exit 1
fi

count() { echo "$1" | grep -iE 'files transferred' | tail -1 | sed 's/.*: //'; }

pull=$(rsync -au "${EXCLUDES[@]}" --stats "$REMOTE" "$LOCAL" 2>&1); pull_rc=$?
push=$(rsync -au "${EXCLUDES[@]}" --stats "$LOCAL" "$REMOTE" 2>&1); push_rc=$?

if [ $pull_rc -eq 0 ] && [ $push_rc -eq 0 ]; then
  in=$(count "$pull"); out=$(count "$push")
  # Only log when something actually moved, so the log stays readable
  if [ "${in:-0}" != "0" ] || [ "${out:-0}" != "0" ]; then
    log "OK pulled=${in:-0} pushed=${out:-0}"
  fi
else
  [ $pull_rc -ne 0 ] && log "FAIL pull rc=$pull_rc: $(echo "$pull" | tail -2 | tr '\n' ' ')"
  [ $push_rc -ne 0 ] && log "FAIL push rc=$push_rc: $(echo "$push" | tail -2 | tr '\n' ' ')"
fi

# Keep the log from growing forever
if [ -f "$LOG" ] && [ "$(wc -l < "$LOG")" -gt 500 ]; then
  tail -200 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
fi

[ $pull_rc -eq 0 ] && [ $push_rc -eq 0 ]
