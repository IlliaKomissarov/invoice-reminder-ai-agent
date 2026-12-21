# Invoice Reminder AI Agent (n8n)

An n8n reference implementation of a credit control assistant. It imports invoices, sends payment reminders on a safe schedule, reads customer replies with an AI classifier and passes anything that needs judgement to the finance team.

Stack: n8n, OpenAI, Microsoft Outlook, Supabase (Postgres).

## What it does

- Imports the daily invoice export from a mailbox and parses the CSV in code with strict date handling.
- Sends reminders by stage (before due, due, 7 days, 21 days, final notice) with strict safety rules.
- Reads customer replies and classifies them (payment claim, promise to pay, dispute, query, out of office, spam, other).
- Updates the invoice state. A promise to pay pauses reminders until that date. Disputes, queries and payment claims stop reminders and flag the invoice for finance.
- Emails finance immediately about disputes, queries and payment claims, and sends the customer a short acknowledgement when appropriate.
- Sends a daily report with reminders sent, failures, replies and the list of invoices that need a person.

The agent never marks an invoice as paid and never answers a customer's question itself. Finance does.

## Architecture

```mermaid
flowchart LR
    M[Export mailbox] --> I[01 Ingestion] --> DB[(Postgres)]
    DB --> R[02 Daily reminders] --> C[Customers]
    C --> P[04 Reply classifier]
    P --> DB
    P --> F[Finance team]
    DB --> D[03 Daily report] --> F
```

```mermaid
flowchart TD
    A[Reply received] --> B[Ignore own addresses]
    B --> C[Match invoice]
    C --> D[AI classification]
    D --> E[Validate label and date]
    E --> F[(Store reply once)]
    F --> G[Update invoice]
    G --> H{Dispute, query or payment claim?}
    H -- yes --> I[Email finance]
    H -- no --> J
    I --> J{Acknowledge customer?}
    J -- yes --> K[Send acknowledgement]
```

## Workflows

| File | Purpose |
| --- | --- |
| `workflows/01-invoice-csv-ingestion.json` | Watches the mailbox, parses the CSV, upserts invoices, logs the run |
| `workflows/02-daily-payment-reminders.json` | Rule gate, reminder emails, stage tracking, finance flags |
| `workflows/03-daily-finance-report.json` | Daily summary email for finance |
| `workflows/04-customer-reply-classifier.json` | Reply matching, AI classification, invoice updates, alerts |

## Safety rules in the reminder gate

- One run per day (unique `run_date`).
- Nothing is sent if the latest import is older than 30 hours.
- Only invoices present in the latest import are chased.
- Each stage is sent at most once per invoice. Failed sends are not retried, they are flagged for finance.
- No final notice without an earlier overdue reminder.
- No pre due reminders for direct debit customers.
- Reminders pause while a promise to pay date is in the future.
- A maximum number of emails per run.

## Design decisions

- **CSV parsing in code.** Spreadsheet nodes guess date formats, and `05/09/2026` can silently become 9 May, which would trigger wrong overdue notices. Dates here are accepted only as `DD/MM/YYYY` or `YYYY-MM-DD`, and the import fails when too many rows are invalid.
- **Model output is validated.** Unknown labels become `OTHER`, dates must be within 90 days, and a promise without a usable date is treated as a query.
- **Prompt injection.** The classifier only produces a label and a summary. It cannot send email or change money, and customer text is treated as data.
- **Idempotent writes.** Replies are stored once per message id. Invoices are upserted by id.
- **Humans stay in control.** The AI classifies, rules decide, finance resolves.

## Setup

1. Create the tables with `sql/schema.sql`.
2. Set the variables from `.env.example` in n8n. On n8n Cloud, replace the `$env` expressions with fixed values.
3. Import the four workflows and attach credentials for Outlook, OpenAI and Supabase.
4. Edit the config blocks. `Reminder Gate` holds the sender address, stage thresholds and limits. `Normalise Inbound Email` holds your own addresses. `Plan Follow Up Emails` holds the finance address.
5. The CSV needs these columns (any order, case insensitive) `invoice_id, invoice_number, customer_id, customer_name, contact_email, issue_date, due_date, total, amount_due, status`, and optionally `direct_debit`.
6. Start with a test mailbox and a handful of test invoices. Keep workflow 02 inactive until reminders look right in the daily report.

## Notes

- All names, ids and addresses in this repository are placeholders and the sample email copy is generic.
- Node parameters can differ slightly between n8n versions. If a node shows a warning after import, open it and save once.

## License

MIT
