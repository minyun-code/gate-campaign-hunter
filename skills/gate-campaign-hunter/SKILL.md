---
name: gate-campaign-hunter
description: >-
  Discovers, source-verifies, and calculates real net expected value (EV) for
  live Gate.com (Gate.io) campaigns—including Launchpool, CandyDrop, Crazy
  Wednesday, Simple Earn, Trading Bots, and Copy Trading—while filtering out
  spread traps and low-cap pools, and optionally sending deduplicated HTML
  digests via SMTP email. Use when asked to find profitable Gate activities,
  audit wear vs. reward, or run scheduled Gate campaign digest jobs.
---

# Gate Campaign Hunter

Systematically discover active Gate.com campaigns, verify full official
announcement terms (never relying solely on simplified mobile landing pages),
audit real net EV against trading fees and spread, deduplicate against local
state, and optionally deliver an actionable digest to email.

## 1. 运行目录与用户画像加载 (Home Directory & Profile)

- **统一配置与状态目录**：若设置了环境变量 `GATE_HUNTER_HOME`，优先使用该目录；否则默认使用 `~/.gate-campaign-hunter/`。
- **读取用户画像 (`~/.gate-campaign-hunter/profile.json`)**：
  1. 执行前先检查 `~/.gate-campaign-hunter/profile.json` 是否存在。若存在，严格以其中的 `capital_usdt_min`、`capital_usdt_max`、`vip_level`、`gt_fee_discount`、`holdings`、`used_modules` 与 `risk_modes` 为过滤基准。
  2. 若 `profile.json` 不存在：
     - **交互式对话**：若用户在消息中未说明资金与账户情况，先简短询问：① 闲置可参与资金区间；② 持仓币种与 VIP/GT 抵扣情况；③ 已用过的模块（如闪兑、跟单、合约、双币、机器人）；④ 偏好零磨损、体验金博弈还是精算刷量（也可提示用户按 `templates/profile.example.json` 保存一份长期配置）。
     - **无人值守 / 定时任务模式**：自动回退到通用小资金散户默认基准——闲置本金 `100 ~ 500 USDT`（稳定币为主）、`VIP 0` 现货费率 `0.10%`（开启 GT 抵扣为 `0.09%`）、默认已用过闪兑与基础模块。

## 2. 强制溯源与四大反撸审计准则 (Mandatory Verification & Anti-Trap SOP)

### A. 全渠道检索范围
使用当前宿主内置的联网搜索工具检索当前 `Asia/Shanghai (UTC+8)` 日期仍在有效期内的 Gate.com 官方活动，重点覆盖：
- `Gate Launchpool`（新币挖矿）
- `Gate CandyDrop`（任务糖果空投）
- `Gate 疯狂星期三`（周度盲盒与高息理财）
- `Gate 余币宝` / `闲钱宝` / `链上赚币`
- `Gate 交易机器人` / `网格机器人`
- `Gate 零成本跟单` / `HODLer Airdrop`
- `Gate 闪兑有礼` / `闪兑日常计划`（用于识别并排雷）

### B. 强制核查官网公告中心原文
1. 移动端 H5 落地页（`gate.com/zh/campaigns/...`）经常省略总奖池上限、发放顺位及体验金限制条款。必须定位并引用官网公告中心完整链接：`https://www.gate.com/zh/announcements/article/<ID>`（若搜索引用返回重定向 URL，可通过不跟随重定向的 HEAD 请求解析 `Location` 规范链接）。
2. **反爬合规边界**：直接抓取 `gate.com` 页面可能遇到 HTTP `403`（Cloudflare WAF）。**严禁尝试绕过任何反爬机制、CAPTCHA 验证码或利用第三方缓存镜像绕过访问限制**；统一通过联网搜索精准检索活动标题、公告编号及关键条款词来获取规则细节。
3. **严格区分原文与推算**：在输出中必须明确区分**「官方公告原文」**（实际公布的奖池、门槛、顺位条款）与**「数学推算结论」**（例如 `总奖池 / 最高档单人奖励` 推算出的清空人数、或按点差测算的预期亏损），严禁把个人推算包装成官方原文。

### C. 四大防坑核查清单（每个候选活动必查）
1. **奖励真实介质核查**：
   - **100% 解锁现货代币**（如 Launchpool、CandyDrop、GT 现金奖励）：按现价全额计价。
   - **机器人 / 跟单体验金**：高价值福利（平台提供虚拟本金，亏损由体验金承担，**产生的净盈利归用户且可提现**）。
   - **双币理财体验金**：虚拟本金到期自动收回，用户只能拿到期间产生的利息：`FaceValue * APR * Days / 365`。例如 `20 USDT` 面额、1~2 天期通常仅值 `0.02 ~ 0.15 USDT`，**绝不为此承担任何交易磨损或点差**。
   - **仓位体验券 / 手续费返现券 / CFD 体验券**：受杠杆、强平或仅抵扣手续费限制，真实变现价值极低，小资金硬刷必亏。
2. **奖池总上限与清空顺位**：
   - 核实总奖池上限（例如 `50 GT`）、单人上限、以及发放规则（先到先得 vs 按累计打卡天数从高到低依次发放）。
   - 计算当前日期距 `UTC+8` 截止时间剩余几天，确认高顺位档位是否还来得及达成；若最高档人数上限极小且时间已过半，直接标为极高概率陪跑。
