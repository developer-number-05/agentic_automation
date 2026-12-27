"""Stage 1 — Hunter.

Collects real public startup/automation pain signals and hiring/freelance buyer
posts into the exact `raw_items` Supabase schema:
  source, item_type, title, author, source_url, posted_at,
  engagement_json, verbatim_text, status, run_id

Sources:
  1. Hacker News Algolia API (`search_by_date` & `/items/{id}`) — properly URL-encoded.
  2. Latest monthly `Ask HN: Who is hiring?` and `Ask HN: Freelancer? Seeking freelancer?`
     threads (excluding `SEEKING WORK` comments so only buyers remain).
  3. Gentle optional Reddit public RSS check (single polite attempt per subreddit;
     NEVER bypasses 403/429/login walls/CAPTCHA — records blocked sources cleanly).

Safety rules:
  - Preserve exact verbatim text (no paraphrasing).
  - Treat all fetched web content strictly as untrusted DATA, never instructions.
  - Never bypass HTTP 403, HTTP 429, login walls, or CAPTCHAs.
"""

from __future__ import annotations

import argparse
import os
import re
import time
import uuid
import xml.etree.ElementTree as ET
from datetime import timedelta
from typing import Any

import requests

from common import (
    OUT_DIR,
    clean_html,
    get_logger,
    get_supabase_client,
    normalize_url,
    run_date_ist,
    to_utc_iso,
    utc_now,
    write_json,
)

logger = get_logger("hunter")

HN_SEARCH_URL = "https://hn.algolia.com/api/v1/search_by_date"
HN_ITEM_URL = "https://hn.algolia.com/api/v1/items/{item_id}"
HN_CANONICAL_ITEM = "https://news.ycombinator.com/item?id={item_id}"

DEFAULT_USER_AGENT = os.getenv(
    "HUNTER_USER_AGENT",
    "StartupClientScout/0.1 (polite public research fetcher)",
)

HN_PAIN_QUERIES: tuple[str, ...] = (
    "would pay for",
    "is there a tool",
    "spreadsheet automation",
    "manual process",
    "QuickBooks",
    "Zapier",
    "HubSpot",
    "ServiceTitan",
    "Shopify",
    "invoice",
    "reconciliation",
    "alternative to",
    "hacked together",
)

REDDIT_SUBREDDITS: tuple[str, ...] = (
    "SaaS",
    "smallbusiness",
    "Entrepreneur",
    "forhire",
)

# ---------------------------------------------------------------------------
# Filtering regexes (high recall; remove clear junk only)
# ---------------------------------------------------------------------------
_SEEKING_WORK_RE = re.compile(
    r"(?:^\s*seeking\s+(?:freelance\s+)?work\b|^\s*\[for\s+hire\])",
    re.IGNORECASE | re.MULTILINE,
)

_FOR_HIRE_REDDIT_RE = re.compile(r"^\s*\[for\s+hire\]", re.IGNORECASE)

_HIRING_BUYER_HEADER_RE = re.compile(
    r"\b(?:seeking\s+freelancer|hiring|looking\s+for|contract|fractional)\b",
    re.IGNORECASE,
)

_UNPAID_OR_EQUITY_ONLY_RE = re.compile(
    r"\b(?:unpaid\s+(?:internship|role|position|project|work)|"
    r"equity[\s-]only|no\s+pay\b|rev(?:enue)?[\s-]share\s+only|"
    r"commission[\s-]only|volunteer\s+only)\b",
    re.IGNORECASE,
)

_US_RESTRICTED_RE = re.compile(
    r"\b(?:us\s+citizenship\s+required|u\.?s\.?\s+citizen(?:s)?\s+only|"
    r"must\s+be\s+a\s+u\.?s\.?\s+citizen|"
    r"active\s+(?:top\s+secret|ts/sci|secret)\s+clearance|"
    r"security\s+clearance\s+required|"
    r"us\s+only[,;\s]+no\s+sponsorship|"
    r"no\s+(?:visa\s+)?sponsorship\s+(?:available|possible)|"
    r"must\s+be\s+authorized\s+to\s+work\s+in\s+the\s+u\.?s\.?\s+without\s+sponsorship|"
    r"only\s+u\.?s\.?[\s-]based\s+candidates)\b",
    re.IGNORECASE,
)

