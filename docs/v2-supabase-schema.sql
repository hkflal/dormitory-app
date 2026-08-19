-- Dormitory Management v2 proposed Supabase/PostgreSQL schema.
-- REVIEW ONLY: do not apply to production until the field audit, migration plan,
-- backup/restore rehearsal, RLS tests, reconciliation tests, and user approval pass.

begin;

create extension if not exists pgcrypto;

create schema if not exists app_private;
revoke all on schema app_private from public, anon, authenticated;
grant usage on schema app_private to authenticated;

create type public.app_role as enum ('admin', 'uploader', 'viewer');
create type public.entity_status as enum ('active', 'inactive', 'archived');
create type public.contract_status as enum ('draft', 'active', 'ended', 'cancelled');
create type public.occupancy_status as enum ('planned', 'active', 'ended', 'cancelled');
create type public.rent_charge_status as enum ('scheduled', 'approved', 'cancelled');
create type public.ledger_entry_type as enum ('invoice', 'deposit', 'utility_payment');
create type public.ledger_entry_status as enum ('confirmed', 'void', 'superseded');
create type public.ledger_entry_source as enum ('manual', 'quick_upload', 'legacy_migration');
create type public.invoice_issue_time_status as enum ('known', 'unknown_legacy');
create type public.invoice_status as enum ('issued', 'partially_paid', 'paid', 'overdue', 'void', 'superseded');
create type public.invoice_line_type as enum ('rent', 'management_fee', 'deposit', 'utility', 'other');
create type public.deposit_status as enum ('expected', 'held', 'partially_returned', 'returned', 'forfeited', 'void');
create type public.deposit_event_type as enum ('charge', 'receipt', 'refund', 'forfeiture', 'adjustment');
create type public.utility_type as enum ('electricity', 'water', 'gas', 'internet', 'other');
create type public.utility_expense_status as enum ('open', 'partially_paid', 'paid', 'void');
create type public.payment_direction as enum ('incoming', 'outgoing');
create type public.payment_status as enum ('confirmed', 'reversed');
create type public.reminder_status as enum ('upcoming', 'due', 'overdue', 'deferred', 'dismissed', 'completed');
create type public.anomaly_severity as enum ('info', 'warning', 'critical');
create type public.anomaly_status as enum ('open', 'resolved', 'accepted_exception', 'false_positive');
create type public.anomaly_review_action as enum ('resolve', 'accept_exception', 'mark_false_positive', 'reopen');
create type public.upload_batch_status as enum ('draft', 'submitted', 'completed', 'rejected');
create type public.submission_status as enum ('draft', 'pending_review', 'confirmed', 'rejected');
create type public.attachment_kind as enum (
  'invoice',
  'deposit_invoice',
  'utility_bill',
  'utility_payment_screenshot',
  'payment_advice',
  'receipt',
  'contract',
  'other'
);
create type public.scan_status as enum ('pending', 'clean', 'blocked', 'failed');
create type public.attachment_status as enum ('active', 'superseded');
create type public.duplicate_match_type as enum (
  'exact_file_hash',
  'business_key',
  'reference_number',
  'probable_duplicate'
);
create type public.duplicate_upload_decision as enum (
  'pending',
  'cancel_upload',
  'use_existing_attachment',
  'replace_with_new_version',
  'keep_as_distinct'
);
create type public.import_status as enum ('staged', 'validated', 'migrated', 'failed', 'rolled_back');
create type public.import_row_status as enum ('staged', 'valid', 'quarantined', 'migrated', 'skipped');
create type public.reconciliation_status as enum ('running', 'passed', 'failed', 'approved_with_differences');
create type public.difference_classification as enum (
  'unexplained',
  'approved_correction',
  'legacy_ambiguity',
  'structural_normalization'
);

create or replace function public.normalize_reference_number(p_value text)
returns text
language sql
immutable
strict
set search_path = pg_catalog
as $$
  select upper(regexp_replace(btrim(p_value), '[[:space:]]+', ' ', 'g'));
$$;

comment on function public.normalize_reference_number(text) is
  'Conservative P0 normalization: trim, collapse whitespace, uppercase. Separator rules require business approval.';

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null,
  email_snapshot text,
  role public.app_role not null default 'viewer',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.exchange_rates (
  id uuid primary key default gen_random_uuid(),
  source_currency text not null check (source_currency = 'CNY'),
  target_currency text not null default 'HKD' check (target_currency = 'HKD'),
  hkd_per_source_unit numeric(18, 8) not null check (hkd_per_source_unit > 0),
  rate_effective_date date not null,
  retrieved_at timestamptz not null,
  source_name text not null,
  source_reference text not null,
  source_payload_hash text check (
    source_payload_hash is null or source_payload_hash ~ '^[0-9a-f]{64}$'
  ),
  confirmed_by_user_id uuid not null references auth.users(id),
  confirmed_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique (source_name, source_currency, target_currency, rate_effective_date)
);

comment on table public.exchange_rates is
  'Approved daily CNY-to-HKD evidence. P0 production automation should use the HKMA Open API; Google Finance may only be a manually checked reference pending licensing approval.';

create table public.client_companies (
  id uuid primary key default gen_random_uuid(),
  code text not null,
  name text not null,
  status public.entity_status not null default 'active',
  remarks text,
  legacy_source text,
  legacy_id text,
  migration_version text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id),
  unique (code),
  unique (legacy_source, legacy_id)
);

create table public.residents (
  id uuid primary key default gen_random_uuid(),
  resident_code text,
  display_name text not null,
  status public.entity_status not null default 'active',
  contact_phone text,
  contact_email text,
  remarks text,
  legacy_source text,
  legacy_id text,
  migration_version text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id),
  unique (resident_code),
  unique (legacy_source, legacy_id)
);

create table public.resident_company_assignments (
  id uuid primary key default gen_random_uuid(),
  resident_id uuid not null references public.residents(id),
  client_company_id uuid not null references public.client_companies(id),
  valid_from date not null,
  valid_to date,
  is_primary boolean not null default true,
  remarks text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id),
  check (valid_to is null or valid_to >= valid_from),
  unique (resident_id, client_company_id, valid_from)
);

create table public.properties (
  id uuid primary key default gen_random_uuid(),
  property_code text not null,
  name text not null,
  address text,
  timezone text not null default 'Asia/Hong_Kong',
  status public.entity_status not null default 'active',
  remarks text,
  legacy_source text,
  legacy_id text,
  migration_version text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id),
  unique (property_code),
  unique (legacy_source, legacy_id)
);

create table public.accommodation_spaces (
  id uuid primary key default gen_random_uuid(),
  property_id uuid not null references public.properties(id),
  space_code text not null,
  space_type text not null default 'bed',
  capacity integer not null default 1 check (capacity > 0),
  status public.entity_status not null default 'active',
  remarks text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id),
  unique (property_id, space_code)
);

create table public.contracts (
  id uuid primary key default gen_random_uuid(),
  contract_number text not null,
  normalized_contract_number text generated always as (
    public.normalize_reference_number(contract_number)
  ) stored,
  client_company_id uuid not null references public.client_companies(id),
  property_id uuid not null references public.properties(id),
  resident_id uuid references public.residents(id),
  starts_on date not null,
  ends_on date,
  billing_day smallint check (billing_day between 1 and 31),
  default_rent_minor bigint check (default_rent_minor >= 0),
  currency text not null default 'HKD' check (currency = 'HKD'),
  status public.contract_status not null default 'draft',
  remarks text,
  legacy_source text,
  legacy_id text,
  migration_version text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id),
  check (ends_on is null or ends_on >= starts_on),
  check (contract_number ~ '^D[0-9]{5}$'),
  unique (normalized_contract_number),
  unique (legacy_source, legacy_id)
);

create table public.occupancies (
  id uuid primary key default gen_random_uuid(),
  resident_id uuid not null references public.residents(id),
  property_id uuid not null references public.properties(id),
  accommodation_space_id uuid references public.accommodation_spaces(id),
  contract_id uuid references public.contracts(id),
  starts_on date not null,
  ends_on date,
  status public.occupancy_status not null default 'planned',
  remarks text,
  legacy_source text,
  legacy_id text,
  migration_version text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id),
  check (ends_on is null or ends_on >= starts_on),
  unique (legacy_source, legacy_id)
);

