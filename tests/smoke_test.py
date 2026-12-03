#!/usr/bin/env python3
"""Offline smoke tests for gate-campaign-hunter."""

from __future__ import annotations

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

REPO_ROOT = Path(__file__).resolve().parent.parent
SENDER_SCRIPT = REPO_ROOT / "skills" / "gate-campaign-hunter" / "scripts" / "send_digest_email.py"
SKILL_MD = REPO_ROOT / "skills" / "gate-campaign-hunter" / "SKILL.md"


def test_json_manifests() -> None:
    plugin_data = json.loads((REPO_ROOT / "plugin.json").read_text(encoding="utf-8"))
    assert plugin_data["name"] == "gate-campaign-hunter"
    assert (REPO_ROOT / plugin_data["logo"]).is_file()

    profile_data = json.loads(
        (REPO_ROOT / "templates" / "profile.example.json").read_text(encoding="utf-8")
    )
    assert profile_data["capital_usdt_min"] <= profile_data["capital_usdt_max"]
    print("[PASS] JSON manifests valid")


def test_skill_frontmatter() -> None:
    text = SKILL_MD.read_text(encoding="utf-8")
    assert text.startswith("---\n"), "SKILL.md must start with YAML frontmatter"
    _, fm_block, _ = text.split("---\n", 2)
    assert "name: gate-campaign-hunter" in fm_block
    assert "description:" in fm_block
    assert "~/.dsh/gate-campaign-hunter" not in text, "Do not hardcode ~/.dsh runtime state in SKILL.md"
    print("[PASS] SKILL.md frontmatter & portability valid")


def test_email_sender_providers() -> None:
    cases = [
        ("12345678@qq.com", "abcd efgh ijkl mnop", "smtp.qq.com:465 (SSL)", "auth_len=16"),
        ("user@163.com", "secret163", "smtp.163.com:465 (SSL)", "auth_len=9"),
        ("user@gmail.com", "abcd efgh ijkl mnop", "smtp.gmail.com:465 (SSL)", "auth_len=16"),
        ("user@outlook.com", "outlookpass", "smtp.office365.com:587 (STARTTLS)", "auth_len=11"),
    ]
    with tempfile.TemporaryDirectory() as tmpdir:
        tmp = Path(tmpdir)
        md_file = tmp / "digest.md"
        md_file.write_text(
            "# Gate 每日巡检\n\n- **测试条目**：[article/103026](https://www.gate.com/zh/announcements/article/103026)\n\n"
            "| 活动 | 状态 |\n| :--- | :--- |\n| Launchpool | 进行中 |\n",
            encoding="utf-8",
        )
        for user, auth, expected_host, expected_len in cases:
            env = os.environ.copy()
            env["SMTP_USER"] = user
            env["SMTP_AUTH_CODE"] = auth
            env.pop("SMTP_HOST", None)
            env.pop("SMTP_PORT", None)
            env.pop("QQ_SMTP_USER", None)
            env.pop("QQ_SMTP_AUTH_CODE", None)
            proc = subprocess.run(
                [
                    sys.executable,
                    str(SENDER_SCRIPT),
                    "--env-file",
                    str(tmp / "nonexistent.env"),
                    "--subject",
                    "[Gate Test] Digest",
                    "--body-file",
                    str(md_file),
                    "--dry-run",
                ],
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            assert proc.returncode == 0, f"Dry-run failed for {user}: {proc.stderr}"
            assert expected_host in proc.stdout, f"Expected {expected_host}, got: {proc.stdout}"
            assert expected_len in proc.stdout, f"Expected {expected_len}, got: {proc.stdout}"
    print("[PASS] Multi-provider SMTP auto-detection & HTML rendering valid")


def test_windows_installer_if_available() -> None:
    if os.name != "nt":
        print("[SKIP] Non-Windows host; skipping install.ps1 test")
        return
    ps_exe = shutil.which("pwsh") or shutil.which("powershell")
    if not ps_exe:
        print("[SKIP] PowerShell not found; skipping install.ps1 test")
        return

    installer = REPO_ROOT / "scripts" / "install.ps1"
    with tempfile.TemporaryDirectory() as tmpdir:
        proc = subprocess.run(
            [ps_exe, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(installer), "-Target", "all", "-HomeDir", tmpdir],
            capture_output=True,
            text=True,
            check=False,
        )
        assert proc.returncode == 0, f"install.ps1 -Target all failed: {proc.stderr}\n{proc.stdout}"

        home = Path(tmpdir)
        expected = [
            home / ".gemini" / "config" / "plugins" / "gate-campaign-hunter" / "plugin.json",
            home / ".claude" / "skills" / "gate-campaign-hunter" / "SKILL.md",
            home / ".codex" / "skills" / "gate-campaign-hunter" / "agents" / "openai.yaml",
            home / ".dsh" / "skills" / "gate-campaign-hunter" / "scripts" / "send_digest_email.py",
            home / ".cursor" / "skills" / "gate-campaign-hunter" / "SKILL.md",
            home / ".gemini" / "skills" / "gate-campaign-hunter" / "SKILL.md",
            home / ".config" / "opencode" / "skills" / "gate-campaign-hunter" / "SKILL.md",
        ]
        for path in expected:
            assert path.is_file(), f"Missing installed file: {path}"

        proc_un = subprocess.run(
            [ps_exe, "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(installer), "-Uninstall", "-Target", "all", "-HomeDir", tmpdir],
            capture_output=True,
            text=True,
            check=False,
        )
        assert proc_un.returncode == 0, f"install.ps1 -Uninstall failed: {proc_un.stderr}\n{proc_un.stdout}"
        for path in expected:
            assert not path.exists(), f"File still exists after uninstall: {path}"

    print("[PASS] Windows multi-host install.ps1 (-Target all & -Uninstall) valid")


def main() -> int:
    test_json_manifests()
    test_skill_frontmatter()
    test_email_sender_providers()
    test_windows_installer_if_available()
    print("ALL SMOKE TESTS PASSED")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
