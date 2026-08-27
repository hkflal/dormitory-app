# Dormitory Management v2 Product Requirements Document

- Status: Draft for product review
- Date: 2026-08-19
- Development branch: `codex/v2-data-structure`
- Legacy baseline: upstream `main`
- Related documents: `CONTEXT.md`, `docs/v2-data-structure-plan.md`, `docs/v2-database-schema.md`, `docs/v2-supabase-schema.sql`, `docs/v2-supabase-schema-smoke.sql`, `docs/adr/0001-supabase-canonical-database.md`, `docs/backup-2026-08-19.md`

## 1. Product summary

Dormitory Management v2 will replace inconsistent financial calculations and fragmented document handling with one traceable operational system. The release must fix the dashboard first, then refactor the code and clean the database without silently changing approved business results. It will also add invoice-integrity monitoring, an admin Financial Ledger, decision-ready business intelligence, authenticated Quick Upload, and consistent human-readable export across admin data tables.

The central product rule is that a rent charge, an issued invoice, a payment, and a supporting file are different business records. v2 must link them explicitly instead of treating fields on one `invoices` document as interchangeable evidence.

## 2. Problem statement

### 2.1 Dashboard totals are internally inconsistent

The current dashboard has used different definitions for the four rent cards:

- `totalReceivableRent` and `invoicedRent` are both mapped from the same monthly total.
- Dashboard paid/unpaid aggregation has depended on `is_issued === true`.
- Payment Details primarily classifies paid/unpaid from `status === 'paid'`.
- The database has `is_issued`, but historical records do not reliably have `issued_at`.

This produced a verified case where receivable was `$1,122,461.29`, received was `$464,724.38`, and dashboard unpaid was `$248,911.03`. Received plus unpaid was short by `$408,825.88`, while Payment Details showed unpaid of about `$657,737` and balanced to the total.

### 2.2 Code and financial rules are duplicated

Rent allocation, month overlap, caps, payment status, deposit exclusion, and dashboard aggregation are implemented in multiple pages and helpers. The current code also contains hard-coded fallback amounts, hard-coded historical financial data, virtual redistribution, debug scripts, and several invoice-generation paths. A change in one place can therefore make another page disagree.

### 2.3 The database mixes concepts and naming styles

The current code refers to collections including `employees`, `properties`, `invoices`, `contracts`, `contract_documents`, `maintenance`, `history_logs`, `monthly_financial_snapshots`, `financial_snapshots`, `financial_records`, and `financials`; one script also references `financial__records`. Fields use variants such as `rent`/`monthlyRent`, `contract_number`/`contractNumber`/`activeCtr`, and multiple receipt URL names.

The presence, scale, and business meaning of duplicate records still require a formal read-only audit. The PRD must not assume that every similar record is safe to delete.

### 2.4 Operational files are difficult to enter and reconcile

Receipts and contract documents can be uploaded in isolated screens, but there is no common intake flow for payment advice, utility screenshots, deposit invoices, normal invoices, and batches of the same document type. Operators must be able to review extracted fields and matching suggestions before anything becomes a confirmed business record.

### 2.5 Reporting is not decision-ready

The current dashboard emphasizes totals but does not consistently expose cutoff, source scope, aging, property/company drill-down, data quality, or the rows behind each metric. Some pages have one-off CSV exports, but export is not available consistently across all tables or date ranges.

### 2.6 Invoice issuance and integrity are not controlled as one lifecycle

The current system has several automatic invoice-generation paths but no single uniqueness boundary, reminder-only workflow, or durable anomaly review. Duplicate references, missing numbers such as a jump from `D10156-INV-Z004` to `D10156-INV-Z006`, unusual amount changes such as `$3,300` to `$300`, and misaligned coverage dates can pass through without one consistent review queue.

### 2.7 Financial records do not have one admin register

Invoices, deposits, utility-payment documents, receipt URLs, and older `financials`/`financial_records` collections are fragmented. Admin users need one real-time editable register with shared fields, type-specific validation, complete edit history, and a direct link to every invoice-detail and dashboard calculation that relies on it.

## 3. Goals

1. Make the dashboard mathematically consistent and traceable to underlying rows.
2. Establish one canonical rent, invoice, payment, and reporting calculation layer.
3. Refactor without changing behavior outside explicitly approved corrections.
4. Clean naming, types, duplicates, and broken references through a reversible v2 migration.
5. Add useful business intelligence with drill-down and visible data quality.
6. Guarantee invoice reference uniqueness within an approved sequence scope and surface anomalies for human review.
7. Remind users when invoices are due to be issued without creating invoice records automatically.
8. Add an admin-only real-time Financial Ledger for invoices, deposits, and utility payments.
9. Add authenticated Quick Upload with QR access, validation, optional extraction suggestions, and human confirmation.
10. Enable safe, human-readable export and refined index/frozen-column behavior across admin data tables.

## 4. Non-goals for the first v2 release

- Cutting production over from Firebase before the approved migration, parity, and rollback gates pass.
- Automatically correcting ambiguous historical issue dates or payment dates.
- Allowing an LLM or OCR result to write confirmed financial data without human approval.
- Hard-deleting legacy records during the first migration.
- Rebuilding payroll, HR, accounting, or banking systems.
- Treating the P0 Financial Ledger as a double-entry accounting general ledger.
- Deploying, migrating production data, or merging to `main` without a separate release approval.

## 5. Users and core jobs

### Finance operator

- Confirm what was invoiced, received, unpaid, and overdue as of a selected cutoff.
- Generate invoices only after reviewing reminders and validation warnings.
- Edit confirmed invoice, deposit, and utility-payment entries in the Financial Ledger with a visible audit trail.
- Upload payment advice and financial documents, verify extracted fields, and allocate payments.
- Export filtered data for reconciliation or accounting work.