create table public.rent_charges (
  id uuid primary key default gen_random_uuid(),
  occupancy_id uuid not null references public.occupancies(id),
  contract_id uuid references public.contracts(id),
  resident_id uuid not null references public.residents(id),
  client_company_id uuid references public.client_companies(id),
  property_id uuid not null references public.properties(id),
  reporting_month date not null,
  coverage_start date not null,
  coverage_end date not null,
  expected_issue_date date,
  due_date date,
  amount_minor bigint not null check (amount_minor >= 0),
  currency text not null default 'HKD' check (currency = 'HKD'),
  status public.rent_charge_status not null default 'scheduled',
  approved_at timestamptz,
  approved_by_user_id uuid references auth.users(id),
  schedule_version text,
  remarks text,
  legacy_source text,
  legacy_id text,
  migration_version text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id),
  check (reporting_month = date_trunc('month', reporting_month)::date),
  check (coverage_end >= coverage_start),
  check ((status = 'approved' and approved_at is not null) or status <> 'approved'),
  unique (occupancy_id, reporting_month, coverage_start, coverage_end),
  unique (legacy_source, legacy_id)
);

create table public.invoice_sequences (
  id uuid primary key default gen_random_uuid(),
  scope_key text not null,
  normalized_scope_key text generated always as (
    public.normalize_reference_number(scope_key)
  ) stored,
  name text not null,
  prefix text not null,
  contract_id uuid not null unique references public.contracts(id),
  normalization_rule jsonb not null default '{"version":"contract-invoice-v1","pattern":"D99999-INV-Z999"}'::jsonb,
  next_number_hint integer check (next_number_hint between 1 and 999),
  is_active boolean not null default true,
  remarks text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id),
  unique (normalized_scope_key)
);

create table public.financial_ledger (
  id uuid primary key default gen_random_uuid(),
  entry_type public.ledger_entry_type not null,
  reference_number text not null,
  normalized_reference_number text generated always as (
    public.normalize_reference_number(reference_number)
  ) stored,
  invoice_sequence_number integer generated always as (
    case
      when entry_type = 'invoice'
      then substring(reference_number from '-INV-Z([0-9]{3})$')::integer
      else null
    end
  ) stored,
  invoice_sequence_id uuid references public.invoice_sequences(id),
  entry_date date not null,
  amount_minor bigint not null check (amount_minor > 0),
  currency text not null default 'HKD' check (currency = 'HKD'),
  original_amount_minor bigint not null check (original_amount_minor > 0),
  original_currency text not null default 'HKD' check (original_currency in ('HKD', 'CNY')),
  fx_rate_id uuid references public.exchange_rates(id),
  remarks text,
  status public.ledger_entry_status not null default 'confirmed',
  source public.ledger_entry_source not null,
  submitted_by_user_id uuid not null references auth.users(id),
  submitted_by_label_snapshot text not null,
  submitted_at timestamptz not null default now(),
  confirmed_by_user_id uuid not null references auth.users(id),
  confirmed_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id),
  updated_at timestamptz not null default now(),
  version bigint not null default 1 check (version > 0),
  supersedes_entry_id uuid references public.financial_ledger(id),
  legacy_source text,
  legacy_id text,
  migration_version text,
  created_at timestamptz not null default now(),
  check (
    (entry_type = 'invoice' and invoice_sequence_id is not null)
    or (entry_type <> 'invoice' and invoice_sequence_id is null)
  ),
  check (supersedes_entry_id is null or supersedes_entry_id <> id),
  unique (legacy_source, legacy_id)
);

create unique index financial_ledger_invoice_reference_unique
  on public.financial_ledger (invoice_sequence_id, normalized_reference_number)
  where entry_type = 'invoice';

create unique index financial_ledger_invoice_sequence_number_unique
  on public.financial_ledger (invoice_sequence_id, invoice_sequence_number)
  where entry_type = 'invoice';

comment on index public.financial_ledger_invoice_reference_unique is
  'Permanently reserves an invoice reference inside its approved sequence scope, including void/superseded rows.';

create index financial_ledger_entry_date_idx
  on public.financial_ledger (entry_date, entry_type, status);

create table public.invoice_details (
  ledger_entry_id uuid primary key references public.financial_ledger(id),
  issue_time_status public.invoice_issue_time_status not null default 'known',
  issued_at timestamptz,
  due_at timestamptz,
  invoice_status public.invoice_status not null default 'issued',
  client_company_id uuid references public.client_companies(id),
  resident_id uuid references public.residents(id),
  property_id uuid references public.properties(id),
  contract_id uuid references public.contracts(id),
  customer_name_snapshot text,
  billing_address_snapshot text,
  legacy_is_issued boolean,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id),
  check (
    (issue_time_status = 'known' and issued_at is not null)
    or (issue_time_status = 'unknown_legacy' and issued_at is null)
  ),
  check (due_at is null or issued_at is null or due_at >= issued_at)
);

create table public.invoice_lines (
  id uuid primary key default gen_random_uuid(),
  invoice_ledger_entry_id uuid not null references public.financial_ledger(id),
  line_number integer not null check (line_number > 0),
  line_type public.invoice_line_type not null,
  rent_charge_id uuid references public.rent_charges(id),
  description text not null,
  coverage_start date,
  coverage_end date,
  amount_minor bigint not null check (amount_minor > 0),
  currency text not null default 'HKD' check (currency = 'HKD'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id),
  check ((line_type = 'rent') = (rent_charge_id is not null)),
  check (
    (coverage_start is null and coverage_end is null)
    or (coverage_start is not null and coverage_end is not null and coverage_end >= coverage_start)
  ),
  unique (invoice_ledger_entry_id, line_number)
);

create index invoice_lines_rent_charge_idx
  on public.invoice_lines (rent_charge_id)
  where rent_charge_id is not null;

create table public.deposits (
  id uuid primary key default gen_random_uuid(),
  resident_id uuid references public.residents(id),
  client_company_id uuid references public.client_companies(id),
  property_id uuid references public.properties(id),
  contract_id uuid references public.contracts(id),
  expected_amount_minor bigint not null check (expected_amount_minor >= 0),
  currency text not null default 'HKD' check (currency = 'HKD'),
  status public.deposit_status not null default 'expected',
  received_at timestamptz,
  returned_at timestamptz,
  remarks text,
  legacy_source text,
  legacy_id text,
  migration_version text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id),
  check (returned_at is null or received_at is null or returned_at >= received_at),
  unique (legacy_source, legacy_id)
);

create table public.deposit_details (
  ledger_entry_id uuid primary key references public.financial_ledger(id),
  deposit_id uuid not null references public.deposits(id),
  event_type public.deposit_event_type not null,
  occurred_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id)
);

create table public.utility_expenses (
  id uuid primary key default gen_random_uuid(),
  property_id uuid not null references public.properties(id),
  provider_name text not null,
  utility_type public.utility_type not null,
  bill_reference text,
  billing_period_start date not null,
  billing_period_end date not null,
  amount_due_minor bigint not null check (amount_due_minor > 0),
  currency text not null default 'HKD' check (currency = 'HKD'),
  original_amount_minor bigint not null check (original_amount_minor > 0),
  original_currency text not null default 'HKD' check (original_currency in ('HKD', 'CNY')),
  fx_rate_id uuid references public.exchange_rates(id),
  due_date date,
  status public.utility_expense_status not null default 'open',
  remarks text,
  legacy_source text,
  legacy_id text,
  migration_version text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id),
  check (billing_period_end >= billing_period_start),
  unique (legacy_source, legacy_id)
);

create table public.utility_payment_details (
  ledger_entry_id uuid primary key references public.financial_ledger(id),
  property_id uuid not null references public.properties(id),
  provider_name text not null,
  utility_type public.utility_type not null,
  paid_at timestamptz not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id)
);

create table public.utility_payment_allocations (
  id uuid primary key default gen_random_uuid(),
  utility_payment_ledger_entry_id uuid not null references public.financial_ledger(id),
  utility_expense_id uuid not null references public.utility_expenses(id),
  amount_minor bigint not null check (amount_minor > 0),
  currency text not null default 'HKD' check (currency = 'HKD'),
  created_at timestamptz not null default now(),
  created_by_user_id uuid not null references auth.users(id),
  unique (utility_payment_ledger_entry_id, utility_expense_id)
);

