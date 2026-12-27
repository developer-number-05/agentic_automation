"""Unit tests for `pipeline/planner.py` and `pipeline/sheet_sync.py`.

No live LLM, Google Sheets, or Supabase calls are made.
"""

from __future__ import annotations

import sys
from pathlib import Path

PIPELINE_DIR = Path(__file__).resolve().parent.parent
if str(PIPELINE_DIR) not in sys.path:
    sys.path.insert(0, str(PIPELINE_DIR))

import sheet_sync  # noqa: E402
from planner import (  # noqa: E402
    DEFAULT_SHEET_URL,
    apply_plan_update_safely,
    build_daily_summary,
    build_email_draft_row,
    extract_verified_emails,
    sanitize_email_subject,
)


def test_extract_verified_emails_direct_obfuscated_and_filters() -> None:
    text = (
        "Send resume to hiring@acme-ops.io or founders [at] buildfast [dot] dev. "
        "Also try ops at cloudledger dot co.uk. "
        "Ignore fake@example.com, test@example.invalid, noreply@acme-ops.io, "
        "donotreply@acme-ops.io, and icon@2x.png."
    )
    emails = extract_verified_emails(text)
    assert "hiring@acme-ops.io" in emails
    assert "founders@buildfast.dev" in emails
    assert "ops@cloudledger.co.uk" in emails
    assert all("example.com" not in e for e in emails)
    assert all("example.invalid" not in e for e in emails)
    assert all(not e.startswith("noreply@") for e in emails)
    assert all(not e.startswith("donotreply@") for e in emails)
    assert all(not e.endswith(".png") for e in emails)


def test_extract_verified_emails_empty_when_none_exist() -> None:
    assert extract_verified_emails("Hiring remote engineer, apply via our website form.") == []
    assert extract_verified_emails("We work at home dot com sometimes.") == []
    assert extract_verified_emails("") == []


def test_llm_fabricated_to_email_never_accepted() -> None:
    item = {
        "source_url": "https://news.ycombinator.com/item?id=50716607",
        "author": "acme_cto",
        "verbatim_text": "Hiring contract Python backend dev. Email real-cto@acmetools.io.",
    }
    llm_draft = {
        "to_email": "hallucinated-ceo@wrongdomain.com",  # MUST be ignored!
        "lead_name": "Acme Tools",
        "market": "B2B SaaS",
        "budget_signal": "Contract, rate DOE",
        "subject": "Quick note on your Python backend contract",
        "body": "Saw your HN post about the contract Python backend role.",
    }
    row = build_email_draft_row(item, llm_draft, run_date="2026-12-28")
    assert row is not None
    assert row["to_email"] == "real-cto@acmetools.io"
    assert row["status"] == "ready"
    assert row["source_url"] == "https://news.ycombinator.com/item?id=50716607"

    # Item with zero real email must return None even if LLM tries to supply one.
    no_email_item = {
        "source_url": "https://news.ycombinator.com/item?id=50716608",
        "author": "anon_co",
        "verbatim_text": "Hiring senior Go engineer, DM me on HN.",
    }
    assert build_email_draft_row(no_email_item, llm_draft, run_date="2026-12-28") is None


def test_crlf_newlines_in_subject_are_stripped() -> None:
    dirty = "Great role\r\nBcc: victim@spam.io\nNext line"
    cleaned = sanitize_email_subject(dirty)
    assert "\r" not in cleaned
    assert "\n" not in cleaned
    assert cleaned == "Great role Bcc: victim@spam.io Next line"

    item = {
        "source_url": "https://news.ycombinator.com/item?id=50716609",
        "verbatim_text": "Email jobs@fintechco.io for automation contract.",
    }
    row = build_email_draft_row(
        item,
        {"subject": dirty, "body": "Honest short pitch."},
        run_date="2026-12-28",
    )
    assert row is not None
    assert "\r" not in row["subject"]
    assert "\n" not in row["subject"]


def test_sheet_sync_skips_cleanly_when_credentials_unset(monkeypatch) -> None:
    monkeypatch.delenv("GOOGLE_SHEETS_CREDENTIALS_JSON", raising=False)
    assert sheet_sync.main([]) == 0
    assert sheet_sync.main(["--dry-run"]) == 0


def test_daily_summary_handles_zero_passing_ideas_honestly() -> None:
    summary = build_daily_summary(
        run_date="2026-12-28",
        ideas_today=[],
        emails_ready_count=0,
        blocked_sources=["reddit:r/smallbusiness (HTTP 429)"],
    )
    assert summary["run_date"] == "2026-12-28"
    assert summary["pass_count"] == 0
    assert summary["hold_count"] == 0
    assert summary["killed_count"] == 0
    assert summary["rising_count"] == 0
    assert summary["emails_ready_count"] == 0
    assert summary["best_quote"] is None
    assert summary["best_quote_url"] is None
    assert summary["blocked_sources"] == ["reddit:r/smallbusiness (HTTP 429)"]
    assert summary["sheet_url"] == DEFAULT_SHEET_URL


def test_plan_update_never_modifies_judge_evidence_fields() -> None:
    idea = {"name": "Existing Idea", "score": 20}
    llm_plan = {
        "name": "Sharper Name",
        "pitch": "One crisp line.",
        "plan_14_day": "Day 1-14 steps.",
        # Attempted overwrites MUST be ignored:
        "quotes_json": [{"quote": "fake"}],
        "primary_source_url": "https://evil.invalid",
        "score": 25,
        "score_breakdown": {"mentions": 5},
        "how_it_dies": "Overwritten!",
    }
    update = apply_plan_update_safely(idea, llm_plan)
    assert update["name"] == "Sharper Name"
    assert update["plan_14_day"] == "Day 1-14 steps."
    for forbidden in ("quotes_json", "primary_source_url", "score", "score_breakdown", "how_it_dies"):
        assert forbidden not in update
