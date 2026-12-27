"""Optional Google Sheets sync for pipeline summaries and lead tracking.

Reads server-side credentials from environment variables (`GOOGLE_SHEET_ID`,
`GOOGLE_SERVICE_ACCOUNT_JSON`). Never commit service account JSON keys.
"""

from __future__ import annotations

from common import get_logger

logger = get_logger("sheet_sync")


def main() -> None:
    logger.info("Sheet sync placeholder — implementation pending.")


if __name__ == "__main__":
    main()