create table public.payments (
  id uuid primary key default gen_random_uuid(),
  direction public.payment_direction not null default 'incoming',
  reference_number text not null,
  normalized_reference_number text generated always as (
    public.normalize_reference_number(reference_number)
  ) stored,
  paid_at timestamptz not null,
  amount_minor bigint not null check (amount_minor > 0),
  currency text not null default 'HKD' check (currency = 'HKD'),
  original_amount_minor bigint not null check (original_amount_minor > 0),
  original_currency text not null default 'HKD' check (original_currency in ('HKD', 'CNY')),
  fx_rate_id uuid references public.exchange_rates(id),
  counterparty_name text,
  remarks text,
  status public.payment_status not null default 'confirmed',
  source public.ledger_entry_source not null,
  submitted_by_user_id uuid not null references auth.users(id),
  submitted_by_label_snapshot text not null,
  submitted_at timestamptz not null default now(),
  confirmed_by_user_id uuid not null references auth.users(id),
  confirmed_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id),
  updated_at timestamptz not null default now(),
  version bigint not null default 1 check (version > 0),
  legacy_source text,
  legacy_id text,
  migration_version text,
  created_at timestamptz not null default now(),
  unique (legacy_source, legacy_id)
);

create index payments_paid_at_idx on public.payments (paid_at, status, direction);
create index payments_reference_idx on public.payments (normalized_reference_number);

create table public.payment_allocations (
  id uuid primary key default gen_random_uuid(),
  payment_id uuid not null references public.payments(id),
  rent_charge_id uuid not null references public.rent_charges(id),
  invoice_ledger_entry_id uuid references public.financial_ledger(id),
  amount_minor bigint not null check (amount_minor > 0),
  currency text not null default 'HKD' check (currency = 'HKD'),
  allocated_at timestamptz not null default now(),
  allocated_by_user_id uuid not null references auth.users(id),
  remarks text
);

create index payment_allocations_charge_idx on public.payment_allocations (rent_charge_id);
create unique index payment_allocations_with_invoice_unique
  on public.payment_allocations (payment_id, rent_charge_id, invoice_ledger_entry_id)
  where invoice_ledger_entry_id is not null;
create unique index payment_allocations_without_invoice_unique
  on public.payment_allocations (payment_id, rent_charge_id)
  where invoice_ledger_entry_id is null;