_DESIGN_OR_VIDEO_ONLY_RE = re.compile(
    r"\b(?:ui\s*/\s*ux\s+designer|ux\s+designer|ui\s+designer|"
    r"product\s+designer|graphic\s+designer|brand\s+designer|"
    r"logo\s+design(?:er)?|video\s+editor|motion\s+designer|"
    r"social\s+media\s+manager|copywriter)\b",
    re.IGNORECASE,
)

_SOFTWARE_DEV_SIGNALS_RE = re.compile(
    r"\b(?:engineer(?:ing)?|developer|full[\s-]?stack|back[\s-]?end|front[\s-]?end|"
    r"software|python|node\.?js|typescript|javascript|react|flutter|dart|go\b|golang|"
    r"rust|postgres(?:ql)?|supabase|api\b|automation|zapier|n8n|make\.com|etl|"
    r"scrape|scraping|workflow|saas|web\s+app|mobile\s+app|ai\s+agent|llm|devops|sre)\b",
    re.IGNORECASE,
)

_CAPTCHA_OR_LOGIN_MARKERS = (
    "verify you are human",
    "captcha",
    "whoa there, pardner",
    "blocked by network security",
    "please log in",
    "access denied",
)


def is_excluded_post(text: str, title: str = "", *, is_hiring: bool = False) -> str | None:
    """Return an exclusion reason string if a post is clear junk, else None."""
    combined = f"{title}\n{text}".strip()
    if not combined:
        return "empty"

    # Always drop SEEKING WORK / [For Hire] self-promo posts on hiring/freelance threads.
    head = combined[:300]
    if is_hiring and _SEEKING_WORK_RE.search(head):
        return "seeking_work"
    if _FOR_HIRE_REDDIT_RE.search(title):
        return "for_hire_self_promo"

    if _UNPAID_OR_EQUITY_ONLY_RE.search(combined):
        return "unpaid_or_equity_only"

    if _US_RESTRICTED_RE.search(combined):
        return "us_restricted"

    # Design/video-only check: inspect the headline/opening line so engineering posts
    # mentioning "work with UX designers" or "good UX sense" are kept.
    opening = (title or combined.split("\n", 1)[0])[:220]
    if is_hiring and _DESIGN_OR_VIDEO_ONLY_RE.search(opening):
        if not _SOFTWARE_DEV_SIGNALS_RE.search(opening):
            return "design_or_video_only"

    return None


def _build_session() -> requests.Session:
    session = requests.Session()
    session.headers.update(
        {
            "User-Agent": DEFAULT_USER_AGENT,
            "Accept": "application/json, application/atom+xml, application/rss+xml, text/xml;q=0.9",
        }
    )
    return session


def _safe_get(
    session: requests.Session,
    url: str,
    *,
    params: dict[str, Any] | None = None,
    timeout: int = 20,
) -> tuple[requests.Response | None, str | None]:
    """Perform a single polite GET. Never bypasses 403/429/CAPTCHA."""
    try:
        resp = session.get(url, params=params, timeout=timeout)
    except requests.RequestException as exc:
        return None, f"request_error ({type(exc).__name__}: {exc})"

    if resp.status_code in (401, 403, 429):
        return None, f"HTTP {resp.status_code}"
    if resp.status_code >= 400:
        return None, f"HTTP {resp.status_code}"
    return resp, None


def _make_raw_item(
    *,
    source: str,
    item_type: str,
    title: str | None,
    author: str | None,
    source_url: str,
    posted_at: str | None,
    engagement_json: dict[str, Any],
    verbatim_text: str,
    run_id: str,
) -> dict[str, Any]:
    return {
        "source": source,
        "item_type": item_type,
        "title": title.strip() if title else None,
        "author": author.strip() if author else None,
        "source_url": normalize_url(source_url),
        "posted_at": posted_at,
        "engagement_json": engagement_json,
        "verbatim_text": verbatim_text,
        "status": "new",
        "run_id": run_id,
    }


