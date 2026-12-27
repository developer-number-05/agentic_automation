"""Optional Google Sheets mirror for Startup & Client Scout.

Mirrors `ideas`, `outreach_emails`, and `daily_summaries` from Supabase into
3 Google Sheet tabs:
  - `Problems & Ideas`
  - `Leads & Gigs`
  - `Run Log`

If `GOOGLE_SHEETS_CREDENTIALS_JSON` is unset or `--dry-run` is passed, skips
all Google API calls cleanly with exit code 0 (never breaks the pipeline).
"""

from __future__ import annotations

import argparse
import json
import os
from typing import Any
from urllib.parse import quote

import requests

from common import get_logger, get_supabase_client

logger = get_logger("sheet_sync")

DEFAULT_SHEET_ID = "1_60gsphSLs1xOjugBoRYtKpaCNkHPFTFcz-a-o-ouIQ"
SHEETS_SCOPE = "https://www.googleapis.com/auth/spreadsheets"
SHEETS_API_BASE = "https://sheets.googleapis.com/v4/spreadsheets"

TAB_IDEAS = "Problems & Ideas"
TAB_LEADS = "Leads & Gigs"
TAB_RUN_LOG = "Run Log"


def _get_access_token(creds_json_raw: str) -> str:
    try:
        from google.auth.transport.requests import Request
        from google.oauth2 import service_account
    except ImportError as exc:
        raise RuntimeError(
            "google-auth is required for sheet sync. Install via `pip install -r pipeline/requirements.txt`."
        ) from exc

    info = json.loads(creds_json_raw)
    creds = service_account.Credentials.from_service_account_info(info, scopes=[SHEETS_SCOPE])
    creds.refresh(Request())
    if not creds.token:
        raise RuntimeError("Failed to obtain Google OAuth access token.")
    return str(creds.token)


def _ensure_tabs(sheet_id: str, headers: dict[str, str], tab_names: list[str]) -> None:
    meta_resp = requests.get(
        f"{SHEETS_API_BASE}/{sheet_id}",
        headers=headers,
        params={"fields": "sheets.properties.title"},
        timeout=20,
    )
    meta_resp.raise_for_status()
    existing = {
        s["properties"]["title"]
        for s in meta_resp.json().get("sheets", [])
        if "properties" in s and "title" in s["properties"]
    }
    missing = [name for name in tab_names if name not in existing]
    if not missing:
        return

    body = {
        "requests": [{"addSheet": {"properties": {"title": name}}} for name in missing]
    }
    resp = requests.post(
        f"{SHEETS_API_BASE}/{sheet_id}:batchUpdate",
        headers=headers,
        json=body,
        timeout=20,
    )
    resp.raise_for_status()


def _replace_tab_values(
    sheet_id: str,
    headers: dict[str, str],
    tab_name: str,
    rows: list[list[Any]],
) -> None:
    encoded_range = quote(f"'{tab_name}'!A1:ZZ", safe="")
    clear_resp = requests.post(
        f"{SHEETS_API_BASE}/{sheet_id}/values/{encoded_range}:clear",
        headers=headers,
        timeout=20,
    )
    clear_resp.raise_for_status()

    write_range = quote(f"'{tab_name}'!A1", safe="")
    put_resp = requests.put(
        f"{SHEETS_API_BASE}/{sheet_id}/values/{write_range}",
        headers=headers,
        params={"valueInputOption": "RAW"},
        json={"values": rows},
        timeout=20,
    )
    put_resp.raise_for_status()


def _ideas_rows(records: list[dict[str, Any]]) -> list[list[Any]]:
    header = [
        "run_date",
        "status",
        "score",
        "problem_key",
        "name",
        "pitch",
        "target_buyer",
        "price_idea",
        "core_feature",
        "gap",
        "how_it_dies",
        "user_status",
        "primary_source_url",
    ]
    rows: list[list[Any]] = [header]
    for r in records:
        rows.append([str(r.get(col) if r.get(col) is not None else "") for col in header])
    return rows


def _leads_rows(records: list[dict[str, Any]]) -> list[list[Any]]:
    header = [
        "run_date",
        "status",
        "lead_name",
        "to_email",
        "market",
        "budget_signal",
        "subject",
        "sent_at",
        "source_url",
    ]
    rows: list[list[Any]] = [header]
    for r in records:
        rows.append([str(r.get(col) if r.get(col) is not None else "") for col in header])
    return rows


def _summary_rows(records: list[dict[str, Any]]) -> list[list[Any]]:
    header = [
        "run_date",
        "pass_count",
        "hold_count",
        "killed_count",
        "rising_count",
        "emails_ready_count",
        "best_quote",
        "best_quote_url",
        "blocked_sources",
        "summary_text",
    ]
    rows: list[list[Any]] = [header]
    for r in records:
        vals: list[Any] = []
        for col in header:
            val = r.get(col)
            if isinstance(val, list):
                vals.append(", ".join(str(x) for x in val))
            else:
                vals.append(str(val) if val is not None else "")
        rows.append(vals)
    return rows


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Optional Google Sheets sync for Startup & Client Scout."
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Skip Google Sheets API calls and exit cleanly.",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    if args.dry_run:
        logger.info("Sheet sync skipped (--dry-run enabled).")
        return 0

    creds_raw = os.getenv("GOOGLE_SHEETS_CREDENTIALS_JSON", "").strip()
    if not creds_raw:
        logger.info("Sheet sync skipped (GOOGLE_SHEETS_CREDENTIALS_JSON not set).")
        return 0

    sheet_id = os.getenv("GOOGLE_SHEET_ID", DEFAULT_SHEET_ID).strip() or DEFAULT_SHEET_ID
    client = get_supabase_client()

    ideas = list(
        (
            client.table("ideas")
            .select("*")
            .order("run_date", desc=True)
            .order("score", desc=True)
            .execute()
        ).data
        or []
    )
    leads = list(
        (client.table("outreach_emails").select("*").order("run_date", desc=True).execute()).data
        or []
    )
    summaries = list(
        (client.table("daily_summaries").select("*").order("run_date", desc=True).execute()).data
        or []
    )

    token = _get_access_token(creds_raw)
    headers = {
        "Authorization": f"Bearer {token}",
        "Content-Type": "application/json",
    }

    _ensure_tabs(sheet_id, headers, [TAB_IDEAS, TAB_LEADS, TAB_RUN_LOG])
    _replace_tab_values(sheet_id, headers, TAB_IDEAS, _ideas_rows(ideas))
    _replace_tab_values(sheet_id, headers, TAB_LEADS, _leads_rows(leads))
    _replace_tab_values(sheet_id, headers, TAB_RUN_LOG, _summary_rows(summaries))

    logger.info(
        "Sheet sync complete: ideas=%d, leads=%d, summaries=%d -> sheet_id=%s",
        len(ideas),
        len(leads),
        len(summaries),
        sheet_id,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
