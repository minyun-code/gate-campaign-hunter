# 服务器定时巡检与邮件推送指南 (`AUTOMATION.md`)

本指南支持在常开服务器（Linux / Windows Server）上使用任意无头 Coding Agent（**DeepSeek Harness `dsh`**、**Claude Code**、**Codex**、**Gemini CLI**）每日自动检索 Gate 活动、去重精算并推送 HTML 简报到你的邮箱（自动识别 **QQ / Foxmail / 163 / 126 / Gmail / Outlook**）。

---

## 一、 最快部署：直接把任务交给服务器上的 Agent（以 DSH + QQ 邮箱为例）

### 1. 先获取邮箱 SMTP 授权码（以 QQ 邮箱为例）
> 注意：脚本发信**必须使用 16 位 SMTP 授权码**（或 Gmail/Outlook 应用专用密码），填网页登录密码会认证失败。

1. 浏览器登录网页版 QQ 邮箱（`https://mail.qq.com`）。
2. 进入 **【设置】 → 【账号】**，向下找到 **【POP3/IMAP/SMTP/Exchange/CardDAV/CalDAV服务】**。
3. 开启 **POP3/SMTP 服务**，按提示验证后获取 **16 位授权码**（中间带空格可直接复制，脚本会自动去除空格）。

### 2. 一句话让服务器上的 `dsh`（或 Claude / Codex）自动搭好一切

直接在服务器终端打开 `dsh`（或其他已安装的 Agent），把下面这段提示词填好邮箱和授权码发给它：

```text
请读取 https://raw.githubusercontent.com/minyun-code/gate-campaign-hunter/main/INSTALL.md 和 docs/AUTOMATION.md（如果本地已有该仓库则直接读取本地目录），帮我完成 Gate 每日活动巡检 + 邮件推送的全套部署：
1. 安装 gate-campaign-hunter 到当前宿主；
2. 初始化 ~/.gate-campaign-hunter/ 运行目录：
   - 写入 profile.json：闲置本金 100~500 USDT 稳定币、VIP 0、开启 GT 抵扣、已用过闪兑/跟单/合约/双币/交易机器人；
   - 初始化 state.json；
   - 写入 mail.env（并设置 chmod 600）：
     SMTP_USER=你的QQ号@qq.com
     SMTP_AUTH_CODE=你的16位授权码
     MAIL_TO=你的QQ号@qq.com
3. 运行 send_digest_email.py --test 验证我能收到测试邮件；
4. 检查当前无头 CLI（如 dsh --profile headless）的凭据与联网配置，并手动试跑一次 run-daily-digest.sh 确保收到首封正式简报；
5. 注册每天 18:30 (Asia/Shanghai / UTC+8) 的定时任务并汇报结果。
```

**为什么推荐每天 `18:30 (UTC+8)`？**
Gate 大多数新活动（Launchpool、CandyDrop、疯狂星期三、机器人任务）公告集中于下午 `14:00 ~ 18:00 (UTC+8)` 发布，`18:30` 既能第一时间抢当天「先到先得」名额，又能顺便在晚间提醒次日截止的 CandyDrop 狙击窗口。

---

## 二、 Agent / 手动标准部署步骤（Runbook）

### Step 1：安装技能
```bash
git clone --depth 1 https://github.com/minyun-code/gate-campaign-hunter.git /tmp/gate-hunter
bash /tmp/gate-hunter/scripts/install.sh --target detected
```

### Step 2：初始化 `~/.gate-campaign-hunter/` 运行与状态目录
```bash
mkdir -p ~/.gate-campaign-hunter/logs

cp -f /tmp/gate-hunter/templates/daily-prompt.txt ~/.gate-campaign-hunter/daily-prompt.txt
cp -f /tmp/gate-hunter/templates/run-daily-digest.sh ~/.gate-campaign-hunter/run-daily-digest.sh
sed -i 's/\r$//' ~/.gate-campaign-hunter/run-daily-digest.sh
chmod +x ~/.gate-campaign-hunter/run-daily-digest.sh

# 个人画像（按实际情况微调）
cp -n /tmp/gate-hunter/templates/profile.example.json ~/.gate-campaign-hunter/profile.json

# 去重状态文件
if [ ! -f ~/.gate-campaign-hunter/state.json ]; then
  printf '{"last_run_utc8":"","seen_articles":{}}\n' > ~/.gate-campaign-hunter/state.json
fi

# 邮箱配置（填入真实 SMTP_USER 与 SMTP_AUTH_CODE）
cp -n /tmp/gate-hunter/templates/mail.env.example ~/.gate-campaign-hunter/mail.env
chmod 600 ~/.gate-campaign-hunter/mail.env
```

