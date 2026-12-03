# gate-campaign-hunter

> [中文文档](./README.md) | Cross-Platform Universal Skill & AGY Plugin | Zero Hardcoding | Supports Antigravity / Claude Code / Codex / DeepSeek Harness (DSH) / Cursor / Gemini CLI / OpenCode

A universal AI coding agent skill and plugin that discovers active **Gate.com (Gate.io)** campaigns, audits full official announcements (instead of stripped-down mobile promo pages), computes real net expected value (EV) against trading fees and Convert spreads, and optionally delivers deduplicated HTML email digests via a zero-dependency Python SMTP sender.

## One-Sentence AI Auto-Install

Send either prompt to your **Antigravity / Claude Code / Codex / DSH / Cursor / Gemini CLI / OpenCode** assistant:

```text
Read and follow https://raw.githubusercontent.com/minyun-code/gate-campaign-hunter/main/INSTALL.md to install gate-campaign-hunter for the current environment.
```

Or install via the `skills` CLI:

```bash
npx skills add minyun-code/gate-campaign-hunter
```

## Manual Installation

### Windows (PowerShell)
```powershell
git clone --depth 1 https://github.com/minyun-code/gate-campaign-hunter.git
cd gate-campaign-hunter
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\install.ps1 -Target detected
```

### Linux / macOS (Bash)
```bash
git clone --depth 1 https://github.com/minyun-code/gate-campaign-hunter.git
cd gate-campaign-hunter
bash ./scripts/install.sh --target detected
```

Supported `-Target` / `--target` values: `auto`, `detected`, `all`, `agy`, `claude`, `codex`, `dsh`, `cursor`, `gemini`, `opencode`.

## Core Capabilities

- **Canonical Announcement Verification**: Resolves and cites `https://www.gate.com/zh/announcements/article/<ID>` rules and strictly separates quoted official terms from mathematical projections.
- **4-Point Anti-Trap Audit**:
  1. **Reward Medium Audit**: Separates unlocked spot tokens and asymmetric-upside Bot/Copy trial funds from low-yield Dual-Investment trial coupons (`FaceValue * APR * Days / 365`).
  2. **Pool Cap & Payout Order**: Checks total prize pool caps, top-down tier depletion, and remaining campaign days.
  3. **Capital & Fee Filtering**: Uses `~/.gate-campaign-hunter/profile.json` (with safe retail defaults for unattended runs) to filter out oversized staking minimums.
  4. **Convert Spread vs. CandyDrop EV**: Blocks Convert-spread volume traps and evaluates Spot Maker + GT-discounted grinding with early slot reservation and final 6–12h dilution sniping.
- **Deduplicated Daily Email Digests**: Includes `skills/gate-campaign-hunter/scripts/send_digest_email.py` (Python 3 stdlib only; auto-detects QQ/Foxmail, 163, 126, Gmail, Outlook, and custom SMTP) plus server cron templates in [docs/AUTOMATION.md](./docs/AUTOMATION.md).

## Verification & Uninstall

```bash
python3 ./tests/smoke_test.py
bash ./scripts/install.sh --uninstall --target detected
```

## License

[MIT License](./LICENSE)