3. **最低起投门槛过滤**：
   - 任何最低质押/申购门槛高于用户 `capital_usdt_max`（默认 `500 USDT`）的 `Launchpool` 或 VIP 专属大额理财，直接剔除出推荐名单，仅在「近期避坑」中简短列明门槛原因。
4. **闪兑点差 vs CandyDrop 现货刷量盈亏精算**：
   - **闪兑（Gate Convert）隐性点差**：虽标称 `0` 手续费，但主流币（BTC/ETH）单程点差约 `0.15% ~ 0.35%`（一进一出往返损耗 `0.30% ~ 0.70%`），山寨币可达 `1% ~ 2%+`。**严禁用闪兑刷交易量。**
   - **CandyDrop 现货刷量**：刷量前买 `1 ~ 2 USDT` 的 `GT` 并开启 **GT 抵扣手续费（VIP 0 享 9 折即 `0.09%`/边）**，在现货盘口买卖一价差最小的平稳时段用限价单（Maker）快进快出。每 `1,000 USDT` 现货交易量硬磨损约 **`1.15 ~ 1.35 USDT`**（阶梯跃升档如 `7,000 USDT 得 10 颗糖果` 可降至 **`0.85 ~ 0.95 USDT`/颗**）。
   - 收益估算：`单颗糖果预估价值 = (现货池代币总量 * 实时币价) / 全站实时总糖果数`，并预留 **`20% ~ 30%`** 的末期冲刺稀释余量。
   - **标准狙击策略**：看到新 `CandyDrop` 先去活动页点 **【立即加入】**（0 成本占坑），等到 **活动结束前 6 ~ 12 小时** 再看稀释度与币价——若预估单颗价值仍显著高于成本（建议 `>= 2 倍成本`）再进场刷量，否则 0 磨损放弃。

---

## 3. 简报结构与每日增量去重 (`state.json`)

无论交互式回答还是定时巡检，均按清晰结构组织结果；当用于每日巡检/邮件投递时，对比 `~/.gate-campaign-hunter/state.json`（若不存在则视为空状态）生成四段式简报：

1. **🆕 今日新上线 / 新发现必看**（首次见到的正收益活动）：
   - 每条必须包含：**活动名称**、**官方公告原文链接 (`article/<ID>`)**、**截止时间 (`UTC+8`)**、**奖励介质与真实价值估算**、**成本 vs 收益精算**、**具体操作步骤**。
2. **⏰ 临近截止 / 狙击窗口提醒**（已在 `state.json` 中记录，且距离截止不足 `36 小时` 的未过期活动）：
   - 重点提醒：即将过期的免费盲盒、体验金激活截止、以及 `snipe_check_needed: true` 的 `CandyDrop` 复核窗口。
3. **📌 进行中正收益活动速览**（已推送过且仍在有效期内的活动）：
   - 用紧凑 Markdown 表格汇总（活动名称 / 类别 / 截止时间 `UTC+8` / 官方链接 / 一句话提示）。
4. **🚫 近期新上避坑提示**（新发现但经核查不划算或超门槛的热门活动）：
   - 一句话列明活动名称、`article/<ID>` 链接及具体避坑原因。

*注：定时任务若当日无新增也无临近截止提醒，仍输出简短「Gate 每日巡检平安报（附进行中速览表）」；同时清理 `state.json` 中已过期超过 7 天的旧条目。*

---

## 4. 邮件投递与状态落盘（通用 SMTP 脚本）

本技能自带零依赖 Python 发信脚本，位于 **当前 `SKILL.md` 同目录下的 `scripts/send_digest_email.py`**（根据当前宿主解析对应技能目录，不要硬编码单一宿主路径，例如 `~/.gemini/config/plugins/gate-campaign-hunter/skills/gate-campaign-hunter/scripts/send_digest_email.py`、`~/.claude/skills/gate-campaign-hunter/scripts/send_digest_email.py`、`~/.codex/skills/gate-campaign-hunter/scripts/send_digest_email.py`、`~/.dsh/skills/gate-campaign-hunter/scripts/send_digest_email.py` 等）。

1. 将整理好的 Markdown 简报写入 `~/.gate-campaign-hunter/latest-digest.md`（UTF-8 无 BOM）。
2. 调用发信脚本（自动读取 `~/.gate-campaign-hunter/mail.env` 并支持 QQ / Foxmail / 163 / 126 / Gmail / Outlook 自动识别及 HTML 表格渲染）：
   ```bash
   python3 "<SKILL_DIR>/scripts/send_digest_email.py" \
     --subject "[Gate 每日巡检 YYYY-MM-DD] ..." \
     --body-file ~/.gate-campaign-hunter/latest-digest.md
   ```
3. **原子性落盘要求**：**仅当发信脚本返回退出码 `0`（`EMAIL_SENT_OK`）后**，才更新 `~/.gate-campaign-hunter/state.json` 中的 `last_run_utc8` 与 `seen_articles`；若发信失败，保留原 `state.json` 不变并报错，避免漏报。
