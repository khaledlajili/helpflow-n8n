#!/usr/bin/env python3
"""
Validate HelpFlow knowledge-base articles and emit knowledge-base/index.json.
"""
from __future__ import annotations

import hashlib
import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
KB = ROOT / "knowledge-base"
OUT = KB / "index.json"

ALLOWED_CATEGORIES = {
    "account_access",
    "billing",
    "bug_or_outage",
    "product_how_to",
    "integrations",
    "data_privacy_or_deletion",
    "feature_request",
    "other",
}
ALLOWED_STATUS = {"draft", "active", "inactive"}
REQUIRED_FIELDS = [
    "id",
    "title",
    "version",
    "status",
    "category",
    "last_reviewed",
    "source_url",
]
IGNORED_FILENAMES = {"README.md", "README.kb.md", "index.md"}

ID_RE = re.compile(r"^[a-z0-9]+(?:-[a-z0-9]+)*$")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
H1_RE = re.compile(r"^#\s+(.+?)\s*$", re.MULTILINE)

MIN_BODY_CHARS = 200
MIN_ACTIVE_ARTICLES = 20


def parse_frontmatter(text: str) -> tuple[dict[str, str] | None, str]:
    """Parse simple `key: value` YAML front-matter and return (frontmatter, body)."""
    if not text.startswith("---\n"):
        return None, text
    end = text.find("\n---\n", 4)
    if end == -1:
        return None, text

    fm: dict[str, str] = {}
    for line in text[4:end].splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("#") or ":" not in line:
            continue
        key, _, value = line.partition(":")
        fm[key.strip()] = value.strip()

    return fm, text[end + 5 :]


def main() -> int:
    if not KB.exists():
        print(f"ERROR: {KB} does not exist", file=sys.stderr)
        return 1

    errors: list[str] = []
    articles: list[dict] = []

    md_files = sorted(
        p for p in KB.rglob("*.md") if p.name not in IGNORED_FILENAMES
    )

    for path in md_files:
        rel = path.relative_to(KB)
        text = path.read_text(encoding="utf-8")
        fm, body = parse_frontmatter(text)

        if fm is None:
            errors.append(f"{rel}: missing YAML front-matter")
            continue

        for field in REQUIRED_FIELDS:
            if field not in fm or fm[field] == "":
                errors.append(f"{rel}: missing required field '{field}'")

        if "id" in fm:
            if not ID_RE.match(fm["id"]):
                errors.append(f"{rel}: id '{fm['id']}' is not lowercase kebab-case")
            if fm["id"] != path.stem:
                errors.append(
                    f"{rel}: id '{fm['id']}' does not match filename '{path.stem}'"
                )

        if "status" in fm and fm["status"] not in ALLOWED_STATUS:
            errors.append(f"{rel}: invalid status '{fm['status']}'")

        if "category" in fm and fm["category"] not in ALLOWED_CATEGORIES:
            errors.append(f"{rel}: invalid category '{fm['category']}'")

        version_int: int | None = None
        if "version" in fm:
            try:
                version_int = int(fm["version"])
            except ValueError:
                errors.append(f"{rel}: version '{fm['version']}' is not an integer")

        if "last_reviewed" in fm:
            value = fm["last_reviewed"]
            if not DATE_RE.match(value):
                errors.append(f"{rel}: last_reviewed '{value}' is not YYYY-MM-DD")
            else:
                try:
                    datetime.strptime(value, "%Y-%m-%d")
                except ValueError:
                    errors.append(f"{rel}: last_reviewed '{value}' is not a real date")

        if "source_url" in fm:
            url = fm["source_url"]
            if not url.startswith(("https://", "http://")):
                errors.append(f"{rel}: source_url must start with http(s)://")
            if "example.invalid" in url:
                errors.append(
                    f"{rel}: source_url must not use example.invalid"
                )

        if "title" in fm:
            match = H1_RE.search(body)
            if not match:
                errors.append(f"{rel}: no H1 heading found in body")
            elif match.group(1).strip() != fm["title"]:
                errors.append(
                    f"{rel}: H1 '{match.group(1).strip()}' does not match title '{fm['title']}'"
                )

        body_stripped = body.strip()
        if len(body_stripped) < MIN_BODY_CHARS:
            errors.append(
                f"{rel}: body too short ({len(body_stripped)} chars < {MIN_BODY_CHARS})"
            )

        articles.append(
            {
                "id": fm.get("id"),
                "title": fm.get("title"),
                "version": version_int,
                "status": fm.get("status"),
                "category": fm.get("category"),
                "last_reviewed": fm.get("last_reviewed"),
                "source_url": fm.get("source_url"),
                "path": str(rel),
                "size_bytes": len(text.encode("utf-8")),
                "content_hash": hashlib.sha256(text.encode("utf-8")).hexdigest(),
            }
        )

    seen_ids: set[str] = set()
    for article in articles:
        article_id = article.get("id")
        if not article_id:
            continue
        if article_id in seen_ids:
            errors.append(f"duplicate id: {article_id}")
        seen_ids.add(article_id)

    active = [a for a in articles if a.get("status") == "active"]
    if len(active) < MIN_ACTIVE_ARTICLES:
        errors.append(
            f"only {len(active)} active article(s); requires >= {MIN_ACTIVE_ARTICLES}"
        )

    print(f"Scanned {len(md_files)} markdown file(s) in {KB.relative_to(ROOT)}")
    print(f"Active articles: {len(active)}")
    print(f"Errors: {len(errors)}")

    for err in errors:
        print(f"  ERROR: {err}", file=sys.stderr)

    if errors:
        return 1

    active_sorted = sorted(active, key=lambda a: a["id"])
    catalog = {
        "generated_at": datetime.now(timezone.utc)
        .replace(microsecond=0)
        .isoformat()
        .replace("+00:00", "Z"),
        "count": len(active_sorted),
        "articles": active_sorted,
    }
    OUT.write_text(json.dumps(catalog, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(f"Wrote {OUT.relative_to(ROOT)} ({len(active_sorted)} active articles)")
    return 0


if __name__ == "__main__":
    sys.exit(main())