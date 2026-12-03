#!/usr/bin/env python3
"""Zero-dependency SMTP email sender with Markdown-to-HTML rendering.

Supports QQ/Foxmail, 163, 126, Gmail, Outlook, and custom SMTP servers via
standard library only. Designed for any coding agent (AGY, Claude Code, Codex,
DSH, Cursor, Gemini CLI, OpenCode) running interactive or scheduled digests.
"""

from __future__ import annotations

import argparse
from datetime import datetime, timedelta, timezone
from email.message import EmailMessage
from email.utils import formataddr
import html
import os
from pathlib import Path
import re
import smtplib
import ssl
import sys

UTC_PLUS_8 = timezone(timedelta(hours=8))

PROVIDER_DEFAULTS: dict[str, tuple[str, int, bool, bool]] = {
    # domain: (host, port, use_ssl, strip_auth_spaces)
    "qq.com": ("smtp.qq.com", 465, True, True),
    "foxmail.com": ("smtp.qq.com", 465, True, True),
    "vip.qq.com": ("smtp.qq.com", 465, True, True),
    "163.com": ("smtp.163.com", 465, True, False),
    "126.com": ("smtp.126.com", 465, True, False),
    "gmail.com": ("smtp.gmail.com", 465, True, True),
    "outlook.com": ("smtp.office365.com", 587, False, False),
    "hotmail.com": ("smtp.office365.com", 587, False, False),
    "live.com": ("smtp.office365.com", 587, False, False),
}

INLINE_TOKEN_RE = re.compile(
    r"(`[^`]+`|\[[^\]]+\]\(https?://[^)\s]+\)|\*\*[^*]+\*\*|https?://[^\s<>()]+)"
)


def default_home_dir() -> Path:
    """Resolve runtime directory from $GATE_HUNTER_HOME or ~/.gate-campaign-hunter."""
    override = os.environ.get("GATE_HUNTER_HOME", "").strip()
    if override:
        return Path(override).expanduser()
    return Path.home() / ".gate-campaign-hunter"


def default_env_path() -> Path:
    """Return the default mail.env path, with legacy fallback if present."""
    primary = default_home_dir() / "mail.env"
    if primary.is_file():
        return primary
    legacy = Path.home() / ".dsh" / "gate-campaign-hunter" / "mail.env"
    if legacy.is_file():
        return legacy
    return primary


def parse_env_file(env_path: Path) -> dict[str, str]:
    """Parse KEY=VALUE lines from an env file without mutating os.environ."""
    values: dict[str, str] = {}
    if not env_path.is_file():
        return values
    for raw_line in env_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, val = line.split("=", 1)
        key = key.strip()
        val = val.strip()
        if len(val) >= 2 and val[0] == val[-1] and val[0] in {"'", '"'}:
            val = val[1:-1]
        if key:
            values[key] = val
    return values


def infer_provider_settings(smtp_user: str) -> tuple[str, int, bool, bool]:
    """Infer SMTP host, port, SSL/STARTTLS mode, and space-stripping from email domain."""
    if "@" in smtp_user:
        domain = smtp_user.rsplit("@", 1)[1].strip().lower()
        if domain in PROVIDER_DEFAULTS:
            return PROVIDER_DEFAULTS[domain]
    return ("smtp.qq.com", 465, True, True)


