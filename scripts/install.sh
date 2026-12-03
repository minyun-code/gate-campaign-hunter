#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
SKILL_SRC="$REPO_ROOT/skills/gate-campaign-hunter"

ALL_HOSTS=(agy claude codex dsh cursor gemini opencode)
TARGET="auto"
HOME_DIR="$HOME"
LINK_MODE=0
UNINSTALL_MODE=0

usage() {
  cat <<'EOF'
Usage: install.sh [options]

Options:
  --target <list>   Target host(s): auto, detected, all, or comma-separated
                    subset of: agy,claude,codex,dsh,cursor,gemini,opencode
  --home <dir>      Override $HOME (useful for staged/isolated testing)
  --link            Create symlinks instead of copying files
  --uninstall       Remove installed plugin/skills for the target host(s)
  -h, --help        Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target)
      TARGET="${2:-}"
      shift 2
      ;;
    --home)
      HOME_DIR="${2:-}"
      shift 2
      ;;
    --link)
      LINK_MODE=1
      shift
      ;;
    --uninstall)
      UNINSTALL_MODE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

detect_installed_hosts() {
  local h="$1"
  local found=()
  [[ -d "$h/.gemini/config" ]] && found+=(agy)
  [[ -d "$h/.claude" ]] && found+=(claude)
  [[ -d "$h/.codex" ]] && found+=(codex)
  [[ -d "$h/.dsh" ]] && found+=(dsh)
  [[ -d "$h/.cursor" ]] && found+=(cursor)
  if [[ -f "$h/.gemini/settings.json" || -f "$h/.gemini/GEMINI.md" || -d "$h/.gemini/skills" ]]; then
    found+=(gemini)
  fi
  [[ -d "$h/.config/opencode" ]] && found+=(opencode)
  printf '%s\n' "${found[@]:-}"
}

