"""Stage 2 — Judge.

Evaluates and scores Hunter candidates against relevance, evidence quality,
and verifiable source quotes/URLs. Drops unsupported or duplicate items.
"""

from __future__ import annotations

from common import get_logger

logger = get_logger("judge")


def main() -> None:
    logger.info("Judge placeholder — implementation pending.")


if __name__ == "__main__":
    main()