def load_mail_config(env_path: Path, cli_to: str | None) -> dict[str, str | int | bool]:
    """Load SMTP settings supporting both generic keys and legacy QQ_* keys."""
    file_cfg = parse_env_file(env_path)

    def pick_any(keys: tuple[str, ...], default: str = "") -> str:
        for key in keys:
            env_val = os.environ.get(key)
            if env_val is not None and env_val.strip() != "":
                return env_val.strip()
        for key in keys:
            file_val = file_cfg.get(key)
            if file_val is not None and file_val.strip() != "":
                return file_val.strip()
        return default

    smtp_user = pick_any(("SMTP_USER", "QQ_SMTP_USER"))
    inferred_host, inferred_port, inferred_ssl, strip_spaces = infer_provider_settings(smtp_user)

    raw_auth = pick_any(("SMTP_AUTH_CODE", "SMTP_PASS", "SMTP_PASSWORD", "QQ_SMTP_AUTH_CODE"))
    auth_code = re.sub(r"\s+", "", raw_auth) if strip_spaces else raw_auth

    mail_to = cli_to.strip() if cli_to else pick_any(("MAIL_TO", "QQ_MAIL_TO"), smtp_user)
    smtp_host = pick_any(("SMTP_HOST", "QQ_SMTP_HOST"), inferred_host)
    port_str = pick_any(("SMTP_PORT", "QQ_SMTP_PORT"), str(inferred_port))
    smtp_port = int(port_str)
    use_ssl = smtp_port == 465 if port_str != str(inferred_port) else inferred_ssl
    from_name = pick_any(("MAIL_FROM_NAME",), "Gate 活动巡检")

    return {
        "smtp_user": smtp_user,
        "auth_code": auth_code,
        "mail_to": mail_to,
        "smtp_host": smtp_host,
        "smtp_port": smtp_port,
        "use_ssl": use_ssl,
        "from_name": from_name,
    }


def render_inline(text: str) -> str:
    """Escape HTML and convert inline Markdown tokens (code, links, bold, URLs)."""
    parts: list[str] = []
    pos = 0
    for match in INLINE_TOKEN_RE.finditer(text):
        if match.start() > pos:
            parts.append(html.escape(text[pos : match.start()]))
        token = match.group(0)
        if token.startswith("`") and token.endswith("`"):
            code_text = html.escape(token[1:-1])
            parts.append(
                "<code style=\"background:#f1f5f9;color:#0f172a;padding:1px 5px;"
                "border-radius:4px;font-family:Consolas,Monaco,monospace;font-size:13px;\">"
                f"{code_text}</code>"
            )
        elif token.startswith("[") and "](" in token and token.endswith(")"):
            label, url = token[1:-1].split("](", 1)
            safe_url = html.escape(url, quote=True)
            safe_label = html.escape(label)
            parts.append(
                f'<a href="{safe_url}" style="color:#2563eb;text-decoration:none;'
                f'font-weight:500;">{safe_label}</a>'
            )
        elif token.startswith("**") and token.endswith("**"):
            bold_text = html.escape(token[2:-2])
            parts.append(f'<strong style="color:#0f172a;">{bold_text}</strong>')
        else:
            stripped = token.rstrip(".,;:!?。，；：！？")
            trailing = token[len(stripped) :]
            safe_url = html.escape(stripped, quote=True)
            parts.append(
                f'<a href="{safe_url}" style="color:#2563eb;text-decoration:none;'
                f'word-break:break-all;">{html.escape(stripped)}</a>'
                f"{html.escape(trailing)}"
            )
        pos = match.end()
    if pos < len(text):
        parts.append(html.escape(text[pos:]))
    return "".join(parts)


def is_table_separator(line: str) -> bool:
    """Return True if a Markdown line is a pipe-table alignment separator."""
    stripped = line.strip()
    if "|" not in stripped:
        return False
    cells = [c.strip() for c in stripped.strip("|").split("|")]
    return bool(cells) and all(re.fullmatch(r":?-{3,}:?", c) for c in cells)


def split_table_row(line: str) -> list[str]:
    """Split a Markdown pipe-table row into trimmed cell strings."""
    return [c.strip() for c in line.strip().strip("|").split("|")]


