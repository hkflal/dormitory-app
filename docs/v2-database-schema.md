# Dormitory Management v2 — Database Schema for Review

Status: accepted platform and business decisions incorporated; physical schema remains review-only. Nothing in this document or the companion SQL file has been applied to Firebase, Supabase, or production.

Companion DDL: `docs/v2-supabase-schema.sql`  
Local smoke test: `docs/v2-supabase-schema-smoke.sql`

## 1. Recommendation

Use **Supabase/PostgreSQL as the v2 source of truth** and build the editable Financial Ledger inside the authenticated v2 application. Airtable is not part of v2.

Why this fits the requirements:

- PostgreSQL can enforce invoice uniqueness with a real unique index inside the same transaction that confirms the invoice.
- Foreign keys make invoice lines, rent charges, payments, allocations, attachments, and audit history explicit rather than relying on duplicated text fields.
- Supabase Auth and Row Level Security can keep the Financial Ledger admin-only while allowing an authenticated uploader to see only their own Quick Upload submissions.
- Realtime can refresh the admin table without weakening database constraints.
- Storage can hold private supporting files while PostgreSQL stores checksums and typed links.
- The schema supports SQL views/functions for one dashboard calculation contract and human-readable CSV exports.

## 2. Non-negotiable data rules

1. A Rent Charge, an Invoice, a Payment, a Payment Allocation, and an Attachment are different records.
2. A reminder never creates, reserves, or counts an invoice.
3. A new invoice exists only after an authenticated human confirms it.
4. Each Contract owns one Invoice Sequence Scope. Contract `D10156` permits `D10156-INV-Z001`, `D10156-INV-Z002`, and so on; the reference is permanently unique, including void and superseded invoices.
5. `by_who` means the authenticated uploader/submitter. It is stored as immutable `submitted_by_user_id`; confirmer and later editor identities are separate.
6. Confirmed Financial Ledger rows are never hard-deleted through the application. Corrections use `void` or `superseded`, with audit events.
7. An anomaly is a review signal. Automated rules may open or reopen a flag, but only a human review may resolve/unflag it.
8. P0 canonical money is HKD. A source document may be HKD or CNY/RMB; CNY original amount and approved conversion evidence are preserved separately.
9. New canonical invoices have a known issue timestamp. A legacy `is_issued` flag without historical evidence remains `unknown_legacy`; v2 does not invent an issue date.
10. Dashboard, Invoice Detail, Payment Details, drill-downs, and CSV call the same reporting contract.
11. A duplicate upload always requires a human decision. Replacement creates a new immutable attachment version and never overwrites old evidence.

## 3. Source-of-truth map

| Business fact | Canonical table(s) | Never infer it from |
| --- | --- | --- |
| Expected rent | `rent_charges` | Invoice amount or payment status |
| Issued invoice | `financial_ledger` + `invoice_details` + `invoice_lines` | Reminder or current legacy `is_issued` alone |
| Money received | `payments` | Payment advice file or invoice status |
| Rent settled | `payment_allocations` | Presence of a receipt URL |
| Invoice numbering | `invoice_sequences` + unique invoice index | Suggested next number |
| CNY conversion | `exchange_rates` + original amount fields | Current display rate without date/source |
| Uploaded by whom | `submitted_by_user_id` snapshots | Counterparty, confirmer, or last editor |
| Supporting evidence | `attachments` + `attachment_links` | Scattered URL columns |
| Duplicate upload decision | `upload_duplicate_reviews` | Automatic overwrite or file deletion |
| Human anomaly decision | `invoice_anomaly_reviews` | Current boolean flag only |
| Migration trace | `import_batches`, `legacy_import_rows`, `migration_id_map` | Renamed/deleted legacy rows |

## 4. Relationship overview

