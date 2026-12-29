"""Unit tests for `common.call_llm_json` timeout and retry handling."""

from __future__ import annotations

import sys
from pathlib import Path
from unittest.mock import MagicMock

import pytest
import requests

PIPELINE_DIR = Path(__file__).resolve().parent.parent
if str(PIPELINE_DIR) not in sys.path:
    sys.path.insert(0, str(PIPELINE_DIR))

import common  # noqa: E402


def _mock_response(status_code: int, payload: dict) -> MagicMock:
    resp = MagicMock()
    resp.status_code = status_code
    resp.json.return_value = payload
    return resp


def test_call_llm_json_retries_on_read_timeout_and_succeeds(monkeypatch) -> None:
    monkeypatch.setenv("LLM_API_KEY", "test-secret-key")
    sleeps: list[float] = []
    monkeypatch.setattr(common.time, "sleep", lambda s: sleeps.append(s))

    ok_resp = _mock_response(
        200,
        {"candidates": [{"content": {"parts": [{"text": '{"problems": []}'}]}}]},
    )
    calls = {"n": 0}
    seen_timeouts: list[object] = []

    def fake_post(url, timeout=None, **kwargs):
        calls["n"] += 1
        seen_timeouts.append(timeout)
        if calls["n"] == 1:
            raise requests.exceptions.ReadTimeout("timed out")
        return ok_resp

    monkeypatch.setattr(requests, "post", fake_post)

    result = common.call_llm_json("sys", "usr", provider="gemini", model="gemini-test")
    assert result == {"problems": []}
    assert calls["n"] == 2
    assert seen_timeouts == [(15, 180), (15, 180)]
    assert sleeps == [5]


def test_call_llm_json_retries_on_503_then_fails_cleanly_without_leaking_key(monkeypatch) -> None:
    monkeypatch.setenv("LLM_API_KEY", "super-secret-api-key-123")
    sleeps: list[float] = []
    monkeypatch.setattr(common.time, "sleep", lambda s: sleeps.append(s))

    bad_resp = _mock_response(503, {})
    monkeypatch.setattr(requests, "post", lambda *a, **kw: bad_resp)

    with pytest.raises(RuntimeError) as exc_info:
        common.call_llm_json("sys", "usr", provider="gemini", max_attempts=3)

    assert "HTTP 503 after 3 attempts" in str(exc_info.value)
    assert "super-secret-api-key-123" not in str(exc_info.value)
    assert sleeps == [5, 15]


def test_call_llm_json_does_not_retry_on_400(monkeypatch) -> None:
    monkeypatch.setenv("LLM_API_KEY", "super-secret-api-key-123")
    calls = {"n": 0}

    def fake_post(*a, **kw):
        calls["n"] += 1
        return _mock_response(400, {})

    monkeypatch.setattr(requests, "post", fake_post)

    with pytest.raises(RuntimeError) as exc_info:
        common.call_llm_json("sys", "usr", provider="gemini", max_attempts=3)

    assert "HTTP 400" in str(exc_info.value)
    assert calls["n"] == 1
