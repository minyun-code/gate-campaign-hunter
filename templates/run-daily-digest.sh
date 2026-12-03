#!/usr/bin/env bash
set -euo pipefail

export TZ="Asia/Shanghai"
export LANG="${LANG:-C.UTF-8}"
export LC_ALL="${LC_ALL:-C.UTF-8}"
export PATH="$HOME/.local/bin:$HOME/.dsh/bin:/usr/local/bin:/usr/bin:/bin:$PATH"

HUNTER_HOME="${GATE_HUNTER_HOME:-$HOME/.gate-campaign-hunter}"
export GATE_HUNTER_HOME="$HUNTER_HOME"

LOG_DIR="$HUNTER_HOME/logs"
PROMPT_FILE="$HUNTER_HOME/daily-prompt.txt"
OVERLAY_FILE="$HUNTER_HOME/headless-overlay.yml"
LOCK_FILE="$HUNTER_HOME/run.lock"
AGENT_CLI="${AGENT_CLI:-auto}"

mkdir -p "$HUNTER_HOME" "$LOG_DIR"

RUN_DATE="$(date +%F)"
LOG_FILE="$LOG_DIR/$RUN_DATE.log"

if [[ ! -f "$PROMPT_FILE" ]]; then
  echo "[$(date -Is)] ERROR: Missing prompt file: $PROMPT_FILE" | tee -a "$LOG_FILE" >&2
  exit 2
fi

if command -v flock >/dev/null 2>&1; then
  exec 9>"$LOCK_FILE"
  if ! flock -n 9; then
    echo "[$(date -Is)] SKIP: Another daily gate digest instance is already running." >>"$LOG_FILE"
    exit 0
  fi
fi

resolve_agent_cli() {
  local requested="$1"
  if [[ "$requested" != "auto" ]]; then
    if ! command -v "$requested" >/dev/null 2>&1; then
      echo "ERROR: Requested AGENT_CLI '$requested' not found in PATH" >&2
      return 1
    fi
    printf '%s' "$requested"
    return
  fi

  for candidate in dsh claude codex gemini; do
    if command -v "$candidate" >/dev/null 2>&1; then
      printf '%s' "$candidate"
      return
    fi
  done
  echo "ERROR: None of dsh, claude, codex, gemini found in PATH ($PATH)" >&2
  return 1
}

CLI_NAME="$(resolve_agent_cli "$AGENT_CLI")"
PROMPT_TEXT="$(cat "$PROMPT_FILE")"

CMD=()
USE_STDIN=0
case "$CLI_NAME" in
  dsh)
    CMD=(dsh --profile headless)
    [[ -f "$OVERLAY_FILE" ]] && CMD+=(--patch "$OVERLAY_FILE")
    CMD+=(
      --permission-mode workspace-write
      --approval-policy never
      --add-dir "$HUNTER_HOME"
    )
    [[ -d "$HOME/.dsh/skills/gate-campaign-hunter" ]] && CMD+=(--add-dir "$HOME/.dsh/skills/gate-campaign-hunter")
    CMD+=(-)
    USE_STDIN=1
    ;;
  claude)
    CMD=(claude -p "$PROMPT_TEXT" --permission-mode acceptEdits)
    ;;
  codex)
    CMD=(codex exec --sandbox workspace-write --full-auto "$PROMPT_TEXT")
    ;;
  gemini)
    CMD=(gemini -p "$PROMPT_TEXT" --yolo)
    ;;
  *)
    echo "ERROR: Unsupported AGENT_CLI: $CLI_NAME" >&2
    exit 2
    ;;
esac

{
  echo "============================================================"
  echo "[$(date -Is)] Start Gate daily campaign digest (AGENT_CLI=$CLI_NAME)"
  if command -v timeout >/dev/null 2>&1; then
    if [[ $USE_STDIN -eq 1 ]]; then
      timeout 600 "${CMD[@]}" <"$PROMPT_FILE"
    else
      timeout 600 "${CMD[@]}"
    fi
  else
    if [[ $USE_STDIN -eq 1 ]]; then
      "${CMD[@]}" <"$PROMPT_FILE"
    else
      "${CMD[@]}"
    fi
  fi
  EXIT_CODE=$?
  echo "[$(date -Is)] Finished with exit code: $EXIT_CODE"
} >>"$LOG_FILE" 2>&1

find "$LOG_DIR" -type f -name "*.log" -mtime +30 -delete 2>/dev/null || true
exit "${EXIT_CODE:-0}"