```mermaid
erDiagram
    PROFILES ||--o{ QUICK_UPLOAD_SUBMISSIONS : submits
    CLIENT_COMPANIES ||--o{ RESIDENT_COMPANY_ASSIGNMENTS : employs
    RESIDENTS ||--o{ RESIDENT_COMPANY_ASSIGNMENTS : has
    PROPERTIES ||--o{ ACCOMMODATION_SPACES : contains
    RESIDENTS ||--o{ OCCUPANCIES : occupies
    CONTRACTS ||--o{ OCCUPANCIES : governs
    OCCUPANCIES ||--o{ RENT_CHARGES : produces
    RENT_CHARGES ||--o{ INVOICE_ISSUANCE_REMINDERS : prompts
    INVOICE_SEQUENCES ||--o{ FINANCIAL_LEDGER : scopes_invoice
    EXCHANGE_RATES ||--o{ FINANCIAL_LEDGER : converts_source_amount
    FINANCIAL_LEDGER ||--o| INVOICE_DETAILS : invoice_extension
    FINANCIAL_LEDGER ||--o| DEPOSIT_DETAILS : deposit_extension
    FINANCIAL_LEDGER ||--o| UTILITY_PAYMENT_DETAILS : utility_extension
    FINANCIAL_LEDGER ||--o{ INVOICE_LINES : contains
    RENT_CHARGES ||--o{ INVOICE_LINES : billed_by
    FINANCIAL_LEDGER ||--o{ INVOICE_ANOMALIES : flagged_by
    INVOICE_ANOMALIES ||--o{ INVOICE_ANOMALY_REVIEWS : reviewed_by
    PAYMENTS ||--o{ PAYMENT_ALLOCATIONS : allocates
    RENT_CHARGES ||--o{ PAYMENT_ALLOCATIONS : settles
    UPLOAD_BATCHES ||--o{ QUICK_UPLOAD_SUBMISSIONS : groups
    QUICK_UPLOAD_SUBMISSIONS ||--o{ UPLOAD_DUPLICATE_REVIEWS : requires_decision
    QUICK_UPLOAD_SUBMISSIONS o|--o| FINANCIAL_LEDGER : confirms_to
    ATTACHMENTS ||--o{ ATTACHMENT_LINKS : linked_through
```

## 5. Role and access model

| Role | Financial Ledger | Quick Upload | Anomalies | Export | Master data |
| --- | --- | --- | --- | --- | --- |
| `admin` | Read/edit/confirm/void/supersede | All submissions | Review and close | Allowed | Manage |
| `uploader` | No access | Submit all three P0 types, edit own draft, decide duplicate prompt, see own status | No access | No access | No access |
| `viewer` | No P0 access | No P0 write | No access | No access | No access |

The SQL draft enables RLS on every `public` table, gives no access to `anon`, and does not give authenticated clients hard-delete permission. Admin checks use the database `profiles.role`; they do not trust editable user metadata. The custom v2 admin screen should call reviewed database transactions/RPCs for high-risk corrections rather than exposing Supabase Studio to day-to-day users.

## 6. Table dictionary

### 6.1 Identity and master data

#### `profiles`

One row per Supabase Auth user.

| Important fields | Notes |
| --- | --- |
| `id` | FK to `auth.users.id` |
| `display_name`, `email_snapshot` | Readable audit/export labels; not authorization keys |
| `role` | `admin`, `uploader`, or `viewer` |
| `is_active` | Application access switch |

#### `client_companies`

Canonical client organization. `code` is unique; names are display values only.

#### `residents`

Canonical housing person. Legacy `employees` IDs are preserved through migration mapping, not reused as foreign keys.

#### `resident_company_assignments`

Time-bounded resident-to-company history. This avoids overwriting the former company when a resident changes employer.

#### `properties` and `accommodation_spaces`

Property is the managed location. Accommodation Space is an optional room/bed-level child. Occupancy can remain property-level when no bed is selected.

#### `contracts`

Stores approved contract period, payer/company, property, billing day, default rent, and currency. `contract_number` is globally unique and must match `^D[0-9]{5}$`, for example `D10156`.

#### `occupancies`

Time-bounded resident placement linked to property, optional space, and optional contract. Planned, active, ended, and cancelled are explicit states.

### 6.2 Rent and invoices

#### `rent_charges`