def markdown_to_html(md_text: str, title: str) -> str:
    """Convert common Markdown constructs into clean, inline-styled email HTML."""
    lines = md_text.replace("\r\n", "\n").split("\n")
    blocks: list[str] = []
    i = 0

    while i < len(lines):
        line = lines[i]
        stripped = line.strip()

        if not stripped:
            i += 1
            continue

        if re.fullmatch(r"[-*_]{3,}", stripped):
            blocks.append('<hr style="border:none;border-top:1px solid #e2e8f0;margin:18px 0;">')
            i += 1
            continue

        heading_match = re.match(r"^(#{1,4})\s+(.+)$", stripped)
        if heading_match:
            level = len(heading_match.group(1))
            content = render_inline(heading_match.group(2).strip())
            styles = {
                1: "font-size:20px;line-height:1.35;margin:0 0 14px 0;color:#0f172a;border-bottom:2px solid #2563eb;padding-bottom:8px;",
                2: "font-size:17px;line-height:1.4;margin:20px 0 10px 0;color:#1e293b;border-left:4px solid #2563eb;padding-left:10px;",
                3: "font-size:15px;line-height:1.4;margin:14px 0 8px 0;color:#0f172a;",
                4: "font-size:14px;line-height:1.4;margin:10px 0 6px 0;color:#334155;",
            }[level]
            blocks.append(f'<h{level} style="{styles}">{content}</h{level}>')
            i += 1
            continue

        if "|" in stripped and i + 1 < len(lines) and is_table_separator(lines[i + 1]):
            headers = split_table_row(stripped)
            i += 2
            rows: list[list[str]] = []
            while i < len(lines) and "|" in lines[i].strip() and lines[i].strip():
                rows.append(split_table_row(lines[i]))
                i += 1
            th_html = "".join(
                '<th style="background:#f8fafc;color:#334155;font-weight:600;text-align:left;'
                'padding:8px 10px;border:1px solid #e2e8f0;font-size:13px;">'
                f"{render_inline(h)}</th>"
                for h in headers
            )
            tr_html_list: list[str] = []
            for row in rows:
                padded = row + [""] * max(0, len(headers) - len(row))
                tds = "".join(
                    '<td style="padding:8px 10px;border:1px solid #e2e8f0;'
                    'font-size:13px;color:#1e293b;vertical-align:top;">'
                    f"{render_inline(cell)}</td>"
                    for cell in padded[: len(headers)]
                )
                tr_html_list.append(f"<tr>{tds}</tr>")
            blocks.append(
                '<div style="overflow-x:auto;margin:12px 0;">'
                '<table style="border-collapse:collapse;width:100%;background:#ffffff;">'
                f"<thead><tr>{th_html}</tr></thead>"
                f"<tbody>{''.join(tr_html_list)}</tbody>"
                "</table></div>"
            )
            continue

        if stripped.startswith(">"):
            quote_lines: list[str] = []
            while i < len(lines) and lines[i].strip().startswith(">"):
                quote_lines.append(lines[i].strip().lstrip(">").strip())
                i += 1
            quote_html = "<br>".join(render_inline(q) for q in quote_lines)
            blocks.append(
                '<blockquote style="margin:12px 0;padding:10px 14px;background:#f8fafc;'
                'border-left:4px solid #94a3b8;color:#334155;font-size:13.5px;line-height:1.6;">'
                f"{quote_html}</blockquote>"
            )
            continue

        if re.match(r"^[-*+]\s+", stripped):
            items: list[str] = []
            while i < len(lines) and re.match(r"^\s*[-*+]\s+", lines[i]):
                item_text = re.sub(r"^\s*[-*+]\s+", "", lines[i]).strip()
                items.append(f'<li style="margin:4px 0;">{render_inline(item_text)}</li>')
                i += 1
            blocks.append(
                '<ul style="margin:8px 0 12px 0;padding-left:20px;color:#1e293b;'
                f'font-size:14px;line-height:1.65;">{"".join(items)}</ul>'
            )
            continue

        if re.match(r"^\d+\.\s+", stripped):
            items = []
            while i < len(lines) and re.match(r"^\s*\d+\.\s+", lines[i]):
                item_text = re.sub(r"^\s*\d+\.\s+", "", lines[i]).strip()
                items.append(f'<li style="margin:4px 0;">{render_inline(item_text)}</li>')
                i += 1
            blocks.append(
                '<ol style="margin:8px 0 12px 0;padding-left:20px;color:#1e293b;'
                f'font-size:14px;line-height:1.65;">{"".join(items)}</ol>'
            )
            continue

        para_lines: list[str] = []
        while i < len(lines):
            cur = lines[i].strip()
            if (
                not cur
                or re.match(r"^(#{1,4})\s+", cur)
                or re.fullmatch(r"[-*_]{3,}", cur)
                or cur.startswith(">")
                or re.match(r"^[-*+]\s+", cur)
                or re.match(r"^\d+\.\s+", cur)
                or ("|" in cur and i + 1 < len(lines) and is_table_separator(lines[i + 1]))
            ):
                break
            para_lines.append(cur)
            i += 1
        para_html = "<br>".join(render_inline(p) for p in para_lines)
        blocks.append(
            '<p style="margin:8px 0 12px 0;color:#1e293b;font-size:14px;line-height:1.65;">'
            f"{para_html}</p>"
        )

    safe_title = html.escape(title)
    body = "\n".join(blocks)
    return (
        "<!DOCTYPE html>"
        '<html lang="zh-CN"><head><meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width,initial-scale=1">'
        f"<title>{safe_title}</title></head>"
        '<body style="margin:0;padding:16px;background:#f1f5f9;'
        'font-family:-apple-system,BlinkMacSystemFont,Segoe UI,PingFang SC,Microsoft YaHei,sans-serif;">'
        '<div style="max-width:720px;margin:0 auto;background:#ffffff;border-radius:10px;'
        'padding:22px 24px;border:1px solid #e2e8f0;">'
        f"{body}"
        '<hr style="border:none;border-top:1px solid #e2e8f0;margin:20px 0 12px 0;">'
        '<p style="margin:0;color:#64748b;font-size:12px;">'
        "由 gate-campaign-hunter 自动巡检生成 · 交易前请以 Gate 官网公告中心最新条款为准。"
        "</p></div></body></html>"
    )


