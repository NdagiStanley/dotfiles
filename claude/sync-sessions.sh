#!/bin/bash
# Two-way sync of AI coding tool sessions with Proton Drive.
#
#   claude:  ~/.claude/projects  <->  Proton/claude-sessions
#   gemini:  ~/.gemini           <->  Proton/gemini-sessions   (Gemini CLI + Antigravity)
#   codex:   ~/.codex            <->  Proton/codex-sessions
#
# For each pair:
#   PULL: Proton -> local   (sessions from other machines appear here)
#   PUSH: local -> Proton   (sessions from this machine go to the archive)
#
# Both passes use -u (--update), so a file is only replaced when the source copy is
# NEWER than the destination copy. Neither pass uses --delete. The result is a union
# merge: nothing is ever destroyed, and a live transcript being appended to locally is
# never clobbered by an older archived copy.
#
# Login/auth files, binaries, crash dumps and temp folders are excluded, so each
# machine keeps its own sign-ins and nothing secret lands in Proton. Symlinks are
# skipped (--no-links): GEMINI.md / AGENTS.md point into ~/dotfiles, which git covers.
#
# ~/.claude/projects must be a REAL local directory, not a symlink into Proton Drive.
# It was a symlink until 2026-08-21; Claude Code's retention sweep deleting cloud-only
# files inside a Finder-Sync root triggered Proton's "deleted cloud-only files" dialog
# on every launch, and made every --resume a network download. See the README in the
# Proton claude-sessions folder. The same rule applies to ~/.gemini and ~/.codex.
#
# Runs from Claude Code SessionStart/SessionEnd hooks (~/.claude/settings.json) and
# by hand via the `csync` alias.

set -uo pipefail

PROTON="$HOME/Library/CloudStorage/ProtonDrive-stan@md.bio-folder"
LOG="$HOME/.claude/sync-sessions.log"
LOCK="$HOME/.claude/.sync-sessions.lock"

COMMON_EXCLUDES=(--exclude '.DS_Store' --exclude '.git' --exclude '.sync-sessions.lock')

# Per-tool excludes: credentials, per-machine IDs, binaries, caches
GEMINI_EXCLUDES=(
  --exclude 'oauth_creds.json' --exclude 'jetski-standalone-oauth-token'
  --exclude 'google_accounts.json' --exclude 'mcp_oauth_tokens.json'
  --exclude 'installation_id' --exclude 'bin/' --exclude 'crashes/' --exclude 'tmp/'
)
CODEX_EXCLUDES=(
  --exclude 'auth.json' --exclude 'installation_id'
  --exclude 'log/' --exclude 'tmp/' --exclude '.tmp/'
)

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"; }

# Never run two at once (rsync over a network mount can outlive the run interval)
if ! mkdir "$LOCK" 2>/dev/null; then
  exit 0
fi
trap 'rmdir "$LOCK" 2>/dev/null' EXIT

# Proton Drive not mounted (app quit, signed out, still starting up) -> do nothing.
# Without this, rsync would create a plain local directory at the mount path and
# confuse the sync client when it comes back.
if [ ! -d "$PROTON" ]; then
  log "SKIP Proton Drive not mounted"
  exit 0
fi

count() { echo "$1" | grep -iE 'files transferred' | tail -1 | sed 's/.*: //'; }

failed=0

# sync_pair NAME LOCAL_DIR REMOTE_DIR [extra rsync excludes...]
sync_pair() {
  local name=$1 local_dir=$2 remote_dir=$3; shift 3
  local excludes=("${COMMON_EXCLUDES[@]}" "$@")

  # Tool not installed on this machine -> nothing to sync
  [ -d "$local_dir" ] || return 0

  # Refuse to sync a local dir that is itself a symlink (see header)
  if [ -L "${local_dir%/}" ]; then
    log "ABORT [$name] ${local_dir%/} is a symlink - expected a real directory"
    failed=1; return
  fi

  mkdir -p "$remote_dir"

  local pull push pull_rc push_rc in out
  pull=$(rsync -au --no-links "${excludes[@]}" --stats "$remote_dir" "$local_dir" 2>&1); pull_rc=$?
  push=$(rsync -au --no-links "${excludes[@]}" --stats "$local_dir" "$remote_dir" 2>&1); push_rc=$?

  if [ $pull_rc -eq 0 ] && [ $push_rc -eq 0 ]; then
    in=$(count "$pull"); out=$(count "$push")
    # Only log when something actually moved, so the log stays readable
    if [ "${in:-0}" != "0" ] || [ "${out:-0}" != "0" ]; then
      log "OK [$name] pulled=${in:-0} pushed=${out:-0}"
    fi
  else
    [ $pull_rc -ne 0 ] && log "FAIL [$name] pull rc=$pull_rc: $(echo "$pull" | tail -2 | tr '\n' ' ')"
    [ $push_rc -ne 0 ] && log "FAIL [$name] push rc=$push_rc: $(echo "$push" | tail -2 | tr '\n' ' ')"
    failed=1
  fi
}

sync_pair claude "$HOME/.claude/projects/" "$PROTON/claude-sessions/"
sync_pair gemini "$HOME/.gemini/"          "$PROTON/gemini-sessions/" "${GEMINI_EXCLUDES[@]}"
sync_pair codex  "$HOME/.codex/"           "$PROTON/codex-sessions/"  "${CODEX_EXCLUDES[@]}"

# Keep the log from growing forever
if [ -f "$LOG" ] && [ "$(wc -l < "$LOG")" -gt 500 ]; then
  tail -200 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
fi

[ $failed -eq 0 ]