One approved amount expected for one occupancy and reporting month. `coverage_start`/`coverage_end` describe service dates; `reporting_month` gives monthly reporting a stable key. Charges can be scheduled, approved, or cancelled.

Key rule: a charge exists independently of invoice and payment records.

#### `invoice_sequences`

One-to-one child of Contract. The database derives `scope_key = D10156` and `prefix = D10156-INV-Z` from the Contract, so company- or property-level free-form sequences cannot be introduced. `next_number_hint` is advisory only; reading it does not reserve anything.

#### `financial_ledger`

The canonical admin register for exactly three P0 types: `invoice`, `deposit`, and `utility_payment`.

| Field | Definition |
| --- | --- |
| `entry_type` | P0 enum: `invoice`, `deposit`, `utility_payment` |
| `reference_number` | Human-facing reference; invoice number for invoice entries |
| `normalized_reference_number` | Generated conservative normalization for matching/uniqueness |
| `invoice_sequence_id` | Required only for invoice entries |
| `invoice_sequence_number` | Parsed `001`–`999` integer used for uniqueness and gap detection |
| `entry_date` | Common UI `date` |
| `amount_minor`, `currency` | Canonical HKD amount used by ledger/dashboard/export |
| `original_amount_minor`, `original_currency` | Amount printed on the source document; HKD or CNY |
| `fx_rate_id` | Required for CNY and forbidden for original HKD |
| `submitted_by_user_id` | Immutable Auth uploader; UI `by_who` |
| `submitted_by_label_snapshot` | Name/email at submission time |
| `confirmed_by_user_id`, `confirmed_at` | Human confirmation identity/time |
| `updated_by_user_id`, `updated_at`, `version` | Optimistic concurrency and edit provenance |
| `status` | `confirmed`, `void`, or `superseded` |
| `supersedes_entry_id` | Correction/replacement chain |
| `source` | `manual`, `quick_upload`, or `legacy_migration` |
| `legacy_source`, `legacy_id`, `migration_version` | Idempotent migration trace |

The unique index is:

```sql
unique (invoice_sequence_id, normalized_reference_number)
where entry_type = 'invoice'
```

It includes confirmed, void, and superseded invoices, so an issued number cannot be recycled. Historical duplicates that violate this rule stay in `legacy_import_rows` for human classification; they are not silently inserted as two canonical invoices. Insert/update validation also checks the exact Contract prefix: a ledger invoice under Contract `D10156` cannot save `D99999-INV-Z001`.

#### `invoice_details`

One-to-one invoice extension of a ledger row. Holds known/unknown legacy issue-time state, `issued_at`, `due_at`, invoice status, payer, resident, property, and contract links. A new invoice must use `issue_time_status = known` and supply a real `issued_at`.

#### `invoice_lines`

The authoritative breakdown of an invoice. Every line has a type, description, coverage period, and amount. Rent lines must link to `rent_charges`; non-rent lines do not enter rent dashboard totals. A deferred database check requires the line total to equal the invoice ledger amount at transaction commit.

#### `exchange_rates`

Append-only approved CNY-to-HKD evidence. `hkd_per_source_unit` means HKD per CNY and is stored with effective date, retrieval time, source reference, and confirmer. The HKD amount must exactly equal the rounded original CNY minor units multiplied by this rate.

Production automation uses the HKMA daily Open API and selects the latest effective date not later than the Hong Kong upload date. This handles weekends and holidays deterministically. Google Finance may be a visual/manual cross-check, but its feed is not automatically captured or used commercially without approved rights.

### 6.3 Deposits and utilities

#### `deposits` and `deposit_details`

`deposits` represents the continuing deposit obligation/balance context. `deposit_details` is the one-to-one ledger event extension and records whether the document/event is a charge, receipt, refund, forfeiture, or adjustment.

#### `utility_expenses`

Represents a utility bill/obligation for a property and billing period. It is separate from proof that money was paid. A CNY bill stores original CNY, approved rate evidence, canonical HKD, and a readable conversion remark.

#### `utility_payment_details` and `utility_payment_allocations`