create table public.invoice_issuance_reminders (
  id uuid primary key default gen_random_uuid(),
  rent_charge_id uuid not null references public.rent_charges(id),
  invoice_sequence_id uuid references public.invoice_sequences(id),
  reminder_due_at timestamptz not null,
  suggested_reference_number text,
  status public.reminder_status not null default 'upcoming',
  deferred_until timestamptz,
  decision_reason text,
  last_action_by_user_id uuid references auth.users(id),
  last_action_at timestamptz,
  completed_invoice_ledger_id uuid unique references public.financial_ledger(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((status = 'completed') = (completed_invoice_ledger_id is not null))
);

create table public.invoice_anomalies (
  id uuid primary key default gen_random_uuid(),
  invoice_ledger_entry_id uuid not null references public.financial_ledger(id),
  rule_code text not null,
  rule_version text not null,
  fingerprint text not null,
  severity public.anomaly_severity not null,
  status public.anomaly_status not null default 'open',
  observed_value jsonb not null default '{}'::jsonb,
  expected_context jsonb not null default '{}'::jsonb,
  first_detected_at timestamptz not null default now(),
  last_detected_at timestamptz not null default now(),
  reopened_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (invoice_ledger_entry_id, rule_code, rule_version, fingerprint),
  check (last_detected_at >= first_detected_at)
);

create index invoice_anomalies_open_idx
  on public.invoice_anomalies (severity, last_detected_at desc)
  where status = 'open';

create table public.invoice_anomaly_reviews (
  id uuid primary key default gen_random_uuid(),
  invoice_anomaly_id uuid not null references public.invoice_anomalies(id),
  action public.anomaly_review_action not null,
  review_note text not null,
  reviewed_by_user_id uuid not null references auth.users(id),
  reviewed_at timestamptz not null default now()
);

create table public.upload_batches (
  id uuid primary key default gen_random_uuid(),
  entry_type public.ledger_entry_type not null,
  status public.upload_batch_status not null default 'draft',
  submitted_by_user_id uuid not null references auth.users(id),
  submitted_by_label_snapshot text not null,
  submitted_at timestamptz not null default now(),
  remarks text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.quick_upload_submissions (
  id uuid primary key default gen_random_uuid(),
  upload_batch_id uuid references public.upload_batches(id),
  entry_type public.ledger_entry_type not null,
  invoice_sequence_id uuid references public.invoice_sequences(id),
  reference_number text,
  entry_date date,
  amount_minor bigint check (amount_minor > 0),
  currency text not null default 'HKD' check (currency = 'HKD'),
  original_amount_minor bigint check (original_amount_minor > 0),
  original_currency text check (original_currency in ('HKD', 'CNY')),
  fx_rate_id uuid references public.exchange_rates(id),
  remarks text,
  submitted_by_user_id uuid not null references auth.users(id),
  submitted_by_label_snapshot text not null,
  submitted_at timestamptz not null default now(),
  status public.submission_status not null default 'draft',
  extraction_provider text,
  extraction_model text,
  extraction_suggestions jsonb not null default '{}'::jsonb,
  validation_results jsonb not null default '[]'::jsonb,
  idempotency_key text not null,
  reviewed_by_user_id uuid references auth.users(id),
  reviewed_at timestamptz,
  rejection_reason text,
  confirmed_ledger_entry_id uuid unique references public.financial_ledger(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (
    (status = 'confirmed' and confirmed_ledger_entry_id is not null and reviewed_by_user_id is not null and reviewed_at is not null)
    or (status <> 'confirmed' and confirmed_ledger_entry_id is null)
  ),
  check (
    (entry_type = 'invoice' and (status = 'draft' or invoice_sequence_id is not null))
    or (entry_type <> 'invoice' and invoice_sequence_id is null)
  ),
  check (
    status in ('draft', 'rejected')
    or (
      reference_number is not null
      and entry_date is not null
      and amount_minor is not null
      and original_amount_minor is not null
      and original_currency is not null
    )
  ),
  check (status <> 'rejected' or rejection_reason is not null),
  unique (submitted_by_user_id, idempotency_key)
);

create table public.attachments (
  id uuid primary key default gen_random_uuid(),
  storage_bucket text not null default 'financial-documents-v2',
  storage_path text not null,
  original_filename text not null,
  mime_type text not null,
  byte_size bigint not null check (byte_size > 0),
  sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  document_kind public.attachment_kind not null,
  scan_status public.scan_status not null default 'pending',
  status public.attachment_status not null default 'active',
  supersedes_attachment_id uuid references public.attachments(id),
  submitted_by_user_id uuid not null references auth.users(id),
  submitted_at timestamptz not null default now(),
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  check (supersedes_attachment_id is null or supersedes_attachment_id <> id),
  unique (storage_bucket, storage_path)
);

create index attachments_sha256_idx on public.attachments (sha256);

create table public.attachment_links (
  id uuid primary key default gen_random_uuid(),
  attachment_id uuid not null references public.attachments(id),
  submission_id uuid references public.quick_upload_submissions(id),
  ledger_entry_id uuid references public.financial_ledger(id),
  payment_id uuid references public.payments(id),
  contract_id uuid references public.contracts(id),
  purpose text,
  created_at timestamptz not null default now(),
  created_by_user_id uuid not null references auth.users(id),
  check (num_nonnulls(submission_id, ledger_entry_id, payment_id, contract_id) = 1)
);

create unique index attachment_links_submission_unique
  on public.attachment_links (attachment_id, submission_id)
  where submission_id is not null;
create unique index attachment_links_ledger_unique
  on public.attachment_links (attachment_id, ledger_entry_id)
  where ledger_entry_id is not null;
create unique index attachment_links_payment_unique
  on public.attachment_links (attachment_id, payment_id)
  where payment_id is not null;
create unique index attachment_links_contract_unique
  on public.attachment_links (attachment_id, contract_id)
  where contract_id is not null;

create table public.upload_duplicate_reviews (
  id uuid primary key default gen_random_uuid(),
  submission_id uuid not null references public.quick_upload_submissions(id),
  candidate_attachment_id uuid references public.attachments(id),
  candidate_submission_id uuid references public.quick_upload_submissions(id),
  candidate_ledger_entry_id uuid references public.financial_ledger(id),
  match_type public.duplicate_match_type not null,
  match_evidence jsonb not null default '{}'::jsonb,
  decision public.duplicate_upload_decision not null default 'pending',
  decided_by_user_id uuid references auth.users(id),
  decided_at timestamptz,
  decision_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  updated_by_user_id uuid references auth.users(id),
  check (num_nonnulls(candidate_attachment_id, candidate_submission_id, candidate_ledger_entry_id) >= 1),
  check (
    (decision = 'pending' and decided_by_user_id is null and decided_at is null)
    or (decision <> 'pending' and decided_by_user_id is not null and decided_at is not null)
  ),
  check (
    decision not in ('replace_with_new_version', 'keep_as_distinct')
    or coalesce(btrim(decision_note), '') <> ''
  )
);

create unique index upload_duplicate_reviews_attachment_match_unique
  on public.upload_duplicate_reviews (submission_id, candidate_attachment_id, match_type)
  where candidate_attachment_id is not null;

create table public.import_batches (
  id uuid primary key default gen_random_uuid(),
  source_system text not null,
  source_snapshot_at timestamptz not null,
  source_checksum text not null,
  migration_version text not null,
  status public.import_status not null default 'staged',
  started_by_user_id uuid not null references auth.users(id),
  started_at timestamptz not null default now(),
  completed_at timestamptz,
  summary jsonb not null default '{}'::jsonb,
  unique (source_system, source_checksum, migration_version)
);

create table public.legacy_import_rows (
  id uuid primary key default gen_random_uuid(),
  import_batch_id uuid not null references public.import_batches(id),
  legacy_source text not null,
  legacy_id text not null,
  raw_payload jsonb not null,
  row_checksum text not null,
  status public.import_row_status not null default 'staged',
  validation_results jsonb not null default '[]'::jsonb,
  canonical_table text,
  canonical_id uuid,
  reviewed_by_user_id uuid references auth.users(id),
  reviewed_at timestamptz,
  review_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (import_batch_id, legacy_source, legacy_id),
  unique (import_batch_id, row_checksum)
);

create table public.migration_id_map (
  id uuid primary key default gen_random_uuid(),
  import_batch_id uuid not null references public.import_batches(id),
  legacy_source text not null,
  legacy_id text not null,
  canonical_table text not null,
  canonical_id uuid not null,
  mapping_reason text not null,
  created_at timestamptz not null default now(),
  created_by_user_id uuid not null references auth.users(id),
  unique (legacy_source, legacy_id),
  unique (canonical_table, canonical_id, legacy_source, legacy_id)
);

create table public.reconciliation_runs (
  id uuid primary key default gen_random_uuid(),
  import_batch_id uuid not null references public.import_batches(id),
  status public.reconciliation_status not null default 'running',
  period_start date,
  period_end date,
  cutoff_at timestamptz,
  dimensions jsonb not null default '[]'::jsonb,
  legacy_totals jsonb not null default '{}'::jsonb,
  v2_totals jsonb not null default '{}'::jsonb,
  started_by_user_id uuid not null references auth.users(id),
  started_at timestamptz not null default now(),
  completed_at timestamptz,
  approved_by_user_id uuid references auth.users(id),
  approved_at timestamptz,
  check (period_end is null or period_start is null or period_end >= period_start)
);

create table public.reconciliation_differences (
  id uuid primary key default gen_random_uuid(),
  reconciliation_run_id uuid not null references public.reconciliation_runs(id),
  dimension_name text not null,
  dimension_key text not null,
  metric_name text not null,
  currency text check (currency is null or currency = 'HKD'),
  legacy_value jsonb,
  v2_value jsonb,
  delta_minor bigint,
  classification public.difference_classification not null default 'unexplained',
  explanation text,
  approved_by_user_id uuid references auth.users(id),
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  unique (reconciliation_run_id, dimension_name, dimension_key, metric_name, currency),
  check (classification = 'unexplained' or explanation is not null),
  check (approved_at is null or approved_by_user_id is not null)
);

create table public.audit_events (
  id bigint generated always as identity primary key,
  entity_table text not null,
  entity_id uuid not null,
  action text not null,
  before_data jsonb,
  after_data jsonb,
  actor_user_id uuid references auth.users(id),
  occurred_at timestamptz not null default now(),
  request_id text,
  reason text
);

create index audit_events_entity_idx
  on public.audit_events (entity_table, entity_id, occurred_at desc);

-- Authorization helpers live outside the exposed public schema. SECURITY DEFINER
-- is limited to role lookup/audit insertion, has a fixed search_path, and is not
-- executable by anon.
create or replace function app_private.is_admin()
returns boolean
language sql
stable
security definer
set search_path = pg_catalog, public, auth
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.role = 'admin'
      and p.is_active = true
  );
$$;

revoke all on function app_private.is_admin() from public, anon;
grant execute on function app_private.is_admin() to authenticated;

create or replace function app_private.set_updated_metadata()
returns trigger
language plpgsql
set search_path = pg_catalog, public, auth
as $$
begin
  new.updated_at := now();
  if to_jsonb(new) ? 'updated_by_user_id' then
    new.updated_by_user_id := coalesce(auth.uid(), new.updated_by_user_id);
  end if;
  if to_jsonb(new) ? 'version' then
    new.version := old.version + 1;
  end if;
  return new;
end;
$$;

create or replace function app_private.prepare_invoice_sequence()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  contract_reference text;
begin
  select contract_number
    into contract_reference
    from public.contracts
   where id = new.contract_id;

  if contract_reference is null then
    raise exception using
      errcode = '23514',
      message = 'invoice sequence requires a valid contract';
  end if;

  new.scope_key := contract_reference;
  new.prefix := contract_reference || '-INV-Z';
  return new;
end;
$$;

revoke all on function app_private.prepare_invoice_sequence() from public, anon, authenticated;

create or replace function app_private.validate_hkd_conversion()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  row_data jsonb := to_jsonb(new);
  canonical_amount bigint := coalesce(
    nullif(row_data ->> 'amount_minor', '')::bigint,
    nullif(row_data ->> 'amount_due_minor', '')::bigint
  );
  original_amount bigint := nullif(row_data ->> 'original_amount_minor', '')::bigint;
  original_currency_code text := row_data ->> 'original_currency';
  canonical_currency_code text := row_data ->> 'currency';
  rate_id uuid := nullif(row_data ->> 'fx_rate_id', '')::uuid;
  row_status text := row_data ->> 'status';
  row_remarks text := row_data ->> 'remarks';
  source_currency_code text;
  target_currency_code text;
  conversion_rate numeric(18, 8);
  effective_date date;
  upload_local_date date := (
    coalesce(
      nullif(row_data ->> 'submitted_at', '')::timestamptz,
      nullif(row_data ->> 'created_at', '')::timestamptz,
      now()
    ) at time zone 'Asia/Hong_Kong'
  )::date;
begin
  if canonical_amount is null or original_amount is null or original_currency_code is null then
    if tg_table_name = 'quick_upload_submissions' and row_status = 'draft' then
      return new;
    end if;
    raise exception using
      errcode = '23514',
      message = 'canonical HKD amount and original amount/currency are required';
  end if;

  if canonical_currency_code is distinct from 'HKD' then
    raise exception using errcode = '23514', message = 'P0 canonical currency must be HKD';
  end if;

  if original_currency_code = 'HKD' then
    if rate_id is not null or original_amount <> canonical_amount then
      raise exception using
        errcode = '23514',
        message = 'HKD records must keep the same original/canonical amount and have no FX rate';
    end if;
  elsif original_currency_code = 'CNY' then
    if rate_id is null then
      raise exception using errcode = '23514', message = 'CNY records require approved FX evidence';
    end if;

    select source_currency, target_currency, hkd_per_source_unit, rate_effective_date
      into source_currency_code, target_currency_code, conversion_rate, effective_date
      from public.exchange_rates
     where id = rate_id;

    if source_currency_code is distinct from 'CNY'
       or target_currency_code is distinct from 'HKD'
       or conversion_rate is null then
      raise exception using errcode = '23514', message = 'FX evidence must be CNY to HKD';
    end if;
    if effective_date > upload_local_date then
      raise exception using errcode = '23514', message = 'FX effective date cannot be after the upload date';
    end if;
    if round(original_amount::numeric * conversion_rate)::bigint <> canonical_amount then
      raise exception using errcode = '23514', message = 'stored HKD amount does not match original CNY amount and FX rate';
    end if;
    if coalesce(btrim(row_remarks), '') = '' then
      raise exception using errcode = '23514', message = 'CNY conversion requires a human-readable remark';
    end if;
  else
    raise exception using errcode = '23514', message = 'P0 original currency must be HKD or CNY';
  end if;

  return new;
end;
$$;

revoke all on function app_private.validate_hkd_conversion() from public, anon, authenticated;

create or replace function app_private.validate_invoice_reference()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  expected_prefix text;
begin
  if new.entry_type = 'invoice' then
    if tg_table_name = 'quick_upload_submissions'
       and to_jsonb(new) ->> 'status' = 'draft'
       and (new.invoice_sequence_id is null or new.reference_number is null) then
      return new;
    end if;

    select prefix
      into expected_prefix
      from public.invoice_sequences
     where id = new.invoice_sequence_id;

    if expected_prefix is null
       or new.reference_number !~ ('^' || expected_prefix || '[0-9]{3}$') then
      raise exception using
        errcode = '23514',
        message = format(
          'invoice reference %s must match its contract format %s999',
          new.reference_number,
          coalesce(expected_prefix, '[missing-sequence]-INV-Z')
        );
    end if;
  end if;
  return new;
end;
$$;

revoke all on function app_private.validate_invoice_reference() from public, anon, authenticated;

create or replace function app_private.ensure_ledger_type()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  expected_type public.ledger_entry_type := tg_argv[0]::public.ledger_entry_type;
  actual_type public.ledger_entry_type;
  sequence_contract_id uuid;
begin
  select l.entry_type, s.contract_id
    into actual_type, sequence_contract_id
    from public.financial_ledger l
    left join public.invoice_sequences s on s.id = l.invoice_sequence_id
   where l.id = new.ledger_entry_id;

  if actual_type is distinct from expected_type then
    raise exception 'ledger entry % must be type %, got %', new.ledger_entry_id, expected_type, actual_type;
  end if;
  if expected_type = 'invoice'::public.ledger_entry_type
     and new.contract_id is distinct from sequence_contract_id then
    raise exception using
      errcode = '23514',
      message = 'invoice detail contract must match its Invoice Sequence Scope contract';
  end if;
  return new;
end;
$$;

revoke all on function app_private.ensure_ledger_type() from public, anon, authenticated;

create or replace function app_private.ensure_invoice_line_parent()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  actual_type public.ledger_entry_type;
  ledger_currency text;
  charge_currency text;
begin
  select entry_type, currency
    into actual_type, ledger_currency
    from public.financial_ledger
   where id = new.invoice_ledger_entry_id;

  if actual_type is distinct from 'invoice'::public.ledger_entry_type then
    raise exception 'invoice line parent % is not an invoice', new.invoice_ledger_entry_id;
  end if;
  if ledger_currency is distinct from new.currency then
    raise exception 'invoice line currency % does not match ledger currency %', new.currency, ledger_currency;
  end if;
  if new.rent_charge_id is not null then
    select currency
      into charge_currency
      from public.rent_charges
     where id = new.rent_charge_id;
    if charge_currency is distinct from new.currency then
      raise exception 'invoice line currency % does not match rent charge currency %', new.currency, charge_currency;
    end if;
  end if;
  return new;
end;
$$;

revoke all on function app_private.ensure_invoice_line_parent() from public, anon, authenticated;

create or replace function app_private.ensure_payment_allocation_targets()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  payment_currency text;
  payment_direction_value public.payment_direction;
  charge_currency text;
  invoice_type public.ledger_entry_type;
  invoice_currency text;
begin
  select currency, direction
    into payment_currency, payment_direction_value
    from public.payments
   where id = new.payment_id;
  select currency
    into charge_currency
    from public.rent_charges
   where id = new.rent_charge_id;

  if payment_direction_value is distinct from 'incoming'::public.payment_direction then
    raise exception 'rent payment allocation requires an incoming payment';
  end if;
  if payment_currency is distinct from new.currency or charge_currency is distinct from new.currency then
    raise exception 'payment allocation currency must match payment and rent charge';
  end if;

  if new.invoice_ledger_entry_id is not null then
    select entry_type, currency
      into invoice_type, invoice_currency
      from public.financial_ledger
     where id = new.invoice_ledger_entry_id;
    if invoice_type is distinct from 'invoice'::public.ledger_entry_type
       or invoice_currency is distinct from new.currency then
      raise exception 'payment allocation invoice target is invalid';
    end if;
    if not exists (
      select 1
      from public.invoice_lines il
      where il.invoice_ledger_entry_id = new.invoice_ledger_entry_id
        and il.rent_charge_id = new.rent_charge_id
        and il.line_type = 'rent'
    ) then
      raise exception 'invoice does not bill the selected rent charge';
    end if;
  end if;
  return new;
end;
$$;

revoke all on function app_private.ensure_payment_allocation_targets() from public, anon, authenticated;

create or replace function app_private.ensure_utility_allocation_targets()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  ledger_type public.ledger_entry_type;
  ledger_currency text;
  expense_currency text;
begin
  select entry_type, currency
    into ledger_type, ledger_currency
    from public.financial_ledger
   where id = new.utility_payment_ledger_entry_id;
  select currency
    into expense_currency
    from public.utility_expenses
   where id = new.utility_expense_id;

  if ledger_type is distinct from 'utility_payment'::public.ledger_entry_type then
    raise exception 'utility allocation parent is not a utility payment';
  end if;
  if ledger_currency is distinct from new.currency or expense_currency is distinct from new.currency then
    raise exception 'utility allocation currency must match payment and expense';
  end if;
  return new;
end;
$$;

revoke all on function app_private.ensure_utility_allocation_targets() from public, anon, authenticated;

create or replace function app_private.assert_invoice_total_balanced()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  candidate_id uuid;
  invoice_id uuid;
  ledger_amount bigint;
  line_amount bigint;
begin
  if tg_table_name = 'financial_ledger' then
    if tg_op = 'DELETE' then
      candidate_id := old.id;
    else
      candidate_id := new.id;
    end if;
    foreach candidate_id in array array[candidate_id]
    loop
      select id, amount_minor
        into invoice_id, ledger_amount
        from public.financial_ledger
       where id = candidate_id
         and entry_type = 'invoice';

      if invoice_id is null then
        continue;
      end if;

      select coalesce(sum(amount_minor), 0)
        into line_amount
        from public.invoice_lines
       where invoice_ledger_entry_id = invoice_id;

      if line_amount <> ledger_amount then
        raise exception 'invoice % line total % does not equal ledger amount %', invoice_id, line_amount, ledger_amount;
      end if;
    end loop;
    return null;
  end if;

  foreach candidate_id in array array[
    case when tg_op = 'DELETE' then old.invoice_ledger_entry_id else new.invoice_ledger_entry_id end,
    case when tg_op = 'UPDATE' then old.invoice_ledger_entry_id else null end
  ]
  loop
    if candidate_id is null then
      continue;
    end if;

    select id, amount_minor
      into invoice_id, ledger_amount
      from public.financial_ledger
     where id = candidate_id
       and entry_type = 'invoice';

    if invoice_id is null then
      continue;
    end if;

    select coalesce(sum(amount_minor), 0)
      into line_amount
      from public.invoice_lines
     where invoice_ledger_entry_id = invoice_id;

    if line_amount <> ledger_amount then
      raise exception 'invoice % line total % does not equal ledger amount %', invoice_id, line_amount, ledger_amount;
    end if;
  end loop;
  return null;
end;
$$;

revoke all on function app_private.assert_invoice_total_balanced() from public, anon, authenticated;

create or replace function app_private.assert_payment_allocation_total()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public
as $$
declare
  candidate_id uuid;
  payment_id_to_check uuid;
  payment_amount bigint;
  allocation_amount bigint;
begin
  if tg_table_name = 'payments' then
    if tg_op = 'DELETE' then
      candidate_id := old.id;
    else
      candidate_id := new.id;
    end if;
    foreach candidate_id in array array[candidate_id]
    loop
      select id, amount_minor
        into payment_id_to_check, payment_amount
        from public.payments
       where id = candidate_id;

      if payment_id_to_check is null then
        continue;
      end if;

      select coalesce(sum(amount_minor), 0)
        into allocation_amount
        from public.payment_allocations
       where payment_id = payment_id_to_check;

      if allocation_amount > payment_amount then
        raise exception 'payment % allocations % exceed payment amount %', payment_id_to_check, allocation_amount, payment_amount;
      end if;
    end loop;
    return null;
  end if;

  foreach candidate_id in array array[
    case when tg_op = 'DELETE' then old.payment_id else new.payment_id end,
    case when tg_op = 'UPDATE' then old.payment_id else null end
  ]
  loop
    if candidate_id is null then
      continue;
    end if;

    select id, amount_minor
      into payment_id_to_check, payment_amount
      from public.payments
     where id = candidate_id;

    if payment_id_to_check is null then
      continue;
    end if;

    select coalesce(sum(amount_minor), 0)
      into allocation_amount
      from public.payment_allocations
     where payment_id = payment_id_to_check;

    if allocation_amount > payment_amount then
      raise exception 'payment % allocations % exceed payment amount %', payment_id_to_check, allocation_amount, payment_amount;
    end if;
  end loop;
  return null;
end;
$$;

revoke all on function app_private.assert_payment_allocation_total() from public, anon, authenticated;

create or replace function app_private.protect_financial_provenance()
returns trigger
language plpgsql
set search_path = pg_catalog, public, auth
as $$
begin
  if tg_op = 'UPDATE' then
    if new.submitted_by_user_id <> old.submitted_by_user_id
       or new.submitted_by_label_snapshot <> old.submitted_by_label_snapshot
       or new.submitted_at <> old.submitted_at
       or new.confirmed_by_user_id <> old.confirmed_by_user_id
       or new.confirmed_at <> old.confirmed_at
       or new.source <> old.source
       or new.legacy_source is distinct from old.legacy_source
       or new.legacy_id is distinct from old.legacy_id then
      raise exception 'financial provenance fields are immutable';
    end if;
  end if;
  return new;
end;
$$;

create or replace function app_private.protect_quick_upload_submission()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public, auth
as $$
declare
  admin_user boolean := app_private.is_admin();
  batch_entry_type public.ledger_entry_type;
  batch_submitter uuid;
begin
  if new.upload_batch_id is not null then
    select entry_type, submitted_by_user_id
      into batch_entry_type, batch_submitter
      from public.upload_batches
     where id = new.upload_batch_id;
    if batch_entry_type is distinct from new.entry_type then
      raise exception 'submission type must match its upload batch';
    end if;
    if not admin_user and batch_submitter is distinct from auth.uid() then
      raise exception 'submission batch must belong to the authenticated user';
    end if;
  end if;

  if tg_op = 'INSERT' then
    if auth.uid() is null or new.submitted_by_user_id <> auth.uid() then
      raise exception 'submission owner must be the authenticated user';
    end if;
    if not admin_user and new.status not in ('draft', 'pending_review') then
      raise exception 'uploader cannot create a reviewed submission';
    end if;
  elsif tg_op = 'UPDATE' then
    if new.submitted_by_user_id <> old.submitted_by_user_id
       or new.submitted_by_label_snapshot <> old.submitted_by_label_snapshot
       or new.submitted_at <> old.submitted_at
       or new.idempotency_key <> old.idempotency_key then
      raise exception 'submission provenance fields are immutable';
    end if;

    if not admin_user then
      if old.submitted_by_user_id <> auth.uid() or old.status <> 'draft' then
        raise exception 'uploader may edit only their own draft';
      end if;
      if new.status not in ('draft', 'pending_review')
         or new.reviewed_by_user_id is not null
         or new.reviewed_at is not null
         or new.confirmed_ledger_entry_id is not null then
        raise exception 'uploader cannot review or confirm a submission';
      end if;
    end if;
  end if;
  return new;
end;
$$;

revoke all on function app_private.protect_quick_upload_submission() from public, anon, authenticated;

create or replace function app_private.protect_upload_batch()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public, auth
as $$
declare
  admin_user boolean := app_private.is_admin();
begin
  if tg_op = 'INSERT' then
    if auth.uid() is null or new.submitted_by_user_id <> auth.uid() then
      raise exception 'batch owner must be the authenticated user';
    end if;
    if not admin_user and new.status not in ('draft', 'submitted') then
      raise exception 'uploader cannot create a reviewed batch';
    end if;
  elsif tg_op = 'UPDATE' then
    if new.submitted_by_user_id <> old.submitted_by_user_id
       or new.submitted_by_label_snapshot <> old.submitted_by_label_snapshot
       or new.submitted_at <> old.submitted_at
       or new.entry_type <> old.entry_type then
      raise exception 'batch provenance and type are immutable';
    end if;
    if not admin_user then
      if old.submitted_by_user_id <> auth.uid() or old.status <> 'draft' then
        raise exception 'uploader may edit only their own draft batch';
      end if;
      if new.status not in ('draft', 'submitted') then
        raise exception 'uploader cannot complete or reject a batch';
      end if;
    end if;
  end if;
  return new;
end;
$$;

revoke all on function app_private.protect_upload_batch() from public, anon, authenticated;

create or replace function app_private.protect_duplicate_review()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public, auth
as $$
begin
  if tg_op = 'UPDATE' and not app_private.is_admin() then
    if old.decision <> 'pending' then
      raise exception 'a duplicate decision cannot be overwritten';
    end if;
    if new.submission_id <> old.submission_id
       or new.candidate_attachment_id is distinct from old.candidate_attachment_id
       or new.candidate_submission_id is distinct from old.candidate_submission_id
       or new.candidate_ledger_entry_id is distinct from old.candidate_ledger_entry_id
       or new.match_type <> old.match_type
       or new.match_evidence <> old.match_evidence
       or new.created_at <> old.created_at then
      raise exception 'duplicate match evidence is immutable';
    end if;
    if new.decision = 'pending' or new.decided_by_user_id is distinct from auth.uid() then
      raise exception 'duplicate decision must be made by the authenticated submission owner';
    end if;
  end if;
  return new;
end;
$$;

revoke all on function app_private.protect_duplicate_review() from public, anon, authenticated;

create or replace function app_private.write_audit_event()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public, auth
as $$
declare
  row_id uuid;
  row_data jsonb;
begin
  row_data := case when tg_op = 'DELETE' then to_jsonb(old) else to_jsonb(new) end;
  row_id := coalesce(
    nullif(row_data ->> 'id', '')::uuid,
    nullif(row_data ->> 'ledger_entry_id', '')::uuid
  );
  if row_id is null then
    raise exception 'audited table % must expose id or ledger_entry_id', tg_table_name;
  end if;
  insert into public.audit_events (
    entity_table,
    entity_id,
    action,
    before_data,
    after_data,
    actor_user_id
  ) values (
    tg_table_name,
    row_id,
    lower(tg_op),
    case when tg_op in ('UPDATE', 'DELETE') then to_jsonb(old) end,
    case when tg_op in ('INSERT', 'UPDATE') then to_jsonb(new) end,
    auth.uid()
  );
  return case when tg_op = 'DELETE' then old else new end;
end;
$$;

revoke all on function app_private.write_audit_event() from public, anon, authenticated;

create trigger invoice_details_type_guard
before insert or update on public.invoice_details
for each row execute function app_private.ensure_ledger_type('invoice');

create trigger invoice_sequences_contract_scope_guard
before insert or update of contract_id, scope_key, prefix on public.invoice_sequences
for each row execute function app_private.prepare_invoice_sequence();

create trigger financial_ledger_invoice_reference_guard
before insert or update of entry_type, reference_number, invoice_sequence_id on public.financial_ledger
for each row execute function app_private.validate_invoice_reference();

create trigger financial_ledger_hkd_conversion_guard
before insert or update on public.financial_ledger
for each row execute function app_private.validate_hkd_conversion();

create trigger deposit_details_type_guard
before insert or update on public.deposit_details
for each row execute function app_private.ensure_ledger_type('deposit');

create trigger utility_payment_details_type_guard
before insert or update on public.utility_payment_details
for each row execute function app_private.ensure_ledger_type('utility_payment');

create trigger utility_expenses_hkd_conversion_guard
before insert or update on public.utility_expenses
for each row execute function app_private.validate_hkd_conversion();

create trigger invoice_lines_parent_guard
before insert or update on public.invoice_lines
for each row execute function app_private.ensure_invoice_line_parent();

create trigger payment_allocations_target_guard
before insert or update on public.payment_allocations
for each row execute function app_private.ensure_payment_allocation_targets();

create trigger payments_hkd_conversion_guard
before insert or update on public.payments
for each row execute function app_private.validate_hkd_conversion();

create trigger utility_payment_allocations_target_guard
before insert or update on public.utility_payment_allocations
for each row execute function app_private.ensure_utility_allocation_targets();

create constraint trigger invoice_ledger_total_guard
after insert or update of amount_minor on public.financial_ledger
deferrable initially deferred
for each row execute function app_private.assert_invoice_total_balanced();

create constraint trigger invoice_lines_total_guard
after insert or update or delete on public.invoice_lines
deferrable initially deferred
for each row execute function app_private.assert_invoice_total_balanced();

create constraint trigger payment_total_guard
after insert or update of amount_minor on public.payments
deferrable initially deferred
for each row execute function app_private.assert_payment_allocation_total();

create constraint trigger payment_allocations_total_guard
after insert or update or delete on public.payment_allocations
deferrable initially deferred
for each row execute function app_private.assert_payment_allocation_total();

create trigger financial_ledger_provenance_guard
before update on public.financial_ledger
for each row execute function app_private.protect_financial_provenance();

create trigger payments_provenance_guard
before update on public.payments
for each row execute function app_private.protect_financial_provenance();

create trigger quick_upload_submission_guard
before insert or update on public.quick_upload_submissions
for each row execute function app_private.protect_quick_upload_submission();

create trigger quick_upload_hkd_conversion_guard
before insert or update on public.quick_upload_submissions
for each row execute function app_private.validate_hkd_conversion();

create trigger quick_upload_invoice_reference_guard
before insert or update of entry_type, invoice_sequence_id, reference_number, status
on public.quick_upload_submissions
for each row execute function app_private.validate_invoice_reference();

create trigger upload_batch_guard
before insert or update on public.upload_batches
for each row execute function app_private.protect_upload_batch();

create trigger upload_duplicate_reviews_guard
before update on public.upload_duplicate_reviews
for each row execute function app_private.protect_duplicate_review();

do $$
declare
  table_name text;
begin
  foreach table_name in array array[
    'profiles', 'client_companies', 'residents', 'resident_company_assignments',
    'properties', 'accommodation_spaces', 'contracts', 'occupancies', 'rent_charges',
    'invoice_sequences', 'financial_ledger', 'invoice_details', 'invoice_lines',
    'deposits', 'deposit_details', 'utility_expenses', 'utility_payment_details',
    'payments', 'invoice_issuance_reminders', 'invoice_anomalies',
    'upload_batches', 'quick_upload_submissions', 'upload_duplicate_reviews', 'legacy_import_rows'
  ]
  loop
    execute format(
      'create trigger %I before update on public.%I for each row execute function app_private.set_updated_metadata()',
      table_name || '_updated_metadata',
      table_name
    );
  end loop;
end;
$$;

do $$
declare
  table_name text;
begin
  foreach table_name in array array[
    'exchange_rates', 'financial_ledger', 'invoice_details', 'invoice_lines', 'deposit_details',
    'utility_payment_details', 'payments', 'payment_allocations',
    'invoice_issuance_reminders', 'invoice_anomalies', 'invoice_anomaly_reviews',
    'quick_upload_submissions', 'upload_duplicate_reviews', 'reconciliation_differences'
  ]
  loop
    execute format(
      'create trigger %I after insert or update or delete on public.%I for each row execute function app_private.write_audit_event()',
      table_name || '_audit',
      table_name
    );
  end loop;
end;
$$;

create or replace view public.v_financial_ledger_admin
with (security_invoker = true)
as
select
  l.id,
  l.entry_type,
  l.reference_number,
  l.normalized_reference_number,
  s.scope_key as invoice_sequence_scope,
  l.entry_date,
  l.amount_minor,
  l.currency,
  l.original_amount_minor,
  l.original_currency,
  l.fx_rate_id,
  fx.hkd_per_source_unit as fx_rate_to_hkd,
  fx.rate_effective_date as fx_rate_effective_date,
  fx.source_name as fx_rate_source,
  l.remarks,
  l.status,
  l.source,
  l.submitted_by_user_id,
  l.submitted_by_label_snapshot as by_who,
  l.submitted_at,
  l.confirmed_by_user_id,
  confirmer.display_name as confirmed_by,
  l.confirmed_at,
  l.updated_by_user_id,
  updater.display_name as updated_by,
  l.updated_at,
  l.version,
  l.supersedes_entry_id,
  l.legacy_source,
  l.legacy_id
from public.financial_ledger l
left join public.invoice_sequences s on s.id = l.invoice_sequence_id
left join public.exchange_rates fx on fx.id = l.fx_rate_id
left join public.profiles confirmer on confirmer.id = l.confirmed_by_user_id
left join public.profiles updater on updater.id = l.updated_by_user_id;

create or replace view public.v_invoice_details_admin
with (security_invoker = true)
as
select
  l.id as invoice_ledger_entry_id,
  l.reference_number,
  s.scope_key as invoice_sequence_scope,
  l.entry_date,
  d.issue_time_status,
  d.issued_at,
  d.due_at,
  d.invoice_status,
  l.amount_minor,
  coalesce(sum(il.amount_minor), 0)::bigint as line_total_minor,
  l.currency,
  l.status as ledger_status,
  d.client_company_id,
  cc.name as client_company_name,
  d.resident_id,
  r.display_name as resident_name,
  d.property_id,
  p.name as property_name,
  d.contract_id,
  l.submitted_by_label_snapshot as by_who,
  l.submitted_at,
  l.confirmed_at,
  l.updated_at,
  l.version
from public.financial_ledger l
join public.invoice_details d on d.ledger_entry_id = l.id
join public.invoice_sequences s on s.id = l.invoice_sequence_id
left join public.invoice_lines il on il.invoice_ledger_entry_id = l.id
left join public.client_companies cc on cc.id = d.client_company_id
left join public.residents r on r.id = d.resident_id
left join public.properties p on p.id = d.property_id
where l.entry_type = 'invoice'
group by
  l.id, s.scope_key, d.ledger_entry_id, cc.name, r.display_name, p.name;

create or replace function public.get_rent_dashboard(
  p_period_start date,
  p_period_end date,
  p_cutoff timestamptz
)
returns table (
  period_start date,
  period_end date,
  cutoff_at timestamptz,
  currency text,
  receivable_minor bigint,
  issued_rent_minor bigint,
  issuance_unknown_minor bigint,
  received_minor bigint,
  outstanding_minor bigint,
  overallocated_minor bigint
)
language sql
stable
security invoker
set search_path = pg_catalog, public
as $$
  with scoped_charges as (
    select c.*
    from public.rent_charges c
    where c.status = 'approved'
      and c.reporting_month between date_trunc('month', p_period_start)::date
                                and date_trunc('month', p_period_end)::date
      and c.approved_at <= p_cutoff
  ),
  issued_by_charge as (
    select
      il.rent_charge_id,
      sum(il.amount_minor)::bigint as issued_minor,
      0::bigint as unknown_minor
    from public.invoice_lines il
    join public.financial_ledger l
      on l.id = il.invoice_ledger_entry_id
     and l.entry_type = 'invoice'
     and l.status = 'confirmed'
    join public.invoice_details d
      on d.ledger_entry_id = l.id
     and d.issue_time_status = 'known'
     and d.issued_at <= p_cutoff
    where il.line_type = 'rent'
      and il.rent_charge_id is not null
    group by il.rent_charge_id
  ),
  unknown_by_charge as (
    select
      il.rent_charge_id,
      sum(il.amount_minor)::bigint as unknown_minor
    from public.invoice_lines il
    join public.financial_ledger l
      on l.id = il.invoice_ledger_entry_id
     and l.entry_type = 'invoice'
     and l.status = 'confirmed'
    join public.invoice_details d
      on d.ledger_entry_id = l.id
     and d.issue_time_status = 'unknown_legacy'
    where il.line_type = 'rent'
      and il.rent_charge_id is not null
    group by il.rent_charge_id
  ),
  allocations_by_charge as (
    select
      pa.rent_charge_id,
      sum(pa.amount_minor)::bigint as allocated_minor
    from public.payment_allocations pa
    join public.payments p
      on p.id = pa.payment_id
     and p.status = 'confirmed'
     and p.direction = 'incoming'
     and p.paid_at <= p_cutoff
    group by pa.rent_charge_id
  ),
  per_charge as (
    select
      c.id,
      c.currency,
      c.amount_minor as receivable_minor,
      coalesce(i.issued_minor, 0) as issued_minor,
      coalesce(u.unknown_minor, 0) as unknown_minor,
      least(c.amount_minor, coalesce(a.allocated_minor, 0))::bigint as received_minor,
      greatest(c.amount_minor - coalesce(a.allocated_minor, 0), 0)::bigint as outstanding_minor,
      greatest(coalesce(a.allocated_minor, 0) - c.amount_minor, 0)::bigint as overallocated_minor
    from scoped_charges c
    left join issued_by_charge i on i.rent_charge_id = c.id
    left join unknown_by_charge u on u.rent_charge_id = c.id
    left join allocations_by_charge a on a.rent_charge_id = c.id
  )
  select
    p_period_start,
    p_period_end,
    p_cutoff,
    pc.currency,
    coalesce(sum(pc.receivable_minor), 0)::bigint,
    coalesce(sum(pc.issued_minor), 0)::bigint,
    coalesce(sum(pc.unknown_minor), 0)::bigint,
    coalesce(sum(pc.received_minor), 0)::bigint,
    coalesce(sum(pc.outstanding_minor), 0)::bigint,
    coalesce(sum(pc.overallocated_minor), 0)::bigint
  from per_charge pc
  group by pc.currency;
$$;

comment on function public.get_rent_dashboard(date, date, timestamptz) is
  'Single rent KPI contract. receivable = received + outstanding per currency; issued requires a real issue timestamp.';

-- Enable RLS and remove default client privileges for every exposed table.
do $$
declare
  table_name text;
begin
  foreach table_name in array array[
    'profiles', 'exchange_rates', 'client_companies', 'residents', 'resident_company_assignments',
    'properties', 'accommodation_spaces', 'contracts', 'occupancies', 'rent_charges',
    'invoice_sequences', 'financial_ledger', 'invoice_details', 'invoice_lines',
    'deposits', 'deposit_details', 'utility_expenses', 'utility_payment_details',
    'utility_payment_allocations', 'payments', 'payment_allocations',
    'invoice_issuance_reminders', 'invoice_anomalies', 'invoice_anomaly_reviews',
    'upload_batches', 'quick_upload_submissions', 'upload_duplicate_reviews',
    'attachments', 'attachment_links',
    'import_batches', 'legacy_import_rows', 'migration_id_map',
    'reconciliation_runs', 'reconciliation_differences', 'audit_events'
  ]
  loop
    execute format('alter table public.%I enable row level security', table_name);
    execute format('revoke all on table public.%I from anon, authenticated', table_name);
  end loop;
end;
$$;

-- Admin-only canonical/business tables. DELETE is intentionally not granted.
do $$
declare
  table_name text;
begin
  foreach table_name in array array[
    'client_companies', 'residents', 'resident_company_assignments', 'properties',
    'accommodation_spaces', 'contracts', 'occupancies', 'rent_charges',
    'invoice_sequences', 'financial_ledger', 'invoice_details', 'invoice_lines',
    'deposits', 'deposit_details', 'utility_expenses', 'utility_payment_details',
    'utility_payment_allocations', 'payments', 'payment_allocations',
    'invoice_issuance_reminders', 'invoice_anomalies', 'invoice_anomaly_reviews',
    'upload_duplicate_reviews',
    'import_batches', 'legacy_import_rows', 'migration_id_map',
    'reconciliation_runs', 'reconciliation_differences'
  ]
  loop
    execute format('grant select, insert, update on table public.%I to authenticated', table_name);
    execute format(
      'create policy %I on public.%I for all to authenticated using ((select app_private.is_admin())) with check ((select app_private.is_admin()))',
      table_name || '_admin_all',
      table_name
    );
  end loop;
end;
$$;

grant select, update on table public.profiles to authenticated;
create policy profiles_self_or_admin_select
  on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select app_private.is_admin()));
