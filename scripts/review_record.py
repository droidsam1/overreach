"""Validate and render the version 1 review record shared by review tools."""

import json
import re
from html import escape

SHA = re.compile(r"[0-9a-f]{40}")


def validate_review(record):
    if (not isinstance(record, dict)
            or record.keys() != {"format", "version", "headSha", "reviewer", "verdict", "findings"}
            or record["format"] != "overreach.review"
            or type(record["version"]) is not int or record["version"] != 1):
        raise ValueError("expected an overreach.review version 1 record")
    if not isinstance(record["headSha"], str) or not SHA.fullmatch(record["headSha"]):
        raise ValueError("headSha must be a full lowercase Git SHA")
    if not isinstance(record["reviewer"], str) or not record["reviewer"].strip():
        raise ValueError("reviewer must identify the harness and model")
    findings = record["findings"]
    if not isinstance(findings, list):
        raise ValueError("findings must be a list")
    for finding in findings:
        if (not isinstance(finding, dict)
                or finding.keys() != {"severity", "file", "line", "rule", "fix"}
                or finding["severity"] not in ("blocking", "minor")
                or type(finding["line"]) is not int or finding["line"] < 1
                or any(not isinstance(finding[key], str) or not finding[key].strip()
                       for key in ("file", "rule", "fix"))):
            raise ValueError("each finding needs severity, file, a positive line, rule and fix")
    verdict = "changes" if any(item["severity"] == "blocking" for item in findings) else "pass"
    if record["verdict"] != verdict:
        raise ValueError(f"verdict must be {verdict} for these findings")


def render_review(record):
    validate_review(record)
    reviewer = markdown_text(record["reviewer"])
    lines = [f"**Independent review: {record['verdict']}** by {reviewer} at `{record['headSha']}`.", ""]
    for finding in record["findings"]:
        location = markdown_text(finding["file"])
        rule = markdown_text(finding["rule"])
        fix = markdown_text(finding["fix"])
        lines.append(f"- **{finding['severity']}** {location}:{finding['line']} — {rule}. {fix}")
    if not record["findings"]:
        lines.append("No findings.")
    # Keep user-supplied strings from ending the hidden comment or adding a second marker.
    payload = json.dumps(record, separators=(",", ":"), ensure_ascii=True)
    payload = payload.replace("<", r"\u003c").replace(">", r"\u003e").replace("--", r"\u002d\u002d")
    return "\n".join([*lines, "", f"<!-- overreach-review {payload} -->", ""])


def markdown_text(value):
    value = escape(" ".join(value.splitlines()), quote=False)
    return re.sub(r"([\\`*_{}\[\]@])", r"\\\1", value)


def latest_review(comments, head):
    """Return the newest valid owner-posted record for the given commit."""
    for comment in sorted(comments, key=lambda item: item["id"], reverse=True):
        if comment.get("author_association") != "OWNER":
            continue
        body = (comment.get("body") or "").replace("\r\n", "\n")
        markers = re.findall(r"^<!-- overreach-review (.+) -->$", body, re.MULTILINE)
        if len(markers) != 1:
            continue
        try:
            record = json.loads(markers[0])
            validate_review(record)
        except ValueError:
            continue
        if record["headSha"] == head:
            return record
    return None