### Operations manager

- Monitor occupancy, expected rent, collection performance, upcoming changes, and property costs.
- Drill from a KPI into the residents, properties, invoices, payments, or data-quality issues that produced it.

### Administrator / data steward

- Review duplicate candidates, unresolved legacy records, imports, and audit history.
- Review invoice anomalies and close a flag only with a human decision and note.
- Run migration rehearsal and reconciliation without writing to production.

### Authenticated uploader

- Open Quick Upload from a QR code, sign in, choose the required common fields, attach a file if available, and submit for confirmation.
- See whether the submission is draft, pending review, confirmed, or rejected without receiving admin ledger access.

## 6. Product principles and invariants

### 6.1 One calculation contract

Every dashboard card, Payment Details total, rent-detail total, drill-down, and CSV export must call the same reporting contract with the same:

- target period;
- cutoff timestamp;
- timezone (`Asia/Hong_Kong`);
- document/charge types;
- property, client company, and resident filters;
- treatment of voided, unknown, legacy, deposit, management-fee, and utility records.

### 6.2 Money and date rules

- Store and calculate money in integer minor units; format decimals only for display.
- P0 canonical amounts are HKD. Rent, invoice lines, payment allocations, dashboard totals, and exports never mix currencies.
- An uploaded source document may contain HKD or CNY (displayed as RMB in the UI). Preserve its original minor-unit amount and currency separately from the converted HKD amount.
- CNY conversion stores the HKD-per-CNY rate, effective date, retrieval time, source reference, and human confirmer. `canonical_hkd_minor = round(original_cny_minor × hkd_per_cny)`.
- The human-readable remarks include the original CNY amount, rate, HKD result, and rate date/source.
- Use the HKMA daily CNY rate as the production automation source, selecting the latest available effective date on or before the Hong Kong upload date. Google Finance may be shown as a manual cross-check only; do not automate or store its feed for commercial use without approved rights.
- Store timestamps in UTC and display dates in `Asia/Hong_Kong`.
- Coverage dates, issue dates, due dates, payment dates, upload dates, and record timestamps are separate fields.
- Missing historical timestamps remain unknown. They are never inferred from a current boolean flag.

### 6.3 Required rent invariants

For the same scope, month, and cutoff:

`receivable_rent = received_rent + outstanding_rent`

`receivable_rent = issued_rent + not_issued_rent + issuance_unknown_legacy_rent`

When `issuance_unknown_legacy_rent` is zero for a fully timestamped scope, this reduces to:

`receivable_rent = issued_rent + not_issued_rent`

`issued_rent = issued_paid_rent + issued_unpaid_rent`

Unallocated prepayments, overpayments, deposits, management fees, utilities, and voided documents must be displayed separately and must not be forced into these rent equations.

### 6.4 Historical issuance

- A rent amount is issued as of a cutoff only when a confirmed `issued_at <= cutoff` exists.
- `is_issued` may be retained as a legacy source field but is not valid historical timing evidence.
- A legacy record without `issued_at` is reported as `issuance_unknown`, with the affected amount visible in a data-quality panel.
- No migration script may invent historical `issued_at` values.

### 6.5 Traceability

Every v2 record created from legacy data must retain its legacy collection and document ID. Every merge, import, confirmation, status transition, allocation, and correction must create an audit event with actor, timestamp, before/after values, and reason.

### 6.6 Human invoice issuance and uniqueness

- A reminder is not an invoice and cannot change invoice counts or issued amounts.
- Only an explicit human confirmation may create a confirmed invoice record.
- Invoice references are unique within an approved Invoice Sequence Scope and are reserved atomically at confirmation time.
- Each Contract owns exactly one Invoice Sequence Scope. Contract references use `D` plus five digits, and invoice references use `{contract_number}-INV-Z{three_digits}`, for example `D10156-INV-Z001`.
- A number suggestion may assist the user but cannot save, issue, or reserve an invoice automatically.

### 6.7 Financial Ledger boundaries

- The P0 Financial Ledger contains only confirmed `invoice`, `deposit`, and `utility_payment` entries.
- Payments and Payment Allocations remain separate records; the ledger cannot infer that an invoice was paid.
- The UI label `By whom` means the authenticated user who submitted/uploaded the record. It is auto-filled from Auth, immutable, and separate from confirmer and later editor identities.
- Unconfirmed Quick Upload data is a submission, not a ledger entry.

### 6.8 Anomaly flags are review evidence

- An anomaly is a signal for review, not an automatic declaration that an invoice is wrong.
- The system may flag or reopen an anomaly automatically, but it cannot correct invoice data automatically.
- Human unflagging changes the anomaly status and records reviewer, time, and note; it never deletes the detection history.

## 7. Functional requirements

### FR-1 — Correct dashboard rent KPIs

The primary rent cards must show:

1. Receivable rent for the selected period.
2. Issued rent as of the selected cutoff.
3. Received rent allocated to that period as of the cutoff.
4. Outstanding rent, calculated as receivable minus received.

The dashboard must also show, either below the cards or in drill-down:

- not-issued rent;
- issued-but-unpaid rent;
- issuance-unknown legacy amount;
- collection rate;
- invoice issuance rate;
- selected period, cutoff, timezone, and last refresh time.

Clicking any KPI must open the exact contributing rows and an explanation of the formula. The row total must match the card to the cent.

Acceptance criteria:

- Received plus outstanding equals receivable with a zero-cent difference.
- Issued plus not-issued plus `issuance_unknown` equals receivable with a zero-cent difference. For a fully timestamped scope, `issuance_unknown` must be zero.
- On the first day of a month, the issued card does not automatically show the whole month's receivable.
- Deposits and non-rent items do not enter rent cards.
- Dashboard, Payment Details, rent details, drill-down, and CSV produce the same totals for the same query contract.
- Invoice Detail and its matching Financial Ledger entry have the same normalized reference, type, amount, currency, entry/issue dates, status, and source links.
- The sum of Invoice Detail rows inside the selected dashboard query equals the dashboard issued amount to the cent; any excluded row has a visible exclusion reason.
- Every financial dashboard metric has a named detail source and drill-down whose included row total equals the metric to the cent. Deposit and utility metrics reconcile to their own ledger types rather than being mixed into invoice rent totals.
- Known legacy uncertainty is visible; the interface never replaces it with a misleading zero or full-issued value.

### FR-2 — Refactor and codebase cleanup

Create clear module boundaries:

- domain rules for money, dates, statuses, and invariants;
- canonical repositories plus legacy Firestore read adapters;
- rent ledger and reporting services;
- document intake and matching services;
- CSV export service;
- UI components that receive computed results rather than reimplementing calculations;
- migration and audit tools isolated from runtime application code.

The refactor must remove or consolidate:

- duplicated monthly rent allocation and deposit-detection logic;
- hard-coded financial totals and fallback rents in production calculations;
- obsolete debug pages, scripts, and console logging after usage is proven absent;
- multiple field aliases at the domain boundary;
- automatic invoice-record generation code paths;
- one-off CSV implementations that bypass the canonical export service.

Stage 2 parity gate:

- Capture a baseline from the approved legacy fixture before refactoring.
- Run legacy and refactored calculations over every available historical period in the fixture.
- Money outputs must match at zero-cent tolerance except for the separately approved dashboard correction.
- Dates, statuses, filters, row membership, and exports must have no unexplained differences.
- Every difference must appear in a machine-readable reconciliation report with `expected`, `unexpected`, or `legacy_data_unknown` classification.
- Do not delete a legacy implementation until its replacement has characterization tests and the reconciliation report has no unexpected differences.

### FR-3 — Database cleanup and v2 domain model

#### 7.3.1 Read-only discovery report

Before freezing the final physical Supabase/PostgreSQL schema, produce a read-only inventory of the legacy Firestore data containing:

- collection and document counts;
- every field name, observed type, null/missing rate, and example-safe value shape;
- aliases and inconsistent casing/naming;
- exact duplicate candidates by content hash;
- business duplicate candidates by documented keys;
- orphaned references and conflicting IDs;
- impossible or inconsistent date ranges, statuses, currencies, and amounts;
- file URLs without metadata and metadata without a retrievable file;
- usage map showing which runtime pages, functions, scripts, and exports read or write each field.

#### 7.3.2 Candidate logical entities

The v2 model must support these logical entities. The proposed physical design is now documented as a Supabase/PostgreSQL schema, but the platform decision remains subject to review and the legacy field audit.

- Resident
- Client Company
- Property
- Accommodation Space / Bed, where the business needs bed-level capacity
- Occupancy
- Rent Charge
- Invoice and Invoice Line
- Deposit
- Utility Expense
- Payment
- Payment Allocation
- Payment Advice
- Financial Ledger Entry
- Invoice Sequence Scope
- Invoice Issuance Reminder
- Invoice Anomaly
- Quick Upload Submission
- Attachment
- Import Batch
- Audit Event
- Reporting Snapshot, only when derived snapshots are demonstrably needed

This model must support dashboard BI, upload intake, payment matching, CSV export, legacy traceability, and future correction workflows without reintroducing overloaded `invoices` records.

The proposed P0 physical source is one `financial_ledger` table for confirmed invoice/deposit/utility-payment entries, with one-to-one type-specific detail tables. Invoice Detail is a view of the invoice entry plus its type-specific fields, not a second independently editable amount/reference/date record. A migration compatibility adapter may read legacy `invoices` and financial collections, but v2 must not dual-write canonical financial values to both legacy and v2 stores.

#### 7.3.3 Naming and type rules

- Use one naming convention for stored fields and API payloads.
- Use canonical IDs for references; names are display values, never foreign keys.
- Replace field aliases through adapters during transition, not by accepting new aliases.
- Use explicit enums for charge/document/payment/status types.
- Use integer minor units for money and explicit currencies.
- Use explicit `coverage_start`, `coverage_end`, `issued_at`, `due_at`, `paid_at`, `created_at`, and `updated_at` semantics.
- Preserve `legacy_source`, `legacy_id`, and `migration_version` on migrated records.

#### 7.3.4 Duplicate handling

- Exact duplicate, likely business duplicate, and legitimate repeated transaction are separate classifications.
- Duplicate detection may suggest a canonical survivor but cannot delete or merge automatically.
- Every approved merge produces a durable old-ID-to-new-ID map and rewrites all links in the test migration.
- Initial production migration must soft-supersede duplicates. Hard deletion requires a later, separately approved retention plan.
- Upload deduplication must use both file SHA-256 and business keys such as invoice number, payment reference, amount, currency, and date.

Stage 3 reconciliation gate:

- Migration runs first against a local/test Supabase project using a copy of the verified Firebase export; Stage 1 legacy behavior tests may still use the Firebase Emulator.
- The migration is deterministic and idempotent: a second run produces no extra records or changes.
- Physical document counts may change because of normalization or deduplication, but the canonical business row set, money totals, date coverage, and relationships must remain equivalent.
- Compare legacy and v2 by overall HKD total, original currency, month, property, client company, resident, charge type, invoice status, and payment status.
- Compare all dashboard KPIs and all CSV exports before and after.
- Any intentional correction must be listed row by row, approved, and excluded from the parity expectation only after approval.
- No production migration runs until backup restore has been rehearsed and the user approves the migration and rollback plan.