create policy profiles_admin_update
  on public.profiles for update to authenticated
  using ((select app_private.is_admin()))
  with check ((select app_private.is_admin()));

grant select, insert on table public.exchange_rates to authenticated;
create policy exchange_rates_authenticated_select
  on public.exchange_rates for select to authenticated
  using (true);
create policy exchange_rates_admin_insert
  on public.exchange_rates for insert to authenticated
  with check ((select app_private.is_admin()));

grant insert, select, update on table public.upload_batches to authenticated;
create policy upload_batches_owner_select
  on public.upload_batches for select to authenticated
  using (submitted_by_user_id = (select auth.uid()) or (select app_private.is_admin()));
create policy upload_batches_owner_insert
  on public.upload_batches for insert to authenticated
  with check (submitted_by_user_id = (select auth.uid()) or (select app_private.is_admin()));
create policy upload_batches_owner_update
  on public.upload_batches for update to authenticated
  using (submitted_by_user_id = (select auth.uid()) or (select app_private.is_admin()))
  with check (submitted_by_user_id = (select auth.uid()) or (select app_private.is_admin()));

grant insert, select, update on table public.quick_upload_submissions to authenticated;
create policy quick_upload_owner_select
  on public.quick_upload_submissions for select to authenticated
  using (submitted_by_user_id = (select auth.uid()) or (select app_private.is_admin()));
