# INSTALL.md — 通用 AI Agent 自动安装指令 (`gate-campaign-hunter`)

> 本文件供 **Antigravity (AGY)**、**Claude Code**、**OpenAI Codex**、**DeepSeek Harness (DSH)**、**Cursor**、**Gemini CLI**、**OpenCode** 等任意 Coding Agent 读取并按步骤自动执行安装（支持 **Windows / Linux / macOS**）。

## 执行步骤

### 第 1 步：确定目标宿主 (`Target`)

仅默认安装到**当前与你对话的宿主**；若用户明确指定了宿主或要求全装，按对应参数执行：

| 当前运行的宿主 | 参数值 | 默认安装落盘路径 |
| :--- | :--- | :--- |
| Antigravity (AGY) | `agy` | `~/.gemini/config/plugins/gate-campaign-hunter/` |
| Claude Code | `claude` | `~/.claude/skills/gate-campaign-hunter/` |
| OpenAI Codex | `codex` | `~/.codex/skills/gate-campaign-hunter/` |
| DeepSeek Harness (DSH) | `dsh` | `~/.dsh/skills/gate-campaign-hunter/` |
| Cursor | `cursor` | `~/.cursor/skills/gate-campaign-hunter/` |
| Gemini CLI | `gemini` | `~/.gemini/skills/gate-campaign-hunter/` |
| OpenCode | `opencode` | `~/.config/opencode/skills/gate-campaign-hunter/` |
| 本机所有已检测到的宿主 | `detected` | 仅安装到本机已存在的 Agent 目录 |
| 以上全部 7 端 | `all` | 全部安装 |

### 第 2 步：拉取仓库到临时目录并运行安装器

#### Windows（PowerShell 5.1 / 7+）

将 `<TARGET>` 替换为第 1 步确定的值（如 `agy`、`claude`、`codex`、`dsh`、`detected`、`all`）：

```powershell
$stage = Join-Path $env:TEMP ("gate-hunter-install-" + [guid]::NewGuid().ToString("N"))
if (Get-Command git -ErrorAction SilentlyContinue) {
  git clone --depth 1 https://github.com/minyun-code/gate-campaign-hunter.git $stage
  $srcDir = $stage
} else {
  $zip = "$stage.zip"
  Invoke-WebRequest -Uri "https://github.com/minyun-code/gate-campaign-hunter/archive/refs/heads/main.zip" -OutFile $zip
  Expand-Archive -Path $zip -DestinationPath $stage -Force
  Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue
  $srcDir = Join-Path $stage "gate-campaign-hunter-main"
}

$psExe = if (Get-Command pwsh -ErrorAction SilentlyContinue) { 'pwsh' } else { 'powershell' }
& $psExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $srcDir "scripts\install.ps1") -Target <TARGET>
Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
```

#### Linux / macOS（Bash）

将 `<TARGET>` 替换为第 1 步确定的值（如 `dsh`、`claude`、`codex`、`detected`、`all`）：

```bash
STAGE="$(mktemp -d)"
if command -v git >/dev/null 2>&1; then
  git clone --depth 1 https://github.com/minyun-code/gate-campaign-hunter.git "$STAGE/repo"
  SRC_DIR="$STAGE/repo"
else
  curl -fsSL "https://github.com/minyun-code/gate-campaign-hunter/archive/refs/heads/main.tar.gz" -o "$STAGE/repo.tar.gz"
  tar -xzf "$STAGE/repo.tar.gz" -C "$STAGE"
  SRC_DIR="$STAGE/gate-campaign-hunter-main"
fi

bash "$SRC_DIR/scripts/install.sh" --target <TARGET>
rm -rf "$STAGE"
```

### 第 3 步（可选）：初始化用户画像

询问用户是否希望保存个人长期配置到 `~/.gate-campaign-hunter/profile.json`（参考仓库 `templates/profile.example.json`），以便后续每次自动按其真实本金区间、VIP 等级、GT 抵扣与已用模块过滤活动。

### 第 4 步：向用户汇报安装结果

简明向用户报告：
1. 已安装的宿主及落盘目录；
2. 生效方式提醒：
   - **AGY**：插件自动加载，可在 Customizations 页面管理 `[gate-campaign-hunter](customization://gate-campaign-hunter)`；
   - **Claude Code / Codex / DSH / Cursor / Gemini CLI / OpenCode**：新开或下一轮会话即可触发 `gate-campaign-hunter`；
3. 若用户需要配置服务器每日自动巡检发邮件（QQ / 163 / Gmail / Outlook），提示查阅仓库中的 [docs/AUTOMATION.md](./docs/AUTOMATION.md)。

---

## 升级与卸载

- **升级**：重新执行第 2 步即可，安装器只更新技能目录，不会覆盖 `~/.gate-campaign-hunter/` 下的个人 `profile.json`、`mail.env` 与 `state.json`。
- **卸载**：
  - Windows：`pwsh -NoProfile -ExecutionPolicy Bypass -File .\scripts\install.ps1 -Uninstall -Target <TARGET>`
  - Linux / macOS：`bash ./scripts/install.sh --uninstall --target <TARGET>`