### FR-4 — Business intelligence dashboard

The dashboard must support global filters for:

- date span and comparison period;
- cutoff date/time;
- property;
- client company;
- resident;
- charge/document type;
- invoice/payment status;
- original source currency (`HKD` or `CNY`); canonical dashboard totals remain HKD.

P0 insights for v2 release:

- receivable, issued, received, outstanding, not-issued, and issued-unpaid rent;
- collection rate and invoice issuance rate;
- overdue aging buckets: current, 1–30, 31–60, 61–90, and 90+ days;
- outstanding amounts by property, client company, and resident;
- occupancy, available capacity, approved upcoming arrivals, and upcoming departures;
- rent income versus property cost, with incomplete expense coverage clearly labelled;
- utility expense trend by property and utility type;
- deposit amounts held, due, returned, and unresolved;
- data-quality indicators: duplicate candidates, orphaned links, missing issue/payment dates, unallocated payments, and unmatched files.
- invoice-integrity indicators: open anomalies by severity/rule, missing sequence numbers, unresolved amount/date warnings, and reminders due for human issuance.

P1 insights after P0 accuracy is accepted:

- month-over-month and year-over-year trends;
- collection cohort by due month;
- expected cash in the next 7, 14, and 30 days;
- property contribution and cost-per-occupied-bed;
- configurable saved views and scheduled report delivery.

BI requirements:

- Every chart and card has a written metric definition and visible source scope.
- Every metric supports drill-down to contributing records.
- Comparisons use the same cutoff semantics on both periods.
- Incomplete or unknown data is shown as a quality warning, not silently treated as zero.
- Dashboard numbers and exported data reconcile to the same canonical reporting service.
- Dashboard invoice totals reconcile against both Invoice Detail and confirmed Financial Ledger invoice entries with zero unexplained difference.

### FR-5 — Authenticated Quick Upload and QR access

Add a mobile-friendly `Quick Upload` page in the main navigation and expose a QR code that opens the same route. The QR code contains only the route and optional harmless UI defaults; it contains no authentication token, user identifier, financial reference, or privileged data.

P0 Financial Ledger types are exactly:

- `invoice`;
- `deposit`;
- `utility_payment` (UI may display “Utility payment”; do not store the ambiguous abbreviation `Utpayment`).

Payment advice, receipt, and other files may still be attached to an existing invoice/payment workflow, but they do not create a fourth Financial Ledger type in P0.

#### 7.5.1 Common entry form

The user chooses or confirms:

- `reference_number`;
- `date`, stored as canonical `entry_date`;
- `type`: `invoice`, `deposit`, or `utility_payment`;
- `amount`, stored as integer minor units;
- canonical HKD amount;
- original amount and currency (`HKD` or `CNY`, with CNY displayed as RMB);
- for CNY: approved HKD-per-CNY rate evidence and a generated readable conversion remark;
- `remarks`;
- optional file/camera attachment.

The form displays `by_who` as a read-only Auth-derived field stored as `submitted_by_user_id`, together with a readable display-name/email snapshot and submission time. It cannot be typed or changed by the uploader.

Type-specific fields appear after type selection. Invoice requires a Contract, its one-to-one sequence scope, a matching reference such as `D10156-INV-Z001`, coverage dates, issue/due dates, and relevant resident/company/property links. Deposit and utility-payment fields follow the definitions in `docs/v2-data-structure-plan.md`.

#### 7.5.2 Auth and confirmation workflow

1. User opens Quick Upload directly or through the QR code.
2. If unauthenticated, the configured v2 Auth flow runs first and then returns the user to Quick Upload. The proposed Supabase implementation uses Supabase Auth.
3. User enters the common fields manually or uploads/captures a file.
4. Deterministic parsing/OCR may prefill suggestions; an optional free/local or free-tier LLM may suggest mappings.
5. The page validates required fields, amount/date format, file hash, reference uniqueness, likely duplicates, and invoice anomaly rules.
6. If an exact file hash or likely business duplicate is found, the uploader must choose: cancel, use the existing attachment, request a new attachment version, or confirm it is a distinct record. No option overwrites or deletes existing evidence.
7. User reviews the exact ledger row, conversion evidence, duplicate decision, and attachment links that would be created.
8. Any authenticated non-admin uploader may submit all three P0 types as `pending_review`; no Financial Ledger row is created yet.
9. An admin/finance confirmer reviews and explicitly confirms or rejects the submission. An admin's own submission still requires a final confirmation step.
10. Confirmation transactionally creates one Financial Ledger entry, attachment/audit links, enforces the invoice sequence/reference unique key, and creates any non-blocking anomaly flags.
11. The submission records the resulting ledger ID and cannot be confirmed a second time.

The page also supports a same-type batch of at least 20 files. Shared values may be applied across selected rows, but every row keeps independent validation, confirmation, success/failure, and idempotency state.

#### 7.5.3 LLM safety and fallback

- LLM output is a suggestion, never a confirmed value.
- The UI shows the source text/region behind a suggestion where possible.
- Low-confidence or conflicting values remain blank or visibly unresolved; the system does not guess.
- No LLM may create, issue, edit, unflag, or confirm a Financial Ledger entry or invoice autonomously.
- The provider is replaceable and can be disabled. The manual form and deterministic validation must work without an LLM.
- Sending files or extracted personal/financial data to a remote provider requires approved privacy configuration and visible operator notice.
- Temporary processing files have a documented expiry and purge process.

Acceptance criteria:

