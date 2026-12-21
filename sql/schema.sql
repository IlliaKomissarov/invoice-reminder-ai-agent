-- Tables for the invoice reminder agent (Postgres / Supabase)

create table if not exists invoices (
  invoice_id text primary key,
  invoice_number text not null,
  customer_id text,
  customer_name text,
  contact_email text,
  issue_date date,
  due_date date not null,
  total numeric(12,2),
  amount_due numeric(12,2),
  status text not null default 'due',          -- due | paid | void
  direct_debit boolean not null default false,
  last_seen_at timestamptz,                    -- set by every import run
  last_reminder_stage text,
  last_reminder_sent_at timestamptz,
  promise_to_pay_date date,
  last_reply_received_at timestamptz,
  human_intervention_required boolean not null default false,
  human_intervention_reason text
);
create index if not exists invoices_status_idx on invoices (status, due_date);
create index if not exists invoices_email_idx on invoices (contact_email);

create table if not exists ingestion_runs (
  id bigint generated always as identity primary key,
  run_at timestamptz not null default now(),
  rows_ok int,
  rows_rejected int
);

-- One reminder run per calendar day
create table if not exists reminder_runs (
  run_date date primary key,
  created_at timestamptz not null default now()
);

create table if not exists outbound_reminders (
  id bigint generated always as identity primary key,
  invoice_id text not null references invoices (invoice_id),
  stage text not null,
  sent_at timestamptz not null default now(),
  delivery_status text not null,               -- sent | failed
  delivery_error text,
  to_email text
);
create index if not exists outbound_reminders_invoice_idx on outbound_reminders (invoice_id, stage);

create table if not exists customer_replies (
  id bigint generated always as identity primary key,
  message_id text unique not null,
  invoice_id text references invoices (invoice_id),
  received_at timestamptz,
  sender_email text,
  subject text,
  content text,
  classification text,
  summary text,
  ai_confidence numeric(3,2),
  matched_by text,
  promise_to_pay_date date
);
create index if not exists customer_replies_received_idx on customer_replies (received_at);