### Step 3：测试邮箱连通性
将 `<SKILL_DIR>` 替换为你实际安装的路径（如 `~/.dsh/skills/gate-campaign-hunter` 或 `~/.claude/skills/gate-campaign-hunter`）：
```bash
python3 "<SKILL_DIR>/scripts/send_digest_email.py" --test --dry-run
python3 "<SKILL_DIR>/scripts/send_digest_email.py" --test
```
看到输出 `EMAIL_SENT_OK` 且邮箱收到测试邮件即表示发信通道畅通。

### Step 4：检查无头 CLI 鉴权并试跑一次
- **`dsh --profile headless` 特别注意**：DSH 无头模式默认将 `credentials`、`authorization` 和 `deepseek-account` 设为 `disabled: true`。如果服务器没有设置 `DEEPSEEK_API_KEY` 环境变量，而是使用 `~/.dsh/.credentials.yaml` 或自定义网关模型，需复制补丁文件：
  ```bash
  cp -f /tmp/gate-hunter/templates/headless-overlay.yml ~/.gate-campaign-hunter/headless-overlay.yml
  ```
  必要时对照 `dsh --profile web --dump-config` 取消注释并修改其中的 `agent-default-model`。
- **手动全流程试跑**：
  ```bash
  # 可选：指定 AGENT_CLI=dsh / claude / codex / gemini（默认 auto 自动探测）
  ~/.gate-campaign-hunter/run-daily-digest.sh
  tail -n 60 ~/.gate-campaign-hunter/logs/$(date +%F).log
  ```
  确认退出码为 `0`、`latest-digest.md` 已生成、`state.json` 已记录抓取到的 `article/<ID>`，且邮箱收到正式简报。

### Step 5：注册每日定时任务

#### Linux（`crontab -e`）
```cron
CRON_TZ=Asia/Shanghai
30 18 * * * /bin/bash -lc '$HOME/.gate-campaign-hunter/run-daily-digest.sh'
```
*(若老旧系统 cron 不支持 `CRON_TZ` 且机器是 UTC 时区，请改为 `30 10 * * *`，对应北京时间 `18:30`。)*

#### Windows（常开电脑或 Windows Server）
- 若本机使用 **Antigravity Desktop** 且长期不关机：可在 Settings → App Settings 开启 `Keep computer awake` 与 `Run in background`，然后直接对 AGY 说 `/automation` 创建每日 `18:30` 定时任务调用 `gate-campaign-hunter` 与 `send_digest_email.py`。
- 若使用 **Windows 任务计划程序**：通过 `Register-ScheduledTask` 每天 `18:30` 管道传入 `templates/daily-prompt.txt` 给 `dsh --profile headless --permission-mode workspace-write --approval-policy never -`。

---

## 三、 常见邮箱 SMTP 自动匹配参考

`send_digest_email.py` 会根据 `SMTP_USER` 的邮箱后缀自动配置服务器与端口，通常**无需手填 `SMTP_HOST` / `SMTP_PORT`**：

| 邮箱后缀 | 自动匹配服务器 | 端口与协议 | 密码要求 |
| :--- | :--- | :--- | :--- |
| `@qq.com` / `@foxmail.com` / `@vip.qq.com` | `smtp.qq.com` | `465` (SSL) | 16 位 SMTP 授权码（自动去空格） |
| `@163.com` | `smtp.163.com` | `465` (SSL) | 客户端授权密码 |
| `@126.com` | `smtp.126.com` | `465` (SSL) | 客户端授权密码 |
| `@gmail.com` | `smtp.gmail.com` | `465` (SSL) | Google 应用专用密码（自动去空格） |
| `@outlook.com` / `@hotmail.com` / `@live.com` | `smtp.office365.com` | `587` (STARTTLS) | 应用密码 / 账号密码 |
| 其他企业邮箱 / 自建邮局 | 手动在 `mail.env` 填写 `SMTP_HOST` 与 `SMTP_PORT` | `465` 或 `587` | 对应授权密码 |
