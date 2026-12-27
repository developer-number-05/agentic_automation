"""Stage 3 — Planner.

Turns top-scored Judge items into concise morning summaries, actionable ideas,
and draft outreach emails stored in Supabase for human review.

Safety rules:
- Draft only — never send emails automatically.
- Every claim must trace back to a real quote and source URL.
"""

from __future__ import annotations

from common import get_logger

logger = get_logger("planner")


def main() -> None:
    logger.info("Planner placeholder — implementation pending.")


if __name__ == "__main__":
    main()