- Scanning the QR code reaches Quick Upload, requires Auth, and returns to the intended page after login.
- Inspecting the QR payload reveals no credential, user data, reference number, or privileged query parameter.
- A non-admin submission cannot directly create or edit a Financial Ledger entry.
- A non-admin uploader can submit `invoice`, `deposit`, and `utility_payment`, but each remains pending until an authorized human confirms it.
- Confirming one valid submission creates exactly one ledger entry and one auditable link back to the submission.
- Cancelling or rejecting before confirmation creates no permanent Financial Ledger entry.
- The invoice type cannot confirm a duplicate sequence-scope/reference key.
- A pending invoice upload must match its Contract format, for example Contract `D10156` permits `D10156-INV-Z001` but rejects `D99999-INV-Z001`.
- A CNY source keeps its original amount and approved rate evidence; an incorrect HKD calculation is rejected.
- A duplicate prompt cannot silently replace a ledger row or file. Choosing replacement creates a new attachment version and preserves the prior file.
- A 20-file same-type batch can be reviewed without re-entering approved shared fields.
- Retrying a confirmed submission or batch is idempotent and creates no duplicate financial record.

### FR-6 — Eliminate automatic invoice creation

- Disable and remove scheduled invoice and scheduled management-fee record generation from the v2 runtime.
- Remove scripts, UI filters, renewal tags, and hidden code paths whose purpose is automatic invoice-record creation after their legacy use is documented.
- Preserve historical auto-generated records and label their origin as legacy automation; do not delete them.
- Generate reminder tasks from approved rent charges/contract schedules without creating, reserving, or counting an invoice.
- Show reminders due soon, due today, and overdue, with expected sequence scope, suggested next number, resident/company/contract context, expected amount, and expected coverage period.
- Selecting `Generate invoice` opens a prefilled review form. The user may edit it, and no invoice exists until final confirmation succeeds.
- Every new invoice record requires explicit user review and confirmation.
- The system may suggest the next invoice number inside the review form, but it cannot save, issue, or reserve the invoice automatically.
- Generating a PDF/DOCX from an already confirmed invoice is a separate action and must be user-initiated in v2.
- Deployment verification must prove that no active scheduler or document-create trigger can create a new invoice record.

Acceptance criteria:

- Creating or recalculating reminders changes neither confirmed invoice count nor dashboard issued amount.
- Reminder-to-invoice conversion always requires a human confirmation event with actor and timestamp.
- Two admins confirming the same suggested invoice reference concurrently result in at most one confirmed invoice.
- A dismissed or deferred reminder records actor, time, reason, and next review date without creating an invoice.

### FR-7 — Admin data-table UX and human-readable export

Every shipped admin data table and admin dashboard drill-down must offer a consistent readable table and `Download CSV`. Export is admin-only unless a later role matrix explicitly grants it.

Table behavior:

- display a stable 1-based row index for the current sort/filter result;
- freeze the row index and primary business column, normally reference number or name, while horizontally scrolling;
- keep the header row sticky while vertically scrolling;
- allow column visibility, order, width, and density controls;
- preserve sort/filter/date-span state when opening a row and returning;
- use human-readable labels for linked IDs while keeping canonical IDs available in detail/export;
- clearly distinguish inline editable, read-only, computed, flagged, and stale/conflicted cells.

Required controls:

- selected date span with inclusive start/end;
- explicit date dimension where a table has several dates, such as issue, due, payment, coverage, or upload date;
- current filtered rows versus all accessible rows in the selected span;
- selected columns versus the standard full export;
- current sort order and human-readable linked labels;
- visible row count before download.

CSV contract:

- UTF-8 with BOM for reliable Chinese display in Excel.
- RFC-compatible quoting and escaping.
- Formula-injection protection for cells beginning with `=`, `+`, `-`, or `@`.
- Stable, documented canonical headers with a schema version.
- Raw canonical HKD amount, original amount/currency, FX rate/effective date/source where applicable; no currency symbols inside numeric cells.
- ISO 8601 dates/timestamps and the export timezone.
- Canonical IDs and legacy IDs where users need reconciliation.
- File name includes table, date span, and export timestamp.
- Export obeys the same authorization and filters as the screen.

P0 tables include the Financial Ledger, invoice reminders, invoice anomalies, Quick Upload submissions, residents, client companies, properties, occupancies, charges, invoices, deposits, utility expenses, payments, payment allocations, payment advice, attachments, maintenance, import batches, audit/history, data-quality queues, and dashboard drill-downs that exist in the shipped v2 admin UI.

Acceptance criteria:

- Exported row counts and totals match the visible query contract.
- Export row index and order match the current filtered/sorted table snapshot.
- A round-trip parser can read every generated CSV without column shifts or formula execution.
- Empty results produce a valid header-only CSV and a clear UI message.
- Large exports do not freeze the browser and provide progress or asynchronous completion when necessary.
- A non-admin cannot invoke the export endpoint or access another user's generated export by URL.

Optional P1 export: XLSX with frozen header/index/primary-key columns and readable widths. CSV remains the canonical machine-readable export.

### FR-8 — Invoice uniqueness, reminders, and anomaly review

#### 7.8.1 Unique invoice confirmation

- Every Contract owns exactly one Invoice Sequence Scope. Contract number must match `^D[0-9]{5}$`.
- A reference in that scope must match `^{contract_number}-INV-Z[0-9]{3}$`; for example Contract `D10156` uses `D10156-INV-Z001`, `D10156-INV-Z002`, and so on.
- A confirmed invoice is unique by `(sequence_scope, normalized_reference_number)`.
- Reserve the uniqueness key in the same transaction that creates the confirmed Financial Ledger invoice entry.
- Normalization handles only approved case, whitespace, and separator rules and always preserves the original reference for display.
- Editing an issued invoice reference uses a dedicated audited correction action that atomically checks the permanent sequence/reference unique key and reruns anomaly checks. A previously used number remains reserved by its void/superseded row.
- Direct deletion is unavailable; an incorrect invoice becomes `void` or `superseded` with a reason and replacement link where applicable.

