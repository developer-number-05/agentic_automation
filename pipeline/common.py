"""Shared configuration, HTTP safety helpers, and data utilities for the scout pipeline.

Safety rules:
- Preserve exact source quotes and canonical URLs; never fabricate content.
- Respect HTTP status codes (403, 429) and CAPTCHAs — log and skip, never bypass.
- Load secrets strictly from environment variables.
"""

from __future__ import annotations

import logging
import os


def get_logger(name: str) -> logging.Logger:
    """Return a configured standard logger for pipeline scripts."""
    logging.basicConfig(
        level=os.getenv("LOG_LEVEL", "INFO"),
        format="%(asctime)s | %(levelname)s | %(name)s | %(message)s",
    )
    return logging.getLogger(name)


def require_env(name: str) -> str:
    """Read a required environment variable or raise a clear error."""
    value = os.getenv(name, "").strip()
    if not value:
        raise RuntimeError(f"Missing required environment variable: {name}")
    return value
