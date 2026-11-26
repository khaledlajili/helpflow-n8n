#!/usr/bin/env python3
"""
Stage active KB articles from knowledge-base/index.json into helpflow.kb_ingest_staging.
Supports local Docker Postgres (default) or Neon Postgres (--neon).
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ENV_FILE = ROOT / ".env"
KB = ROOT / "knowledge-base"
INDEX = KB / "index.json"
TMP_DIR = ROOT / ".tmp"
CSV_PATH = TMP_DIR / "kb_stage.csv"

COLUMNS = ["id", "title", "category", "source_url", "version", "content_hash", "body"]


def load_env(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    if not path.exists():
        return values
    for raw_line in path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, _, val = line.partition("=")
        key = key.strip()
        val = val.strip()
        if len(val) >= 2 and val[0] == val[-1] and val[0] in {"'", '"'}:
            val = val[1:-1]
        values[key] = val
    return values


def parse_frontmatter(text: str) -> tuple[dict[str, str], str]:
    if not text.startswith("---\n"):
        raise ValueError("missing front-matter")
    end = text.find("\n---\n", 4)
    if end == -1:
        raise ValueError("unterminated front-matter")

    fm: dict[str, str] = {}
    for line in text[4:end].splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("#") or ":" not in line:
            continue
        key, _, value = line.partition(":")
        fm[key.strip()] = value.strip()

    return fm, text[end + 5 :]


def make_psql(use_neon: bool, env_vals: dict[str, str]):
    if use_neon:
        neon_url = env_vals.get("NEON_DATABASE_URL_DIRECT", "")
        if not neon_url or "replace-me" in neon_url or "user:pass@" in neon_url:
            raise RuntimeError("NEON_DATABASE_URL_DIRECT must be set in .env for --neon")
        if "-pooler" in neon_url:
            raise RuntimeError("NEON_DATABASE_URL_DIRECT must use direct endpoint (no -pooler)")

        def _neon_psql(args: list[str], stdin_path: Path | None = None, capture: bool = False) -> str:
            cmd = ["psql", neon_url, "-v", "ON_ERROR_STOP=1", *args]
            if stdin_path is not None:
                with stdin_path.open("rb") as fh:
                    res = subprocess.run(cmd, check=True, cwd=ROOT, stdin=fh, capture_output=capture, text=capture)
            else:
                res = subprocess.run(cmd, check=True, cwd=ROOT, capture_output=capture, text=capture)
            return res.stdout.strip() if capture and res.stdout else ""

        return _neon_psql

    pg_user = env_vals.get("POSTGRES_USER") or "n8n"
    pg_db = env_vals.get("POSTGRES_DB") or "n8n"

    def _local_psql(args: list[str], stdin_path: Path | None = None, capture: bool = False) -> str:
        cmd = [
            "docker",
            "compose",
            "exec",
            "-T",
            "postgres",
            "psql",
            "-v",
            "ON_ERROR_STOP=1",
            "-U",
            pg_user,
            "-d",
            pg_db,
            *args,
        ]
        if stdin_path is not None:
            with stdin_path.open("rb") as fh:
                res = subprocess.run(cmd, check=True, cwd=ROOT, stdin=fh, capture_output=capture, text=capture)
        else:
            res = subprocess.run(cmd, check=True, cwd=ROOT, capture_output=capture, text=capture)
        return res.stdout.strip() if capture and res.stdout else ""

    return _local_psql


def main() -> int:
    parser = argparse.ArgumentParser(description="Stage KB articles into Postgres.")
    parser.add_argument("--neon", action="store_true", help="Stage into Neon via NEON_DATABASE_URL_DIRECT")
    args = parser.parse_args()

    if not INDEX.exists():
        print(
            "ERROR: knowledge-base/index.json missing. Run python3 scripts/kb-validate.py first.",
            file=sys.stderr,
        )
        return 1

    catalog = json.loads(INDEX.read_text(encoding="utf-8"))
    articles = catalog.get("articles", [])
    if not articles:
        print("ERROR: index.json has no active articles", file=sys.stderr)
        return 1

    env_vals = load_env(ENV_FILE)
    try:
        psql = make_psql(args.neon, env_vals)
    except RuntimeError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1

    TMP_DIR.mkdir(exist_ok=True)
    rows: list[list[object]] = []

    for article in articles:
        path = KB / article["path"]
        raw = path.read_text(encoding="utf-8")
        fm, body = parse_frontmatter(raw)

        for key in ("id", "title", "category", "version"):
            if key not in fm:
                print(f"ERROR: {path}: missing {key}", file=sys.stderr)
                return 1

        if fm["id"] != article["id"]:
            print(f"ERROR: {path}: id mismatch with index", file=sys.stderr)
            return 1

        content_hash = hashlib.sha256(raw.encode("utf-8")).hexdigest()
        rows.append(
            [
                fm["id"],
                fm["title"],
                fm["category"],
                fm.get("source_url", ""),
                int(fm["version"]),
                content_hash,
                body.strip() + "\n",
            ]
        )

    with CSV_PATH.open("w", encoding="utf-8", newline="") as fh:
        writer = csv.writer(fh, lineterminator="\n")
        writer.writerow(COLUMNS)
        writer.writerows(rows)

    psql(["-c", "TRUNCATE helpflow.kb_ingest_staging;"])
    psql(
        [
            "-c",
            "\\copy helpflow.kb_ingest_staging (id,title,category,source_url,version,content_hash,body) FROM STDIN WITH (FORMAT csv, HEADER true)",
        ],
        stdin_path=CSV_PATH,
    )

    staged_count = int(
        psql(["-tAc", "SELECT count(*) FROM helpflow.kb_ingest_staging;"], capture=True)
    )

    print(
        json.dumps(
            {
                "target": "neon" if args.neon else "local",
                "staged": staged_count,
                "csv": str(CSV_PATH.relative_to(ROOT)),
                "bytes": CSV_PATH.stat().st_size,
            },
            indent=2,
        )
    )

    if staged_count != len(articles):
        print(
            f"ERROR: staged {staged_count} rows but index has {len(articles)} articles",
            file=sys.stderr,
        )
        return 1

    return 0


if __name__ == "__main__":
    sys.exit(main())