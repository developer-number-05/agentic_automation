# Architecture — Startup & Client Scout

An automated, laptop-off overnight scout system that discovers real opportunities while you sleep, stores verified evidence and draft outreach in Supabase, and delivers a morning inbox to a Flutter mobile app with push notifications and **1-tap approved email sending**.

## System Flow

```mermaid
flowchart LR
  subgraph GHA["GitHub Actions (Overnight Cron)"]
    H["hunter.py\n(Discover real signals)"]
    J["judge.py\n(Score & verify evidence)"]
    P["planner.py\n(Summaries, ideas & draft emails)"]
    S["sheet_sync.py\n(Optional Google Sheet sync)"]
    H --> J --> P --> S
  end

  subgraph SB["Supabase Backend"]
    DB[("Postgres + RLS\n(signals, briefs, drafts, runs)")]
    NM["Edge Function:\nnotify-morning"]
    SE["Edge Function:\nsend-email"]
  end

  subgraph EXT["External Services"]
    SRC["Public Web / APIs\n(no 403/429/CAPTCHA bypass)"]
    GS["Google Sheets"]
    FCM["Firebase Cloud Messaging"]
    MAIL["Email Provider\n(e.g., Resend)"]
  end

  subgraph APP["Flutter Mobile App"]
    INBOX["Morning Inbox\n(Summaries, Ideas, Quotes & URLs)"]
    APPROVE["1-Tap Approve & Send"]
  end

  SRC --> H
  P -->|"service_role (server-side)"| DB
  S --> GS
  NM -->|"read summary"| DB
  NM --> FCM --> APP
  DB <-->|"anon key + RLS (user-scoped)"| INBOX
  INBOX --> APPROVE -->|"authenticated request"| SE
  SE -->|"verify approval & log sent"| DB
  SE --> MAIL
```

## Overnight & Morning Schedule (IST / UTC)

> IST = UTC + 05:30

| Step | Runner | IST Time | UTC Time | Cron (UTC) | Purpose |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Hunter** (starts `Hunter → Judge → Planner`) | GitHub Actions | **00:30 IST** daily | **19:00 UTC** daily | `0 19 * * *` | Fetch public signals with real URLs & verbatim quotes, then run `judge.py` and `planner.py` sequentially |
| **Judge** | GitHub Actions | Immediately after Hunter | Immediately after Hunter | Chained | Score candidates, verify quotes/URLs, discard weak or unsupported leads |
| **Planner** | GitHub Actions | Immediately after Judge | Immediately after Judge | Chained | Generate morning summary, product/client ideas, and **draft-only** outreach emails; write to Supabase (and optionally sync to Google Sheets) |
| **Notify Morning** | Supabase Edge Function (`notify-morning`) | Morning (TBD, e.g., 07:30 IST) | Morning (TBD, e.g., 02:00 UTC) | TBD | Send FCM push notification summarizing overnight highlights |
| **Outreach Send** | Supabase Edge Function (`send-email`) | On-demand only | On-demand only | Manual (1-tap) | Sends a single draft **only** after explicit user approval in the Flutter app |

## Safety Boundaries

1. **Real quotes & URLs only** — Every lead and idea stored in Postgres must reference an actual source URL and verbatim quote collected by `hunter.py`.
2. **No auto-sending emails** — The overnight pipeline writes drafts only. Only the `send-email` Edge Function sends email, and only after explicit 1-tap approval.
3. **Never bypass access controls** — On HTTP `403`, `429`, or any CAPTCHA/anti-bot gate, the pipeline logs the event and skips the source.
4. **Strict key separation** — Server-side secrets (`SUPABASE_SERVICE_ROLE_KEY`, LLM keys, email API keys, service account JSON) stay strictly in GitHub Actions / Supabase Edge Function secrets. The Flutter app only receives public client config protected by RLS.