The details table is the one-to-one extension of a `utility_payment` ledger row. Allocation rows allow one payment to cover one or more utility expenses without duplicating the common ledger fields.

### 6.4 Payments and reconciliation

#### `payments`

A confirmed movement of money. Payment advice and screenshots do not create this row until human confirmation. It includes direction, reference, payment timestamp, canonical HKD amount, original HKD/CNY amount, approved FX evidence where required, submitter, confirmer, status, and legacy provenance.

#### `payment_allocations`

Assigns part of a confirmed payment to a Rent Charge and optionally the invoice that billed it. Multiple allocations support partial payments and one payment covering several charges. The allocation total cannot exceed the payment; extra money remains unallocated/prepayment instead of being forced onto a charge.

### 6.5 Human issuance and anomaly review

#### `invoice_issuance_reminders`

Links to an expected Rent Charge and optional sequence. It may hold a suggested number, due date, deferral reason, and action history fields. It has no FK that can masquerade as an issued invoice. `completed_invoice_ledger_id` is filled only after human confirmation succeeds.

#### `invoice_anomalies`

One rule result for one invoice, identified by rule code/version/fingerprint. Stores severity, observed data, expected context, first/last detection, reopen time, and current status.

P0 rule families:

- exact/likely duplicate;
- missing sequence number;
- amount outlier or likely decimal/zero typo;
- coverage gap/overlap/invalid span;
- missing required relationship or field;
- ledger/detail/line reconciliation mismatch.

#### `invoice_anomaly_reviews`

Append-only human decisions: resolve, accept exception, mark false positive, or reopen. Reviewer, timestamp, and note remain even if the anomaly later reopens.

### 6.6 Quick Upload and files

#### `upload_batches`

Groups a batch of the same selected P0 type. It records the authenticated submitter and batch status.

#### `quick_upload_submissions`

The staging row shown by the QR-accessible page. Every authenticated uploader may submit all three P0 types. It stores the user-entered common fields, Contract sequence for invoices, original/canonical money, optional extraction suggestions, validation results, idempotency key, and review state. Only `confirmed` submissions can point to a resulting Financial Ledger row, and one submission can confirm only once.

LLM/OCR suggestions stay in JSON suggestion fields and are never authoritative. The user edits and confirms structured fields before ledger creation.

#### `attachments` and `attachment_links`

Stores private-object metadata, SHA-256, MIME type, size, document kind, uploader, scan state, and immutable version links. Explicit links connect a file to a submission, ledger entry, payment, or contract. One link row has exactly one target, so orphaned/ambiguous URL fields are eliminated.

#### `upload_duplicate_reviews`

One detected duplicate candidate and its human decision. Match evidence may come from exact SHA-256 or a business key. The uploader must choose `cancel_upload`, `use_existing_attachment`, `replace_with_new_version`, or `keep_as_distinct`; replacement/distinct decisions require a note. A decision cannot overwrite the prior decision, ledger row, or stored object. Approved replacement creates a new Attachment with `supersedes_attachment_id` and preserves the earlier version.

### 6.7 Audit, migration, and parity evidence

#### `audit_events`

Append-only before/after JSON for important inserts, updates, confirmations, status changes, and review actions. Application clients have read-only admin access; audited mutations are written by trusted triggers/functions.

#### `import_batches` and `legacy_import_rows`

Every source collection export is loaded into staging first. Raw payload and source checksum are retained. Invalid or duplicate rows can be reviewed without weakening canonical constraints.

#### `migration_id_map`

Durable mapping from `(legacy_source, legacy_id)` to a canonical table/UUID. Its unique keys make copy-forward migration idempotent.

#### `reconciliation_runs` and `reconciliation_differences`

Store before/after parity evidence by period, property, company, resident, status, canonical HKD, and original source currency. Every difference is classified as unexplained, approved correction, legacy ambiguity, or expected structural normalization.

## 7. Dashboard calculation contract

The SQL draft exposes `get_rent_dashboard(period_start, period_end, cutoff)` and calculates every rent KPI from one scoped charge set.