resolve_targets() {
  local raw="$1"
  local h="$2"
  local norm
  norm="$(printf '%s' "$raw" | tr '[:upper:]' '[:lower:]')"

  if [[ "$norm" == "all" ]]; then
    printf '%s\n' "${ALL_HOSTS[@]}"
    return
  fi

  if [[ "$norm" == "detected" ]]; then
    local det=()
    while IFS= read -r item; do
      [[ -n "$item" ]] && det+=("$item")
    done < <(detect_installed_hosts "$h")
    if [[ ${#det[@]} -eq 0 ]]; then
      echo "[gate-campaign-hunter] No supported agent directories detected under $h. Specify --target <host> or --target all." >&2
      exit 2
    fi
    printf '%s\n' "${det[@]}"
    return
  fi

  if [[ -z "$norm" || "$norm" == "auto" ]]; then
    local env_hosts=()
    [[ -n "${ANTIGRAVITY_LS_ADDRESS:-}${ANTIGRAVITY_CSRF_TOKEN:-}" ]] && env_hosts+=(agy)
    [[ -n "${CLAUDECODE:-}${CLAUDE_CODE_ENTRYPOINT:-}" ]] && env_hosts+=(claude)
    [[ -n "${CODEX_THREAD_ID:-}${CODEX_SANDBOX:-}" ]] && env_hosts+=(codex)
    [[ -n "${DSH_PERMISSION_MODE:-}${DSH_PROFILE:-}${DSH_SESSION_ID:-}" ]] && env_hosts+=(dsh)
    [[ -n "${CURSOR_TRACE_ID:-}" ]] && env_hosts+=(cursor)
    [[ -n "${GEMINI_CLI:-}" ]] && env_hosts+=(gemini)
    [[ -n "${OPENCODE:-}" ]] && env_hosts+=(opencode)

    if [[ ${#env_hosts[@]} -eq 1 ]]; then
      echo "[gate-campaign-hunter] Auto-detected active host: ${env_hosts[0]}" >&2
      printf '%s\n' "${env_hosts[0]}"
      return
    fi

    local det=()
    while IFS= read -r item; do
      [[ -n "$item" ]] && det+=("$item")
    done < <(detect_installed_hosts "$h")

    if [[ ${#det[@]} -eq 1 ]]; then
      echo "[gate-campaign-hunter] Auto-detected single installed host: ${det[0]}" >&2
      printf '%s\n' "${det[0]}"
      return
    fi
    if [[ ${#det[@]} -gt 1 ]]; then
      echo "[gate-campaign-hunter] Multiple hosts detected (${det[*]}). Re-run with --target <host>, --target detected, or --target all." >&2
      exit 2
    fi

    echo "[gate-campaign-hunter] Could not auto-detect target host under $h. Specify --target <host> or --target all." >&2
    exit 2
  fi

  local out=()
  IFS=',' read -ra parts <<<"$norm"
  for part in "${parts[@]}"; do
    part="${part// /}"
    [[ -z "$part" ]] && continue
    local ok=0
    for valid in "${ALL_HOSTS[@]}"; do
      if [[ "$part" == "$valid" ]]; then
        ok=1
        break
      fi
    done
    if [[ $ok -eq 0 ]]; then
      echo "Invalid --target '$part'. Allowed: auto, detected, all, ${ALL_HOSTS[*]}" >&2
      exit 2
    fi
    out+=("$part")
  done
  printf '%s\n' "${out[@]}"
}

skill_dest_for() {
  local host="$1"
  local h="$2"
  case "$host" in
    claude)   printf '%s/.claude/skills/gate-campaign-hunter' "$h" ;;
    codex)    printf '%s/.codex/skills/gate-campaign-hunter' "$h" ;;
    dsh)      printf '%s/.dsh/skills/gate-campaign-hunter' "$h" ;;
    cursor)   printf '%s/.cursor/skills/gate-campaign-hunter' "$h" ;;
    gemini)   printf '%s/.gemini/skills/gate-campaign-hunter' "$h" ;;
    opencode) printf '%s/.config/opencode/skills/gate-campaign-hunter' "$h" ;;
    *)        echo "Unsupported skill host: $host" >&2; exit 2 ;;
  esac
}

install_agy() {
  local h="$1"
  local plugins_root="$h/.gemini/config/plugins"
  local dest="$plugins_root/gate-campaign-hunter"
  mkdir -p "$plugins_root"

  if [[ $LINK_MODE -eq 1 ]]; then
    rm -rf "$dest"
    ln -s "$REPO_ROOT" "$dest"
    echo "[AGY] Linked plugin -> $dest"
    return
  fi

  [[ -L "$dest" ]] && rm -f "$dest"
  mkdir -p "$dest"
  cp -f "$REPO_ROOT/plugin.json" "$dest/plugin.json"
  cp -f "$REPO_ROOT/README.md" "$dest/README.md"
  rm -rf "$dest/skills" "$dest/assets"
  cp -R "$REPO_ROOT/skills" "$dest/skills"
  [[ -d "$REPO_ROOT/assets" ]] && cp -R "$REPO_ROOT/assets" "$dest/assets"
  chmod +x "$dest/skills/gate-campaign-hunter/scripts/send_digest_email.py"
  echo "[AGY] Installed plugin -> $dest"
}

uninstall_agy() {
  local dest="$1/.gemini/config/plugins/gate-campaign-hunter"
  if [[ -e "$dest" || -L "$dest" ]]; then
    rm -rf "$dest"
    echo "[AGY] Removed plugin: $dest"
  else
    echo "[AGY] Not installed: $dest"
  fi
}

install_skill_host() {
  local host="$1"
  local h="$2"
  local dest
  dest="$(skill_dest_for "$host" "$h")"
  mkdir -p "$(dirname "$dest")"

  if [[ $LINK_MODE -eq 1 ]]; then
    rm -rf "$dest"
    ln -s "$SKILL_SRC" "$dest"
    echo "[$host] Linked skill -> $dest"
    return
  fi

  rm -rf "$dest"
  cp -R "$SKILL_SRC" "$dest"
  find "$dest" -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true
  chmod +x "$dest/scripts/send_digest_email.py"
  echo "[$host] Installed skill -> $dest"
}

uninstall_skill_host() {
  local host="$1"
  local h="$2"
  local dest
  dest="$(skill_dest_for "$host" "$h")"
  if [[ -e "$dest" || -L "$dest" ]]; then
    rm -rf "$dest"
    echo "[$host] Removed skill: $dest"
  else
    echo "[$host] Not installed: $dest"
  fi
}

TARGETS=()
while IFS= read -r t; do
  [[ -n "$t" ]] && TARGETS+=("$t")
done < <(resolve_targets "$TARGET" "$HOME_DIR")

for t in "${TARGETS[@]}"; do
  if [[ $UNINSTALL_MODE -eq 1 ]]; then
    if [[ "$t" == "agy" ]]; then uninstall_agy "$HOME_DIR"; else uninstall_skill_host "$t" "$HOME_DIR"; fi
  else
    if [[ "$t" == "agy" ]]; then install_agy "$HOME_DIR"; else install_skill_host "$t" "$HOME_DIR"; fi
  fi
done