create policy quick_upload_owner_insert
  on public.quick_upload_submissions for insert to authenticated
  with check (submitted_by_user_id = (select auth.uid()) or (select app_private.is_admin()));
create policy quick_upload_owner_update
  on public.quick_upload_submissions for update to authenticated
  using (submitted_by_user_id = (select auth.uid()) or (select app_private.is_admin()))
  with check (submitted_by_user_id = (select auth.uid()) or (select app_private.is_admin()));

create policy upload_duplicate_reviews_owner_select
  on public.upload_duplicate_reviews for select to authenticated
  using (
    (select app_private.is_admin())
    or exists (
      select 1
      from public.quick_upload_submissions s
      where s.id = submission_id
        and s.submitted_by_user_id = (select auth.uid())
    )
  );
create policy upload_duplicate_reviews_owner_update
  on public.upload_duplicate_reviews for update to authenticated
  using (
    (select app_private.is_admin())
    or exists (
      select 1
      from public.quick_upload_submissions s
      where s.id = submission_id
        and s.submitted_by_user_id = (select auth.uid())
    )
  )
  with check (
    (select app_private.is_admin())
    or exists (
      select 1
      from public.quick_upload_submissions s
      where s.id = submission_id
        and s.submitted_by_user_id = (select auth.uid())
    )
  );

