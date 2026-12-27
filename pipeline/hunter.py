"""Stage 1 — Hunter.

Scheduled overnight (00:30 IST / 19:00 UTC) to discover fresh startup signals,
client pain points, and public opportunities using real URLs and verbatim quotes.

Safety rules:
- Store real quotes and source URLs only.
- On 403, 429, or CAPTCHA responses, skip and record the failure — never bypass.
"""

from __future__ import annotations

from common import get_logger

logger = get_logger("hunter")


def main() -> None:
    logger.info("Hunter placeholder — implementation pending.")


if __name__ == "__main__":
    main()
