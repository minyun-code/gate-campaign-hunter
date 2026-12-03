# gate-campaign-hunter

> [English Documentation](./README.en.md) | 跨平台通用 Skill + AGY 插件 | 零硬编码 | 覆盖 Antigravity / Claude Code / Codex / DeepSeek Harness (DSH) / Cursor / Gemini CLI / OpenCode

一个专注于 **Gate.com (Gate.io)** 活动价值精算与防反撸审计的通用 Agent 技能与插件包。它会自动追溯官网完整公告（不轻信移动端精简海报页）、核算现货手续费 / 闪兑隐性点差与真实奖励介质（区分现货、可提现利润体验金、双币微利券与低上限奖池），并自带零依赖 Python SMTP 脚本，支持服务器定时巡检并发送排版美观的 HTML 日报到 **QQ / 163 / Gmail / Outlook** 邮箱。

## 一句话让任意 AI Agent 自动安装

直接把下面任意一句话发给你的 **Antigravity / Claude Code / Codex / DSH / Cursor / Gemini CLI / OpenCode**：

```text
请读取并按步骤执行 https://raw.githubusercontent.com/minyun-code/gate-campaign-hunter/main/INSTALL.md，为当前环境安装 gate-campaign-hunter。
```

如果当前网络不方便直连 `raw.githubusercontent.com`，可直接发送：

```text
请克隆 https://github.com/minyun-code/gate-campaign-hunter.git 并阅读其中的 INSTALL.md，为当前环境安装 gate-campaign-hunter。
```

也支持通过 `skills` CLI 一键安装（适用于兼容标准 `skills/` 目录的 Agent）：

```bash
npx skills add minyun-code/gate-campaign-hunter
```

## 手动安装（Windows / Linux / macOS）

### Windows (PowerShell)
```powershell
git clone --depth 1 https://github.com/minyun-code/gate-campaign-hunter.git
cd gate-campaign-hunter

# 安装到指定宿主（agy / claude / codex / dsh / cursor / gemini / opencode / detected / all）
pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\install.ps1 -Target detected
```

### Linux / macOS (Bash)
```bash
git clone --depth 1 https://github.com/minyun-code/gate-campaign-hunter.git
cd gate-campaign-hunter

# 自动探测当前会话或安装到所有已检测宿主
bash ./scripts/install.sh --target detected
```

本地开发可使用 `-Link`（Windows NTFS 联接）或 `--link`（Linux/macOS 软链接）实时同步修改。

## 支持的宿主与落盘形态

| 目标宿主 | `-Target` / `--target` | 落盘位置 | 说明 |
| :--- | :--- | :--- | :--- |
| **Antigravity (AGY)** | `agy` | `~/.gemini/config/plugins/gate-campaign-hunter/` | 原生完整插件（含 `plugin.json`、`assets/logo.svg`、`skills/`） |
| **Claude Code** | `claude` | `~/.claude/skills/gate-campaign-hunter/` | 原生 Skill + 发信脚本 |
| **OpenAI Codex** | `codex` | `~/.codex/skills/gate-campaign-hunter/` | 原生 Skill + `agents/openai.yaml` + 发信脚本 |
| **DeepSeek Harness (DSH)** | `dsh` | `~/.dsh/skills/gate-campaign-hunter/` | 原生 Skill + 发信脚本 |
| **Cursor** | `cursor` | `~/.cursor/skills/gate-campaign-hunter/` | 原生 Skill + 发信脚本 |
| **Gemini CLI** | `gemini` | `~/.gemini/skills/gate-campaign-hunter/` | 原生 Skill + 发信脚本 |
| **OpenCode** | `opencode` | `~/.config/opencode/skills/gate-campaign-hunter/` | 原生 Skill + 发信脚本 |

## 核心功能与防反撸机制

- **强制公告原文溯源**：坚决不以信息不全的移动端 H5 活动页作为唯一依据，定位官网公告中心 `https://www.gate.com/zh/announcements/article/<ID>` 条款，并在结论中严格区分**「官方公告原文」**与**「数学推算结论」**。
- **四大反撸审计清单**：
  1. **奖励介质穿透**：识别 `100%` 解锁现货、可提现盈利的机器人/跟单体验金，以及真实利息仅几分钱的「双币理财体验金」；
  2. **奖池总量与顺位推算**：核算总奖池上限与按天数从高到低发放规则，识别后入场必然陪跑的低概率档位；
  3. **个性化门槛过滤**：根据 `~/.gate-campaign-hunter/profile.json` 中的可动用资金与 VIP/GT 费率（未配置时默认小资金散户画像），自动剔除高起投矿池；
  4. **闪兑点差 vs CandyDrop 现货狙击**：避开闪兑（Convert）双向 `0.30%~0.70%` 隐性点差陷阱；对 CandyDrop 给出**提前点加入占坑 → 结束前 6~12 小时看稀释度决定是否用现货 Maker + GT 抵扣刷量**的精确盈亏模型。
- **每日增量去重 + 零依赖 HTML 邮件简报**：通过 `~/.gate-campaign-hunter/state.json` 去重并提前 `36 小时` 发出临近截止/狙击窗口提醒；内置纯 Python 标准库发信脚本 [send_digest_email.py](./skills/gate-campaign-hunter/scripts/send_digest_email.py)，发信成功后才原子更新状态。

## 服务器定时巡检与邮箱推送

想把这套能力部署在常开服务器上（例如跑 **DSH / Claude Code / Codex** 定时任务每天 `18:30` 自动发简报到 **QQ 邮箱 / 163 / Gmail / Outlook**），请直接阅读：

👉 **[服务器定时巡检与邮件推送指南 (docs/AUTOMATION.md)](./docs/AUTOMATION.md)**（内含可直接复制发给服务器 Agent 的一键部署提示词）。

## 离线测试与卸载

```bash
# 运行仓库离线自检（不消耗 API 额度、不联网发真邮件）
python3 ./tests/smoke_test.py

# 卸载指定宿主
bash ./scripts/install.sh --uninstall --target detected
```

## 开源协议

[MIT License](./LICENSE)