| Metric | Exact rule |
| --- | --- |
| `receivable_minor` | Approved `rent_charges` assigned to selected reporting months and approved by cutoff |
| `issued_rent_minor` | Rent-linked `invoice_lines` whose ledger row is confirmed and whose real `issued_at <= cutoff` |
| `issuance_unknown_minor` | Rent-linked legacy invoice lines whose historical issue time is unknown |
| `received_minor` | Confirmed payment allocations dated by cutoff, capped per charge at that charge's receivable amount |
| `outstanding_minor` | `receivable_minor - received_minor` |
| `overallocated_minor` | Allocations above charge amount, surfaced as a data-quality value instead of hidden |

Required invariant:

```text
receivable_minor = received_minor + outstanding_minor
```

`issued_rent_minor` is an independent issuance-progress metric. The dashboard must never set it equal to the whole month's receivable on August 1 merely because current legacy rows now say `is_issued = true`.

Invoice Detail and CSV use the same invoice-line scope. Payment Details uses the same charge/payment-allocation scope. Each dashboard card must open the exact included rows plus exclusion reasons.

## 8. Editable-table design

“Editable database” should mean an audited application table, not unrestricted raw-table editing.

- Use a Supabase-backed admin grid with frozen index/reference/date/type columns.
- Read through `v_financial_ledger_admin` and type-specific detail views.
- Route high-risk edits through database functions that require the expected `version` value.
- Editing an invoice reference reruns uniqueness and anomaly checks in one transaction.
- Editing amount or dates reruns line-balance/date/anomaly checks.
- `submitted_by_user_id`, legacy provenance, audit events, and original confirmation identity are not inline editable.
- No hard-delete button; use void/supersede actions with a required reason.
- CSV export is generated from the same filtered query and includes readable names plus stable IDs.

Supabase Studio/Table Editor should remain a developer/DBA tool. Normal admin users should work in the v2 site so business validation and audit rules cannot be bypassed.

## 9. Migration boundary

1. Freeze and verify the 2026-08-19 Firebase backup as rollback evidence.
2. Audit every legacy collection/field and define adapters.
3. Load raw rows into `legacy_import_rows` in a local/test Supabase project only.
4. Produce duplicate, missing-date, amount, relationship, original-currency, and FX-evidence reports.
5. Copy valid rows into canonical tables and populate `migration_id_map`.
6. Run reconciliation by canonical HKD total/month/property/company/resident/status, with a separate original-currency and FX-evidence breakdown.
7. Run the migration a second time and prove it creates zero extra canonical rows.
8. Rehearse restore/rollback.
9. Ask for explicit approval before any production migration, Firebase write, or deployment.

The first migration is copy-forward. Legacy Firebase remains read-only during verification; there is no routine dual write.

## 10. Decisions required before schema freeze

Resolved on 2026-08-19:

- Invoice Sequence Scope is one Contract; Contract `D10156` owns references `D10156-INV-Z001` onward.
- Canonical P0 currency is HKD; source documents may preserve CNY/RMB with approved conversion evidence.
- Non-admin authenticated uploaders may submit all three P0 types but cannot confirm them or access the admin ledger.
- Duplicate uploads require a human choice and never overwrite existing evidence.
- Supabase/PostgreSQL is canonical; Airtable is not used.

Still open:

1. **Bed-level occupancy:** required now, or optional until later.
2. **Payment allocation:** how prepayments, overpayments, refunds, and credit notes are treated operationally.
3. **Utility evidence:** whether screenshots represent a bill, a payment, or either after human classification.
4. **Retention/privacy:** attachment retention, virus scanning, OCR/LLM provider, processing location, and deletion policy.

## 11. Review status

- Logical model: ready for business review.
- PostgreSQL DDL: draft supplied, not executed against any remote project.
- RLS intent: included, but must receive independent policy tests before use.
- Confirmation/correction RPCs: interface contracts are implied by this schema; implementation belongs to the feature stage after approval.
- Production migration: blocked by design until field audit, parity fixtures, restore rehearsal, and explicit approval are complete.