#### 7.8.2 P0 anomaly rules

Flag an invoice when any of these conditions is detected:

- duplicate normalized reference within the same sequence scope;
- likely business duplicate based on party, amount, date, coverage period, and linked contract/resident;
- unexplained sequence gap, such as `D10156-INV-Z004` followed by `D10156-INV-Z006` with no voided, reserved, or documented `D10156-INV-Z005`;
- amount outlier against contract/rent-charge expectation or recent comparable invoices, including a likely typo such as `$3,300` becoming `$300`;
- coverage period gap, overlap, invalid order, unexpected duration, or misalignment with the charge/contract schedule;
- missing reference, date, submitted-by identity, amount, currency, sequence scope, or required relationship;
- Financial Ledger and Invoice Detail disagreement in reference, amount, currency, dates, status, or links.

Thresholds and sequence parsing are rule-versioned and configurable. A flag never edits the invoice automatically.

#### 7.8.3 Human review workflow

- Each invoice shows an aggregate flag indicator and every individual reason.
- Admin can resolve, accept as an exception, or mark false positive; a review note is required.
- Reviewer, review time, rule version, observed/expected context, and decision remain in history.
- If the invoice changes and the rule becomes true again, the anomaly reopens or a new rule result is recorded.
- Sequence gaps can be resolved by linking a voided/reserved invoice or entering an approved explanation; the missing number is never generated automatically.

Acceptance criteria:

- Concurrent attempts to confirm the same uniqueness key leave one confirmed invoice and one actionable conflict.
- The fixtures `D10156-INV-Z004 → D10156-INV-Z006`, `$3,300 → $300`, overlapping coverage, missing mandatory field, and exact duplicate each produce the expected separate flag.
- Resolving one flag does not hide other open anomalies on the same invoice.
- Unflagging without an authenticated reviewer and non-empty note is rejected.
- Closed anomaly history remains exportable and auditable.

### FR-9 — Admin Financial Ledger

Add an admin-only `Financial Ledger` page backed by the canonical P0 register described in `docs/v2-data-structure-plan.md`.

P0 types:

- `invoice`;
- `deposit`;
- `utility_payment`.

Required common columns:

- row index;
- `reference_number`;
- `date` (`entry_date` internally);
- `by_who` (`submitted_by_user_id` plus readable Auth label internally; read-only);
- `type`;
- canonical HKD `amount`;
- original HKD/CNY amount and approved FX evidence where applicable;
- `remarks`;
- anomaly/status indicator;
- attachment indicator;
- last updated time/user;
- actions.

Page behavior:

- real-time updates for authorized admins;
- sticky header plus frozen index and reference columns;
- filter by date span, reference, uploaded/submitted user, type, amount range, status, anomaly, source, and linked property/company/resident;
- inline edit for approved fields with validation, optimistic concurrency/version checks, and an explicit save state;
- type/reference/amount/date corrections rerun uniqueness and anomaly rules;
- every successful edit writes before/after audit history and immediately updates dependent canonical views;
- version conflict blocks overwrite and shows the newer row for comparison;
- no hard-delete action in P0; use `void` or `superseded` with reason;
- opening an invoice row reaches Invoice Detail, and Invoice Detail links back to the exact ledger row.

Synchronization rules:

- A confirmed invoice, deposit, or utility-payment Quick Upload creates exactly one Financial Ledger entry.
- Invoice Detail reads the same canonical entry and type-specific details; it is not a second independently editable source of amount/reference/date truth.
- Payment and Payment Allocation remain separate and are joined for received/outstanding dashboard metrics.
- Dashboard, Invoice Detail, Financial Ledger, and exports use the same canonical query contract and expose exclusion reasons.

Acceptance criteria:

- PostgreSQL RLS and server-side authorization both reject non-admin ledger reads, edits, and exports. If Firebase remains in any transitional path, its Rules must enforce the equivalent boundary.
- Editing a common field updates the table and Invoice Detail consistently after save, with one audit event.
- A stale editor cannot overwrite a newer version.
- For any selected period/cutoff, ledger invoice totals, Invoice Detail totals, and dashboard issued totals reconcile to zero unexplained difference.
- Deposit and utility-payment entries remain outside rent issued/received KPIs unless an explicitly documented metric includes them.

## 8. Data and migration safety

### 8.1 Baseline evidence

- Keep upstream `main` and the original Firebase data as legacy references.
- Use the verified 2026-08-19 Firestore backup as the initial read-only snapshot.
- Raw production JSON remains outside Git.
- Build anonymized or synthetic fixtures for committed automated tests.

### 8.2 Before/after verification matrix

For every refactor or migration candidate, compare:

| Dimension | Required comparison |
| --- | --- |
| Money | Exact integer minor-unit totals; zero unexplained difference |
| Rows | Canonical row membership, added/merged/superseded mapping |
| Links | Resident, company, property, occupancy, invoice, payment, and file references |
| Dates | Coverage, issue, due, payment, and cutoff behavior |
| Status | Valid transition and before/after classification |
| Dashboard | Every card, chart, aging bucket, and drill-down |
| Invoice integrity | Sequence scope, unique reference, reminders, anomaly status/history |
| FX conversion | Original CNY, approved rate evidence, rounded HKD result, source date/reference |
| Financial Ledger | Common fields, type details, version, audit actor, Invoice Detail parity |
| CSV | Headers, rows, totals, filters, escaping, and date span |
| Files | Attachment count, hash, metadata, retrievability, and business link |
| Unknowns | Same or smaller reviewed queue; never silently discarded |

### 8.3 Release protection