grant insert, select on table public.attachments to authenticated;
create policy attachments_owner_or_admin_select
  on public.attachments for select to authenticated
  using (submitted_by_user_id = (select auth.uid()) or (select app_private.is_admin()));
create policy attachments_owner_insert
  on public.attachments for insert to authenticated
  with check (submitted_by_user_id = (select auth.uid()));

grant insert, select on table public.attachment_links to authenticated;
create policy attachment_links_admin_select
  on public.attachment_links for select to authenticated
  using (
    (select app_private.is_admin())
    or (
      submission_id is not null
      and exists (
        select 1
        from public.quick_upload_submissions s
        where s.id = submission_id
          and s.submitted_by_user_id = (select auth.uid())
      )
    )
  );
create policy attachment_links_submission_owner_insert
  on public.attachment_links for insert to authenticated
  with check (
    (select app_private.is_admin())
    or (
      submission_id is not null
      and ledger_entry_id is null
      and payment_id is null
      and contract_id is null
      and created_by_user_id = (select auth.uid())
      and exists (
        select 1
        from public.attachments a
        where a.id = attachment_id
          and a.submitted_by_user_id = (select auth.uid())
      )
      and exists (
        select 1
        from public.quick_upload_submissions s
        where s.id = submission_id
          and s.submitted_by_user_id = (select auth.uid())
          and s.status in ('draft', 'pending_review')
      )
    )
  );

grant select on table public.audit_events to authenticated;
create policy audit_events_admin_select
  on public.audit_events for select to authenticated
  using ((select app_private.is_admin()));

revoke all on public.v_financial_ledger_admin, public.v_invoice_details_admin from anon, authenticated;
grant select on public.v_financial_ledger_admin, public.v_invoice_details_admin to authenticated;

revoke all on function public.get_rent_dashboard(date, date, timestamptz) from public, anon;
grant execute on function public.get_rent_dashboard(date, date, timestamptz) to authenticated;

-- Storage bucket and storage.objects policies intentionally belong to a separate,
-- reviewed infrastructure migration after retention/privacy decisions. The
-- attachments table defaults to the private bucket name financial-documents-v2.

commit;
