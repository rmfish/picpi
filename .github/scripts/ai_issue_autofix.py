#!/usr/bin/env python3
import json
import os
import re
import sys
from pathlib import Path
from typing import Any, Dict, List

import requests


ROOT = Path(".").resolve()
MAX_CONTEXT_CHARS = 120_000
ALLOWED_EXTENSIONS = {".swift", ".md", ".yml", ".yaml", ".sh", ".json"}
SKIP_DIRS = {".git", ".build", "dist"}


def set_output(name: str, value: str) -> None:
    output_path = os.getenv("GITHUB_OUTPUT")
    if output_path:
        with open(output_path, "a", encoding="utf-8") as f:
            f.write(f"{name}={value}\n")
    else:
        print(f"{name}={value}")


def sanitize_line(value: str, limit: int = 200) -> str:
    return value.replace("\n", " ").strip()[:limit]


def extract_text(resp_json: Dict[str, Any]) -> str:
    if isinstance(resp_json.get("output_text"), str) and resp_json["output_text"].strip():
        return resp_json["output_text"]

    output = resp_json.get("output")
    if isinstance(output, list):
        parts: List[str] = []
        for item in output:
            if not isinstance(item, dict):
                continue
            content = item.get("content", [])
            if not isinstance(content, list):
                continue
            for block in content:
                if isinstance(block, dict) and isinstance(block.get("text"), str):
                    parts.append(block["text"])
        if parts:
            return "\n".join(parts)
    return ""


def parse_json(text: str) -> Dict[str, Any]:
    text = text.strip()
    if not text:
        return {}
    try:
        value = json.loads(text)
        return value if isinstance(value, dict) else {}
    except json.JSONDecodeError:
        pass

    match = re.search(r"\{[\s\S]*\}", text)
    if not match:
        return {}
    try:
        value = json.loads(match.group(0))
        return value if isinstance(value, dict) else {}
    except json.JSONDecodeError:
        return {}


def collect_repo_context() -> str:
    chunks: List[str] = []
    used = 0

    files = sorted(p for p in ROOT.rglob("*") if p.is_file())
    for path in files:
        rel = path.relative_to(ROOT)
        if any(part in SKIP_DIRS for part in rel.parts):
            continue
        if "Resources/AppIcon.iconset" in str(rel):
            continue
        if path.suffix.lower() not in ALLOWED_EXTENSIONS:
            continue

        try:
            text = path.read_text(encoding="utf-8")
        except Exception:
            continue

        block = f"\n--- FILE: {rel.as_posix()} ---\n{text}\n"
        if used + len(block) > MAX_CONTEXT_CHARS:
            break
        chunks.append(block)
        used += len(block)

    return "".join(chunks)


def safe_target_path(rel_path: str) -> Path:
    rel = Path(rel_path)
    if rel.is_absolute():
        raise ValueError("absolute path is not allowed")
    if ".." in rel.parts:
        raise ValueError("path traversal is not allowed")
    return (ROOT / rel).resolve()


def main() -> int:
    issue_title = os.getenv("ISSUE_TITLE", "").strip()
    issue_body = os.getenv("ISSUE_BODY", "").strip()
    issue_number = os.getenv("ISSUE_NUMBER", "0").strip()
    api_key = os.getenv("OPENAI_API_KEY", "").strip()
    model = os.getenv("AI_MODEL", "gpt-4.1-mini")

    branch = f"codex/issue-{issue_number}"
    default_commit = f"fix: resolve issue #{issue_number}"
    default_title = f"fix: resolve issue #{issue_number}"

    set_output("branch", branch)
    set_output("commit_message", default_commit)
    set_output("pr_title", default_title)

    if not api_key:
        set_output("changed_files", "0")
        set_output("reason", "Missing OPENAI_API_KEY secret")
        return 0

    context = collect_repo_context()
    if not context:
        set_output("changed_files", "0")
        set_output("reason", "No repository context available")
        return 0

    system_prompt = (
        "You are an autonomous patch generator for a Swift macOS project. "
        "Generate only safe, minimal fixes that directly address the issue."
    )
    user_prompt = (
        "Issue title:\n"
        f"{issue_title}\n\n"
        "Issue body:\n"
        f"{issue_body}\n\n"
        "Repository context (partial):\n"
        f"{context}\n\n"
        "Return JSON only with keys:\n"
        "- should_apply (boolean)\n"
        "- reason (string <= 180 chars)\n"
        "- commit_message (string)\n"
        "- pr_title (string)\n"
        "- edits (array of objects: {path, content})\n\n"
        "Rules:\n"
        "- Only edit text files.\n"
        "- Use full final content for each edited file.\n"
        "- Do not edit binary/icon files.\n"
        "- Keep changes small and focused.\n"
        "- If uncertain, set should_apply=false and edits=[]."
    )

    response = requests.post(
        "https://api.openai.com/v1/responses",
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": "application/json",
        },
        json={
            "model": model,
            "input": [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ],
            "temperature": 0.1,
        },
        timeout=120,
    )

    if response.status_code >= 300:
        set_output("changed_files", "0")
        set_output("reason", f"AI autofix request failed: HTTP {response.status_code}")
        return 0

    result = parse_json(extract_text(response.json()))
    should_apply = bool(result.get("should_apply", False))
    reason = sanitize_line(str(result.get("reason", "") or "No reason provided"), 180)
    commit_message = sanitize_line(str(result.get("commit_message", "") or default_commit), 140)
    pr_title = sanitize_line(str(result.get("pr_title", "") or default_title), 140)
    edits = result.get("edits", [])
    if not isinstance(edits, list):
        edits = []

    set_output("commit_message", commit_message)
    set_output("pr_title", pr_title)

    if not should_apply or not edits:
        set_output("changed_files", "0")
        set_output("reason", reason)
        return 0

    changed_count = 0
    for item in edits:
        if not isinstance(item, dict):
            continue

        rel_path = item.get("path")
        content = item.get("content")
        if not isinstance(rel_path, str) or not isinstance(content, str):
            continue

        try:
            target = safe_target_path(rel_path)
        except ValueError:
            continue

        try:
            target.relative_to(ROOT)
        except ValueError:
            continue

        if target.suffix.lower() not in ALLOWED_EXTENSIONS:
            continue
        if "Resources/AppIcon.iconset" in target.as_posix():
            continue

        old_content = ""
        if target.exists():
            try:
                old_content = target.read_text(encoding="utf-8")
            except Exception:
                continue

        if old_content == content:
            continue

        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(content, encoding="utf-8")
        changed_count += 1

    set_output("changed_files", str(changed_count))
    set_output("reason", reason if reason else "Patch applied")
    return 0


if __name__ == "__main__":
    sys.exit(main())