- Development and tests use the Firebase Emulator for legacy characterization and a local/separate Supabase project for the proposed canonical schema.
- Production reads used for diagnosis or shadow comparison must not trigger page-side writes.
- Production migration requires a new backup, restore rehearsal, dry-run report, rollback plan, and explicit approval.
- Migration is copy-forward and reversible during the acceptance window; legacy source records remain available.
- Keep a machine-readable migration manifest and checksum for every run.

## 9. Delivery plan and gates

### Stage 0 — Baseline and test harness

Deliverables:

- data inventory and field-usage map;
- anonymized/synthetic representative fixture;
- characterization tests for legacy calculations and exports;
- invoice numbering/sequence-scope audit and anomaly-rule fixture set;
- baseline reconciliation report format;
- Firebase Emulator plus local/separate Supabase test-project setup.

Exit gate: baseline can be reproduced without writing to production.

### Stage 1 — Dashboard correction and automation stop

Deliverables:

- canonical rent KPI service;
- corrected dashboard, Payment Details, and rent-detail integration;
- visible cutoff and legacy-unknown amounts;
- automatic invoice-record generation disabled in v2;
- reminder-only invoice issuance flow with no invoice write before human confirmation;
- KPI drill-down and focused tests.

Exit gate: all rent invariants pass and all non-approved dashboard behavior remains unchanged.

### Stage 2 — Refactor with strict parity

Deliverables:

- repository/domain/reporting boundaries;
- duplicated calculations and one-off exports consolidated;
- dead-code candidate report;
- legacy-versus-refactor reconciliation for all fixture periods.

Exit gate: zero unexpected differences; money difference is zero cents. No legacy code is removed before this gate.

### Stage 3 — Database cleanup and v2 migration rehearsal

Deliverables:

- approved canonical field and entity mapping;
- approved Invoice Sequence Scope and reference-normalization rules;
- proposed `financial_ledger`, invoice unique-index, reminder, anomaly, submission, attachment, and audit schemas;
- duplicate/orphan/data-quality review queues;
- deterministic, idempotent migration scripts;
- before/after reconciliation by all required dimensions;
- tested rollback and restore instructions.

Exit gate: all differences are explained and approved, second migration run is a no-op, and no production data has been changed.

### Stage 4 — Financial Ledger, anomaly review, and Quick Upload

Deliverables:

- admin-only real-time Financial Ledger with versioned inline edits;
- unique invoice confirmation and human anomaly review;
- authenticated QR Quick Upload and same-type batch upload;
- deterministic extraction and optional LLM suggestions;
- confirmation forms and matching;
- attachment/import/audit records;
- duplicate prevention and failure recovery.

Exit gate: ledger/Invoice Detail parity, invoice uniqueness, anomaly lifecycle, batch, QR/Auth, privacy, authorization, idempotency, and no-confirmation/no-ledger-write tests pass.

### Stage 5 — BI and admin table export

Deliverables:

- P0 dashboard insights and drill-downs;
- data-quality dashboard;
- refined admin table index/frozen columns and CSV export service on every shipped admin table;
- export reconciliation and security tests.

Exit gate: every metric and export reconciles to the canonical service and exposes its filter/cutoff scope.

### Stage 6 — Production acceptance and cutover

Deliverables:

- fresh production backup;
- final migration dry run and signed reconciliation report;
- shadow-read comparison covering all available historical periods and at least one month-end cutoff;
- minimal production smoke test;
- rollback decision point and operator handover.

Exit gate: explicit user approval. Only then may v2 be merged or deployed.

## 10. Non-functional requirements

### Security and privacy

- Enforce role-based access for financial data, file previews, exports, corrections, and migrations.
- Require server-side admin authorization for Financial Ledger and exports; hiding controls in the UI is not sufficient.
- QR codes never contain credentials, privileged data, or an authorization bypass.
- Private Storage policies, PostgreSQL RLS, and server-side authorization must prevent cross-user or unauthenticated access; transitional Firebase paths require equivalent Rules.
- Never expose service-account credentials in the client or repository.
- Log sensitive exports and financial mutations without logging document contents or secrets.

### Reliability and auditability

- All mutation commands are idempotent or carry an idempotency key.
- Financial writes use transactions or equivalent atomic operations where relationships must stay consistent.
- Invoice confirmation transactionally reserves the unique reference key and creates the ledger entry.
- Inline ledger edits use optimistic concurrency and cannot silently overwrite a newer version.
- Failed batch items can be retried without duplicating successful items.
- Derived snapshots are reproducible from canonical records and include calculation version and cutoff.

### Performance

- Current-month dashboard target: usable data within 3 seconds on the current dataset under normal network conditions.
- Filters and drill-downs must avoid downloading entire unrelated collections to the browser.
- Export and upload progress must remain visible for operations longer than one second.

### Accessibility and usability

- Financial status is never communicated by colour alone.
- Forms and upload review are keyboard accessible.
- Destructive or irreversible actions require explicit wording, affected-row count, and confirmation.

## 11. Test strategy

Required automated suites:

- unit tests for money, date overlap, cutoff, status transitions, allocation, and KPI invariants;
- property-based tests generating rent/payment combinations and asserting invariants;
- characterization tests for legacy outputs;
- contract tests for canonical repositories, legacy Firestore adapters, and CSV schema;
- invoice uniqueness, concurrent confirmation, sequence-gap, amount-outlier, date-alignment, anomaly resolve/reopen, and reminder-only tests;
- Financial Ledger authorization, inline edit, version conflict, audit, and Invoice Detail reconciliation tests;
- migration dry-run, idempotency, duplicate, orphan, and rollback tests;
- Quick Upload QR/Auth return, role gating, parsing, batch, file hash, confirmation, cancellation, and retry tests;
- authorization tests for dashboard rows, files, exports, and admin workflows;
- end-to-end tests for dashboard drill-down, confirmed upload, payment allocation, and CSV download.