def send_email(cfg: dict[str, str | int | bool], subject: str, body_md: str) -> None:
    """Send a multipart/alternative UTF-8 email via SMTP SSL or STARTTLS."""
    mail_to = str(cfg["mail_to"])
    smtp_user = str(cfg["smtp_user"])
    auth_code = str(cfg["auth_code"])
    from_name = str(cfg["from_name"])
    host = str(cfg["smtp_host"])
    port = int(cfg["smtp_port"])
    use_ssl = bool(cfg["use_ssl"])

    recipients = [addr.strip() for addr in mail_to.split(",") if addr.strip()]
    if not recipients:
        raise ValueError("MAIL_TO / SMTP_USER 均为空，无法确定收件人。")

    msg = EmailMessage()
    msg["Subject"] = subject
    msg["From"] = formataddr((from_name, smtp_user))
    msg["To"] = ", ".join(recipients)
    msg.set_content(body_md, subtype="plain", charset="utf-8")
    msg.add_alternative(markdown_to_html(body_md, subject), subtype="html", charset="utf-8")

    context = ssl.create_default_context()
    if use_ssl:
        with smtplib.SMTP_SSL(host, port, timeout=30, context=context) as server:
            server.login(smtp_user, auth_code)
            server.send_message(msg)
    else:
        with smtplib.SMTP(host, port, timeout=30) as server:
            server.ehlo()
            server.starttls(context=context)
            server.ehlo()
            server.login(smtp_user, auth_code)
            server.send_message(msg)