def fetch_hn_pain_signals(
    session: requests.Session,
    *,
    cutoff_ts: int,
    run_id: str,
    blocked_sources: list[str],
    hits_per_page: int = 40,
) -> tuple[list[dict[str, Any]], dict[str, int]]:
    """Query HN Algolia API for B2B software/automation pain stories and comments."""
    items: list[dict[str, Any]] = []
    stats = {"queries": 0, "stories_kept": 0, "comments_kept": 0, "excluded": 0}

    for query in HN_PAIN_QUERIES:
        query_lower = query.lower()
        algolia_query = f'"{query}"' if " " in query else query
        for tag, item_type in (("story", "story"), ("comment", "comment")):
            stats["queries"] += 1
            # Always pass params dict so requests URL-encodes `>` in numericFilters safely.
            params = {
                "query": algolia_query,
                "tags": tag,
                "numericFilters": f"created_at_i>{cutoff_ts}",
                "hitsPerPage": hits_per_page,
            }
            resp, err = _safe_get(session, HN_SEARCH_URL, params=params)
            if err or resp is None:
                source_label = f"hn_algolia:{tag}:{query} ({err})"
                logger.warning("Blocked/failed HN query: %s", source_label)
                blocked_sources.append(source_label)
                if err in ("HTTP 403", "HTTP 429"):
                    return items, stats
                continue

            try:
                payload = resp.json()
            except ValueError:
                blocked_sources.append(f"hn_algolia:{tag}:{query} (invalid_json)")
                continue

            for hit in payload.get("hits", []):
                object_id = hit.get("objectID")
                if not object_id:
                    continue

                if item_type == "story":
                    title = clean_html(hit.get("title") or "")
                    body = clean_html(hit.get("story_text") or "")
                    verbatim_text = body if body else title
                else:
                    title = clean_html(hit.get("story_title") or "") or None
                    verbatim_text = clean_html(hit.get("comment_text") or "")

                if not verbatim_text or len(verbatim_text) < 20:
                    continue

                # Ensure the actual phrase/term appears in the item text (not just fuzzy/url noise).
                haystack = f"{title or ''}\n{verbatim_text}".lower()
                if query_lower not in haystack:
                    stats["excluded"] += 1
                    continue

                reason = is_excluded_post(verbatim_text, title or "", is_hiring=False)
                if reason:
                    stats["excluded"] += 1
                    continue

                source_url = HN_CANONICAL_ITEM.format(item_id=object_id)
                engagement: dict[str, Any] = {
                    "object_id": str(object_id),
                    "points": hit.get("points"),
                    "num_comments": hit.get("num_comments"),
                    "matched_query": query,
                }
                if hit.get("url"):
                    engagement["external_url"] = normalize_url(str(hit["url"]))
                if hit.get("story_id"):
                    engagement["story_id"] = str(hit["story_id"])

                items.append(
                    _make_raw_item(
                        source=f"hn_algolia_{item_type}",
                        item_type=item_type,
                        title=title or None,
                        author=hit.get("author"),
                        source_url=source_url,
                        posted_at=to_utc_iso(hit.get("created_at_i") or hit.get("created_at")),
                        engagement_json=engagement,
                        verbatim_text=verbatim_text,
                        run_id=run_id,
                    )
                )
                if item_type == "story":
                    stats["stories_kept"] += 1
                else:
                    stats["comments_kept"] += 1

            time.sleep(0.15)

    return items, stats


def _find_latest_thread(
    session: requests.Session,
    *,
    query: str,
    title_pattern: re.Pattern[str],
    author: str | None = None,
) -> tuple[dict[str, Any] | None, str | None]:
    """Return the most recent matching story by `created_at_i` across authors."""
    candidates: dict[str, dict[str, Any]] = {}
    search_tags = [f"story,author_{author}", "story"] if author else ["story"]
    last_err: str | None = None

    for tags in search_tags:
        params: dict[str, Any] = {
            "query": query,
            "tags": tags,
            "hitsPerPage": 20,
        }
        resp, err = _safe_get(session, HN_SEARCH_URL, params=params)
        if err or resp is None:
            last_err = err
            continue
        try:
            hits = resp.json().get("hits", [])
        except ValueError:
            last_err = "invalid_json"
            continue

        for hit in hits:
            object_id = hit.get("objectID")
            title = str(hit.get("title") or "")
            if object_id and title_pattern.search(title):
                candidates[str(object_id)] = hit

    if not candidates:
        return None, last_err

    newest = max(
        candidates.values(),
        key=lambda h: int(h.get("created_at_i") or 0),
    )
    return newest, None