Required manual acceptance:

- Finance operator validates a representative month against source documents.
- Operations manager validates occupancy and property/company drill-downs.
- Data steward reviews duplicate, unresolved legacy issuance, and orphan queues.
- User confirms the expected-difference report before any production migration.

## 12. Product success measures

- Zero unexplained dashboard reconciliation difference.
- Zero automatically created invoice records in v2.
- Zero duplicate confirmed invoice reference within an approved sequence scope.
- 100% of open invoice anomalies have a visible reason and every closed flag has reviewer/time/note history.
- 100% of shipped admin tables use the refined readable table pattern and offer date-aware CSV where a meaningful date exists.
- Financial Ledger, Invoice Detail, and dashboard issued totals have zero unexplained difference for the same query.
- At least 95% of supported upload files reach a reviewable form without manual re-entry of every field; correctness is measured only after human confirmation.
- No duplicate financial record from retrying the same confirmed upload batch.
- Every production migration difference is classified and approved.
- Reduced unresolved data-quality count over time without deleting unknown legacy evidence.

## 13. Risks and mitigations

| Risk | Mitigation |
| --- | --- |
| Legacy `is_issued` lacks history | Keep `issuance_unknown`; do not invent `issued_at`; activate timestamp capture going forward |
| Duplicate cleanup changes totals | Soft-supersede first; preserve mapping; reconcile every financial dimension |
| Refactor hides behavior changes | Characterization tests, dual-run calculations, zero-cent parity gate |
| LLM extracts wrong values | Suggestion only, source evidence, confidence, deterministic checks, human confirmation |
| Uploaded file duplicated or linked wrongly | SHA-256 plus business-key checks, final change preview, idempotency key |
| CSV leaks sensitive data | Reuse screen authorization, log exports, restrict columns by role |
| Stopping automation misses expected invoices | Surface upcoming uninvoiced charges and reminders without creating invoice records |
| Two admins confirm the same invoice number | Transactional sequence-scope/reference unique index; one succeeds, one gets a conflict |
| Sequence gap is legitimate | Flag for review; resolve by linking void/reserved evidence or recording an approved explanation |
| Amount anomaly threshold produces noise | Versioned configurable rules, severity, expected context, and human false-positive decision |
| Real-time inline edits overwrite each other | Version field and optimistic concurrency with comparison UI |
| QR link is forwarded | QR contains only a route; Auth and role checks still apply to every read/write |
| Hard-coded legacy reports disagree | Remove only after canonical service reproduces or explicitly corrects them |

## 14. Assumptions and decisions requiring confirmation

The draft currently assumes:

- “Eliminate auto-gen invoice” means no background or scheduled creation of invoice records. A user may still request a number suggestion and manually generate a PDF/DOCX after confirming the invoice.
- Invoice reminders are allowed to be generated automatically because they are tasks only and cannot reserve or create an invoice.
- The P0 Financial Ledger is a canonical admin register for `invoice`, `deposit`, and `utility_payment`, not a complete accounting general ledger.
- The UI field `by_who` means the logged-in uploader/submitter and is stored as immutable `submitted_by_user_id` plus a readable label snapshot. Confirmer and later editor identities are stored separately.
- Payment Advice remains supporting evidence and does not become a fourth Financial Ledger type in P0.
- `Resident` becomes the v2 canonical housing term; legacy `employees` remains an adapter/source name.
- Payment advice is evidence pending confirmation, not proof that a payment should immediately be marked paid.
- A remote LLM is optional and disabled unless privacy and provider configuration are approved.
- The first migration is copy-forward and preserves legacy records instead of renaming collections in place.
- Supabase/PostgreSQL is the approved v2 canonical store because invoice uniqueness, relationships, RLS, conversion evidence, and reconciliation can be enforced transactionally. Airtable is not part of v2.
- Any authenticated uploader may submit all three P0 Financial Ledger types, but cannot confirm them or read the admin ledger.
- Canonical P0 money is HKD. CNY/RMB source documents preserve original amount and approved conversion evidence.
- Duplicate upload choices never overwrite existing records or objects; attachment replacement creates a new immutable version.

Before Stage 3 schema freeze, confirm:

- whether bed-level assignments are required or property-level occupancy is sufficient;
- roles allowed to confirm payments, resolve duplicate candidates, export financial data, and approve migrations;
- handling of overpayments, prepayments, refunds, and credit notes;
- file retention period and permitted LLM/OCR processing location;
- whether utility screenshots represent bills, payment evidence, or both in current operations;
- the final priority order of P1 business-intelligence metrics.

## 15. Definition of v2 done

v2 is done only when:

- the dashboard invariants hold for every tested period and cutoff;
- all shipped pages and exports use the canonical reporting contract;
- refactor parity and migration reconciliation have zero unexplained differences;
- automatic invoice creation is absent from deployed code and active Firebase schedulers/triggers;
- reminders can prompt but cannot create/reserve invoices, and concurrent invoice confirmation cannot create a duplicate reference;
- every open invoice anomaly is visible and every unflag action remains auditable;
- the admin Financial Ledger is the common source for invoice/deposit/utility-payment fields and reconciles with Invoice Detail/dashboard;
- database cleanup is reversible, traceable, and approved;
- QR Quick Upload requires Auth, batch/single submissions require human confirmation, and retries cannot create duplicates;
- every shipped admin table has refined index/frozen-column behavior and compliant CSV export;
- production backup, restore rehearsal, smoke test, rollback plan, and user approval are complete;
- no unresolved critical security, data-integrity, or reconciliation defect remains.