def build_test_markdown(cfg: dict[str, str | int | bool]) -> str:
    """Generate a diagnostic Markdown body for --test."""
    now_str = datetime.now(UTC_PLUS_8).strftime("%Y-%m-%d %H:%M:%S (UTC+8)")
    return (
        "# Gate 活动巡检邮件连通性测试\n\n"
        f"- **发送时间**：`{now_str}`\n"
        f"- **SMTP 服务器**：`{cfg['smtp_host']}:{cfg['smtp_port']}`\n"
        "- **渲染状态**：支持标题、列表、链接与下方表格样式\n\n"
        "| 检查项 | 状态 | 说明 |\n"
        "| :--- | :--- | :--- |\n"
        "| SMTP 认证 | ✅ 正常 | 授权码/应用密码登录成功 |\n"
        "| HTML 邮件渲染 | ✅ 正常 | 移动端自适应排版 |\n\n"
        "> 收到此邮件说明服务器定时发送通路已打通，接下来可以跑一次正式 Gate 活动巡检。\n"
    )


def main() -> int:
    default_env = default_env_path()
    parser = argparse.ArgumentParser(
        description="Send Markdown Gate campaign digests via SMTP (QQ/163/Gmail/Outlook/Custom)."
    )
    parser.add_argument(
        "--env-file",
        default=str(default_env),
        help=f"Path to mail.env file (default: {default_env})",
    )
    parser.add_argument("--subject", help="Email subject line")
    parser.add_argument("--body-file", help="Path to UTF-8 Markdown body file")
    parser.add_argument("--to", help="Override recipient email(s), comma-separated")
    parser.add_argument(
        "--test",
        action="store_true",
        help="Send a diagnostic test email to verify SMTP connectivity",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Render HTML and validate config without connecting to SMTP",
    )
    args = parser.parse_args()

    cfg = load_mail_config(Path(args.env_file).expanduser(), args.to)

    if args.test:
        now_day = datetime.now(UTC_PLUS_8).strftime("%Y-%m-%d")
        subject = args.subject or f"[Gate 巡检测试] 邮件连通性验证 ({now_day})"
        body_md = build_test_markdown(cfg)
    else:
        if not args.subject or not args.body_file:
            parser.error("非 --test 模式下必须同时提供 --subject 和 --body-file。")
        body_path = Path(args.body_file).expanduser()
        if not body_path.is_file():
            print(f"ERROR: 找不到简报文件: {body_path}", file=sys.stderr)
            return 2
        subject = args.subject.strip()
        body_md = body_path.read_text(encoding="utf-8")

    rendered_html = markdown_to_html(body_md, subject)

    if args.dry_run:
        user_display = cfg["smtp_user"] or "<未配置 SMTP_USER>"
        to_display = cfg["mail_to"] or "<未配置 MAIL_TO>"
        auth_len = len(str(cfg["auth_code"]))
        mode = "SSL" if cfg["use_ssl"] else "STARTTLS"
        print(
            f"DRY-RUN OK | host={cfg['smtp_host']}:{cfg['smtp_port']} ({mode}) | "
            f"from={user_display} | to={to_display} | auth_len={auth_len} | "
            f"subject={subject} | html_bytes={len(rendered_html.encode('utf-8'))}"
        )
        return 0

    if not cfg["smtp_user"] or not cfg["auth_code"]:
        print(
            "ERROR: 缺少 SMTP_USER 或 SMTP_AUTH_CODE (或兼容变量 QQ_SMTP_USER / QQ_SMTP_AUTH_CODE)。"
            f"请检查 {Path(args.env_file).expanduser()} 或环境变量。",
            file=sys.stderr,
        )
        return 2

    try:
        send_email(cfg, subject, body_md)
    except smtplib.SMTPAuthenticationError as exc:
        print(
            f"ERROR: SMTP 认证失败 ({exc.smtp_code})。"
            "请确认使用的是邮箱【SMTP 授权码 / 应用专用密码】而非网页登录密码。",
            file=sys.stderr,
        )
        return 1
    except Exception as exc:  # noqa: BLE001
        print(f"ERROR: 发送邮件失败: {exc}", file=sys.stderr)
        return 1

    print(f"EMAIL_SENT_OK | to={cfg['mail_to']} | subject={subject}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
