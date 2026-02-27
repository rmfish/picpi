#!/usr/bin/env python3
import json
import os
import re
import sys
from typing import Any, Dict

import requests


def set_output(name: str, value: str) -> None:
    output_path = os.getenv("GITHUB_OUTPUT")
    if output_path:
        with open(output_path, "a", encoding="utf-8") as f:
            f.write(f"{name}={value}\n")
    else:
        print(f"{name}={value}")


def extract_text(resp_json: Dict[str, Any]) -> str:
    if isinstance(resp_json.get("output_text"), str) and resp_json["output_text"].strip():
        return resp_json["output_text"]

    output = resp_json.get("output")
    if isinstance(output, list):
        parts = []
        for item in output:
            if not isinstance(item, dict):
                continue
            content = item.get("content", [])
            if not isinstance(content, list):
                continue
            for block in content:
                if not isinstance(block, dict):
                    continue
                text = block.get("text")
                if isinstance(text, str):
                    parts.append(text)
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


def main() -> int:
    issue_title = os.getenv("ISSUE_TITLE", "").strip()
    issue_body = os.getenv("ISSUE_BODY", "").strip()
    api_key = os.getenv("OPENAI_API_KEY", "").strip()
    model = os.getenv("AI_MODEL", "gpt-4.1-mini")

    if not api_key:
        set_output("should_fix", "false")
        set_output("reason", "Missing OPENAI_API_KEY secret")
        return 0

    system_prompt = (
        "You are a strict issue triage agent for a Swift macOS app repository. "
        "Decide whether this issue should be auto-fixed by AI safely."
    )
    user_prompt = (
        "Issue title:\n"
        f"{issue_title}\n\n"
        "Issue body:\n"
        f"{issue_body}\n\n"
        "Return JSON only with keys: "
        "should_fix (boolean), reason (string <= 160 chars), scope (small|medium|large). "
        "Set should_fix=true only if this looks deterministic, low-risk, and likely fixable "
        "without external systems or secrets."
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
        timeout=60,
    )

    if response.status_code >= 300:
        set_output("should_fix", "false")
        set_output("reason", f"AI triage request failed: HTTP {response.status_code}")
        return 0

    content = parse_json(extract_text(response.json()))
    should_fix = bool(content.get("should_fix", False))
    reason = str(content.get("reason", "")).strip() or "No reason provided by AI"
    reason = reason.replace("\n", " ")[:160]

    set_output("should_fix", "true" if should_fix else "false")
    set_output("reason", reason)
    return 0


if __name__ == "__main__":
    sys.exit(main())