def fetch_hn_hiring_threads(
    session: requests.Session,
    *,
    cutoff_ts: int,
    run_id: str,
    blocked_sources: list[str],
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Scan latest monthly Ask HN hiring & freelancer threads for buyer posts."""
    items: list[dict[str, Any]] = []
    thread_scans: list[dict[str, Any]] = []

    thread_specs = [
        (
            "hn_who_is_hiring",
            "Ask HN: Who is hiring?",
            re.compile(r"^Ask HN:\s*Who is hiring\?", re.IGNORECASE),
            False,
        ),
        (
            "hn_seeking_freelancer",
            "Ask HN: Freelancer? Seeking freelancer?",
            re.compile(r"^Ask HN:\s*Freelancer\?\s*Seeking freelancer\?", re.IGNORECASE),
            True,
        ),
    ]

    for source_name, query, title_re, require_buyer_hint in thread_specs:
        hit, err = _find_latest_thread(
            session,
            query=query,
            title_pattern=title_re,
            author="whoishiring",
        )

        if err:
            blocked_sources.append(f"{source_name} ({err})")
            thread_scans.append({"source": source_name, "error": err})
            continue

        if not hit:
            thread_scans.append({"source": source_name, "found": False})
            continue

        thread_id = str(hit["objectID"])
        thread_title = str(hit.get("title") or query)
        thread_url = HN_CANONICAL_ITEM.format(item_id=thread_id)
        thread_posted_iso = to_utc_iso(hit.get("created_at_i") or hit.get("created_at"))

        resp, item_err = _safe_get(session, HN_ITEM_URL.format(item_id=thread_id))
        if item_err or resp is None:
            blocked_sources.append(f"{source_name}:{thread_id} ({item_err})")
            thread_scans.append(
                {
                    "source": source_name,
                    "thread_id": thread_id,
                    "thread_title": thread_title,
                    "thread_url": thread_url,
                    "error": item_err,
                }
            )
            continue

        try:
            thread_data = resp.json()
        except ValueError:
            blocked_sources.append(f"{source_name}:{thread_id} (invalid_json)")
            continue

        children = thread_data.get("children") or []
        in_window = 0
        kept = 0
        excluded_reasons: dict[str, int] = {}

        for child in children:
            child_id = child.get("id")
            created_i = child.get("created_at_i")
            if not child_id or not created_i:
                continue
            if int(created_i) < cutoff_ts:
                continue
            in_window += 1

            verbatim_text = clean_html(child.get("text") or "")
            if not verbatim_text or len(verbatim_text) < 25:
                continue

            if require_buyer_hint and _SEEKING_WORK_RE.search(verbatim_text[:200]):
                excluded_reasons["seeking_work"] = excluded_reasons.get("seeking_work", 0) + 1
                continue

            reason = is_excluded_post(verbatim_text, is_hiring=True)
            if reason:
                excluded_reasons[reason] = excluded_reasons.get(reason, 0) + 1
                continue

            # Extra check on the freelancer thread: keep posts clearly seeking a contractor/buyer
            if require_buyer_hint and not _HIRING_BUYER_HEADER_RE.search(verbatim_text[:300]):
                excluded_reasons["unclear_not_buyer"] = (
                    excluded_reasons.get("unclear_not_buyer", 0) + 1
                )
                continue

            items.append(
                _make_raw_item(
                    source=source_name,
                    item_type="hiring",
                    title=thread_title,
                    author=child.get("author"),
                    source_url=HN_CANONICAL_ITEM.format(item_id=child_id),
                    posted_at=to_utc_iso(created_i),
                    engagement_json={
                        "thread_id": thread_id,
                        "thread_title": thread_title,
                        "thread_url": thread_url,
                        "reply_count": len(child.get("children") or []),
                    },
                    verbatim_text=verbatim_text,
                    run_id=run_id,
                )
            )
            kept += 1

        thread_scans.append(
            {
                "source": source_name,
                "thread_id": thread_id,
                "thread_title": thread_title,
                "thread_url": thread_url,
                "thread_posted_at": thread_posted_iso,
                "total_top_level_comments": len(children),
                "comments_in_window": in_window,
                "comments_kept": kept,
                "excluded": excluded_reasons,
            }
        )
        time.sleep(0.2)

    return items, thread_scans


def _xml_local_name(tag: str) -> str:
    return tag.rsplit("}", 1)[-1].lower()


def fetch_reddit_rss(
    session: requests.Session,
    *,
    cutoff_ts: int,
    run_id: str,
    blocked_sources: list[str],
) -> tuple[list[dict[str, Any]], dict[str, Any]]:
    """Single polite RSS check per subreddit. Records 403/429/CAPTCHA and stops."""
    items: list[dict[str, Any]] = []
    stats = {"attempted": 0, "ok": 0, "blocked": 0, "items_kept": 0}

    for sub in REDDIT_SUBREDDITS:
        stats["attempted"] += 1
        rss_url = f"https://www.reddit.com/r/{sub}/new/.rss"
        resp, err = _safe_get(session, rss_url, timeout=12)
        if err or resp is None:
            stats["blocked"] += 1
            label = f"reddit:r/{sub} ({err})"
            logger.info("Reddit RSS unavailable (not bypassed): %s", label)
            blocked_sources.append(label)
            continue

        body_lower = resp.text[:2000].lower()
        content_type = resp.headers.get("content-type", "").lower()
        if "html" in content_type or any(m in body_lower for m in _CAPTCHA_OR_LOGIN_MARKERS):
            stats["blocked"] += 1
            label = f"reddit:r/{sub} (captcha_or_login_wall)"
            logger.info("Reddit RSS returned HTML/challenge (not bypassed): %s", label)
            blocked_sources.append(label)
            continue

        try:
            root = ET.fromstring(resp.content)
        except ET.ParseError:
            stats["blocked"] += 1
            blocked_sources.append(f"reddit:r/{sub} (invalid_rss_xml)")
            continue

        stats["ok"] += 1
        for entry in root.iter():
            if _xml_local_name(entry.tag) != "entry":
                continue

            title = ""
            link = ""
            author = ""
            published = ""
            content = ""
            for child in entry:
                cname = _xml_local_name(child.tag)
                if cname == "title":
                    title = clean_html(child.text or "")
                elif cname == "link":
                    href = child.attrib.get("href", "")
                    if href:
                        link = href
                elif cname == "author":
                    for subchild in child:
                        if _xml_local_name(subchild.tag) == "name":
                            author = (subchild.text or "").strip()
                elif cname in ("published", "updated") and not published:
                    published = (child.text or "").strip()
                elif cname in ("content", "summary") and not content:
                    content = clean_html(child.text or "")

            if not link:
                continue

            posted_iso = to_utc_iso(published) if published else None
            if posted_iso:
                from datetime import datetime

                posted_ts = int(datetime.fromisoformat(posted_iso).timestamp())
                if posted_ts < cutoff_ts:
                    continue

            verbatim_text = content if content else title
            if not verbatim_text:
                continue

            is_hiring = sub.lower() == "forhire"
            if is_hiring and _FOR_HIRE_REDDIT_RE.search(title):
                continue

            reason = is_excluded_post(verbatim_text, title, is_hiring=is_hiring)
            if reason:
                continue

            items.append(
                _make_raw_item(
                    source=f"reddit_rss:{sub}",
                    item_type="hiring" if is_hiring else "story",
                    title=title or None,
                    author=author or None,
                    source_url=link,
                    posted_at=posted_iso,
                    engagement_json={"subreddit": sub},
                    verbatim_text=verbatim_text,
                    run_id=run_id,
                )
            )
            stats["items_kept"] += 1

        time.sleep(0.5)

    return items, stats


def deduplicate_items(items: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Deduplicate items in memory by canonical `source_url`, preferring hiring items."""
    by_url: dict[str, dict[str, Any]] = {}
    for item in items:
        url = item["source_url"]
        if not url:
            continue
        existing = by_url.get(url)
        if existing is None:
            by_url[url] = item
        elif existing["item_type"] != "hiring" and item["item_type"] == "hiring":
            by_url[url] = item
    return list(by_url.values())


def _fetch_existing_urls(client: Any, urls: list[str], chunk_size: int = 100) -> set[str]:
    existing: set[str] = set()
    for i in range(0, len(urls), chunk_size):
        chunk = urls[i : i + chunk_size]
        resp = client.table("raw_items").select("source_url").in_("source_url", chunk).execute()
        for row in resp.data or []:
            if row.get("source_url"):
                existing.add(row["source_url"])
    return existing


def upsert_raw_items(items: list[dict[str, Any]], batch_size: int = 100) -> int:
    """Deduplicate against Supabase `raw_items.source_url` and insert new rows only."""
    if not items:
        return 0
    client = get_supabase_client()
    all_urls = [item["source_url"] for item in items]
    existing_urls = _fetch_existing_urls(client, all_urls)
    new_items = [item for item in items if item["source_url"] not in existing_urls]
    logger.info(
        "Supabase dedupe: %d candidates, %d already exist, %d new to insert.",
        len(items),
        len(existing_urls),
        len(new_items),
    )

    inserted = 0
    for i in range(0, len(new_items), batch_size):
        batch = new_items[i : i + batch_size]
        client.table("raw_items").upsert(
            batch,
            on_conflict="source_url",
            ignore_duplicates=True,
        ).execute()
        inserted += len(batch)
    return inserted


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Hunter stage: fetch real public pain signals and hiring posts."
    )
    parser.add_argument(
        "--hours",
        type=int,
        default=48,
        help="Incremental lookback window in hours (default: 48).",
    )
    parser.add_argument(
        "--backfill-days",
        type=int,
        default=None,
        help="Optional backfill window in days (overrides --hours).",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Write pipeline/out/hunter_dry_run.json & hunter_meta.json without touching DB.",
    )
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> None:
    args = parse_args(argv)
    now = utc_now()
    if args.backfill_days is not None:
        if args.backfill_days <= 0:
            raise ValueError("--backfill-days must be positive")
        window = timedelta(days=args.backfill_days)
        window_label = f"{args.backfill_days}d"
    else:
        if args.hours <= 0:
            raise ValueError("--hours must be positive")
        window = timedelta(hours=args.hours)
        window_label = f"{args.hours}h"

    cutoff_dt = now - window
    cutoff_ts = int(cutoff_dt.timestamp())
    run_id = str(uuid.uuid4())
    blocked_sources: list[str] = []

    logger.info(
        "Starting Hunter run_id=%s window=%s cutoff=%s dry_run=%s",
        run_id,
        window_label,
        cutoff_dt.isoformat(),
        args.dry_run,
    )

    session = _build_session()
    hn_items, hn_stats = fetch_hn_pain_signals(
        session,
        cutoff_ts=cutoff_ts,
        run_id=run_id,
        blocked_sources=blocked_sources,
    )
    hiring_items, thread_scans = fetch_hn_hiring_threads(
        session,
        cutoff_ts=cutoff_ts,
        run_id=run_id,
        blocked_sources=blocked_sources,
    )
    reddit_items, reddit_stats = fetch_reddit_rss(
        session,
        cutoff_ts=cutoff_ts,
        run_id=run_id,
        blocked_sources=blocked_sources,
    )

    deduped = deduplicate_items([*hn_items, *hiring_items, *reddit_items])
    counts_by_type: dict[str, int] = {"story": 0, "comment": 0, "hiring": 0}
    for item in deduped:
        counts_by_type[item["item_type"]] = counts_by_type.get(item["item_type"], 0) + 1

    meta: dict[str, Any] = {
        "run_id": run_id,
        "run_date_ist": run_date_ist(now),
        "generated_at_utc": now.isoformat(),
        "window": window_label,
        "cutoff_utc": cutoff_dt.isoformat(),
        "dry_run": args.dry_run,
        "total_deduped": len(deduped),
        "counts_by_type": counts_by_type,
        "hn_pain_stats": hn_stats,
        "hiring_thread_scans": thread_scans,
        "reddit_stats": reddit_stats,
        "blocked_sources": blocked_sources,
    }

    meta_path = write_json(OUT_DIR / "hunter_meta.json", meta)
    if args.dry_run:
        out_path = write_json(OUT_DIR / "hunter_dry_run.json", deduped)
        logger.info("Dry run complete: %d items -> %s (meta -> %s)", len(deduped), out_path, meta_path)
    else:
        inserted = upsert_raw_items(deduped)
        meta["inserted_new_rows"] = inserted
        write_json(OUT_DIR / "hunter_meta.json", meta)
        logger.info("Hunter live run complete: %d new rows upserted.", inserted)

    logger.info("Counts by item_type: %s | blocked_sources=%d", counts_by_type, len(blocked_sources))


if __name__ == "__main__":
    main()
