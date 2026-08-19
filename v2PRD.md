# Dormitory Management v2 Product Requirements Document

- Status: Draft for product review
- Date: 2026-08-19
- Development branch: `codex/v2-data-structure`
- Legacy baseline: upstream `main`
- Related documents: `CONTEXT.md`, `docs/v2-data-structure-plan.md`, `docs/backup-2026-08-19.md`

## 1. Product summary

Dormitory Management v2 will replace inconsistent financial calculations and fragmented document handling with one traceable operational system. The release must fix the dashboard first, then refactor the code and clean the database without silently changing approved business results. It will also add decision-ready business intelligence, confirmed batch document upload, and consistent CSV export across all user-facing tables.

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

## 3. Goals

1. Make the dashboard mathematically consistent and traceable to underlying rows.
2. Establish one canonical rent, invoice, payment, and reporting calculation layer.
3. Refactor without changing behavior outside explicitly approved corrections.
4. Clean naming, types, duplicates, and broken references through a reversible v2 migration.
5. Add useful business intelligence with drill-down and visible data quality.
6. Add a quick upload center with batch intake, extraction suggestions, validation, and human confirmation.
7. Eliminate automatic creation of invoice records and hidden scheduled renewals.
8. Enable safe CSV download with a selectable data span for every user-facing table.

## 4. Non-goals for the first v2 release

- Replacing Firebase solely for architectural preference.
- Automatically correcting ambiguous historical issue dates or payment dates.
- Allowing an LLM or OCR result to write confirmed financial data without human approval.
- Hard-deleting legacy records during the first migration.
- Rebuilding payroll, HR, accounting, or banking systems.
- Deploying, migrating production data, or merging to `main` without a separate release approval.

## 5. Users and core jobs

### Finance operator

- Confirm what was invoiced, received, unpaid, and overdue as of a selected cutoff.
- Upload payment advice and invoices, verify extracted fields, and allocate payments.
- Export filtered data for reconciliation or accounting work.

### Operations manager

- Monitor occupancy, expected rent, collection performance, upcoming changes, and property costs.
- Drill from a KPI into the residents, properties, invoices, payments, or data-quality issues that produced it.

### Administrator / data steward

- Review duplicate candidates, unresolved legacy records, imports, and audit history.
- Run migration rehearsal and reconciliation without writing to production.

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
- Every amount has an explicit currency.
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
- Known legacy uncertainty is visible; the interface never replaces it with a misleading zero or full-issued value.

### FR-2 — Refactor and codebase cleanup

Create clear module boundaries:

- domain rules for money, dates, statuses, and invariants;
- Firestore repositories/adapters;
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

Before defining the final physical Firestore schema, produce an inventory containing:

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

The v2 model must support these logical entities. Physical collection design remains a technical-design decision after the audit.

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
- Attachment
- Import Batch
- Audit Event
- Reporting Snapshot, only when derived snapshots are demonstrably needed

This model must support dashboard BI, upload intake, payment matching, CSV export, legacy traceability, and future correction workflows without reintroducing overloaded `invoices` records.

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

- Migration runs first against Emulator or a separate Firebase test project.
- The migration is deterministic and idempotent: a second run produces no extra records or changes.
- Physical document counts may change because of normalization or deduplication, but the canonical business row set, money totals, date coverage, and relationships must remain equivalent.
- Compare legacy and v2 by overall total, month, property, client company, resident, charge type, invoice status, payment status, and currency.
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
- currency.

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

### FR-5 — Quick file upload center

Add a persistent `Quick Upload` entry in the main navigation and relevant table screens.

Supported P0 document types:

- payment advice;
- utility bill or utility payment screenshot;
- deposit invoice;
- normal rent invoice;
- receipt / proof of payment;
- other supporting document with manual classification.

#### 7.5.1 Batch workflow

1. User selects one document type for the batch.
2. User drops or chooses multiple files of that same type.
3. The system validates extension, MIME signature, size, duplicate hash, and basic readability.
4. The system extracts candidate fields using deterministic parsing/OCR first.
5. An optional free/local or free-tier LLM may suggest field mappings and a document-specific form.
6. Each file shows the source preview, extracted value, confidence, validation result, and matching candidates.
7. User edits and confirms each item or applies a reviewed shared value across selected files.
8. The system presents a final change preview, including records and links that will be created or updated.
9. Permanent Storage upload and confirmed Firestore writes occur only after explicit confirmation.
10. Each file receives an attachment record, SHA-256, source metadata, links, and audit event.

The P0 flow must support at least 20 files in one same-type batch, with independent success/failure state per file and the ability to save an unconfirmed draft.

#### 7.5.2 Required confirmation fields

Payment advice:

- payment date;
- payment reference;
- payer / client company;
- currency and total amount;
- suggested invoice numbers;
- per-invoice allocation amount;
- unallocated remainder;
- duplicate and amount-mismatch warnings.

Utility document:

- property;
- utility type and provider;
- account or reference number;
- bill/coverage period;
- amount, currency, due date, and paid date where present;
- whether the file is a bill, payment proof, or both.

Deposit invoice:

- invoice number;
- resident, contract, or property link;
- deposit type;
- issue date, amount, and currency;
- held/paid/returned status where supported by evidence.

Normal invoice:

- invoice number;
- client company, contract, and resident links;
- rent or other charge type;
- coverage start/end;
- issue date, due date, amount, and currency;
- status and supporting file.

#### 7.5.3 LLM safety and fallback

- LLM output is a suggestion, never a confirmed value.
- The UI must show the source text/region behind each suggested field where possible.
- Low-confidence or conflicting values remain blank or visibly unresolved; the system does not guess.
- No LLM may create an invoice, payment, allocation, or confirmed attachment link autonomously.
- The provider is replaceable and can be disabled. Manual forms and deterministic validation must still work without an LLM.
- Sending files or extracted personal/financial data to a remote provider requires an approved privacy configuration and visible operator notice.
- Temporary processing files must have a documented expiry and purge process.

Acceptance criteria:

- A user can upload and confirm a 20-file same-type batch without entering shared fields repeatedly.
- Payment allocations must equal the confirmed payment amount or explicitly show an unallocated remainder before confirmation.
- Exact duplicate files are blocked; likely business duplicates require explicit override with reason.
- Cancelling before confirmation creates no permanent business record.
- Reprocessing the same confirmed batch is idempotent and creates no duplicate financial records.

### FR-6 — Eliminate automatic invoice creation

- Disable and remove scheduled invoice and scheduled management-fee record generation from the v2 runtime.
- Remove scripts, UI filters, renewal tags, and hidden code paths whose purpose is automatic invoice-record creation after their legacy use is documented.
- Preserve historical auto-generated records and label their origin as legacy automation; do not delete them.
- Every new invoice record requires explicit user review and confirmation.
- The system may suggest the next invoice number inside the confirmed form, but it cannot save the invoice automatically.
- Generating a PDF/DOCX from an already confirmed invoice is a separate action and must be user-initiated in v2.
- Deployment verification must prove that no active scheduler or document-create trigger can create a new invoice record.

### FR-7 — CSV download for every table

Every user-facing data table and dashboard drill-down must offer `Download CSV`.

Required controls:

- selected date span with inclusive start/end;
- explicit date dimension where a table has several dates, such as issue, due, payment, coverage, or upload date;
- current filtered rows versus all accessible rows in the selected span;
- selected columns versus the standard full export;
- visible row count before download.

CSV contract:

- UTF-8 with BOM for reliable Chinese display in Excel.
- RFC-compatible quoting and escaping.
- Formula-injection protection for cells beginning with `=`, `+`, `-`, or `@`.
- Stable, documented canonical headers with a schema version.
- Raw numeric amount columns plus currency; no currency symbols inside numeric cells.
- ISO 8601 dates/timestamps and the export timezone.
- Canonical IDs and legacy IDs where users need reconciliation.
- File name includes table, date span, and export timestamp.
- Export obeys the same authorization and filters as the screen.

P0 tables include residents, client companies, properties, occupancies, charges, invoices, deposits, utility expenses, payments, payment allocations, payment advice, attachments, maintenance, import batches, audit/history, data-quality queues, and dashboard drill-downs that exist in the shipped v2 UI.

Acceptance criteria:

- Exported row counts and totals match the visible query contract.
- A round-trip parser can read every generated CSV without column shifts or formula execution.
- Empty results produce a valid header-only CSV and a clear UI message.
- Large exports do not freeze the browser and provide progress or asynchronous completion when necessary.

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
| CSV | Headers, rows, totals, filters, escaping, and date span |
| Files | Attachment count, hash, metadata, retrievability, and business link |
| Unknowns | Same or smaller reviewed queue; never silently discarded |

### 8.3 Release protection

- Development and tests use Emulator or a separate test project.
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
- baseline reconciliation report format;
- Emulator or separate test-project setup.

Exit gate: baseline can be reproduced without writing to production.

### Stage 1 — Dashboard correction and automation stop

Deliverables:

- canonical rent KPI service;
- corrected dashboard, Payment Details, and rent-detail integration;
- visible cutoff and legacy-unknown amounts;
- automatic invoice-record generation disabled in v2;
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
- duplicate/orphan/data-quality review queues;
- deterministic, idempotent migration scripts;
- before/after reconciliation by all required dimensions;
- tested rollback and restore instructions.

Exit gate: all differences are explained and approved, second migration run is a no-op, and no production data has been changed.

### Stage 4 — Quick Upload

Deliverables:

- same-type batch upload;
- deterministic extraction and optional LLM suggestions;
- confirmation forms and matching;
- attachment/import/audit records;
- duplicate prevention and failure recovery.

Exit gate: batch, privacy, authorization, idempotency, and no-confirmation/no-write tests pass.

### Stage 5 — BI and universal CSV

Deliverables:

- P0 dashboard insights and drill-downs;
- data-quality dashboard;
- CSV export service on every shipped table;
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
- Storage paths and Firestore rules must prevent cross-user or unauthenticated access.
- Never expose service-account credentials in the client or repository.
- Log sensitive exports and financial mutations without logging document contents or secrets.

### Reliability and auditability

- All mutation commands are idempotent or carry an idempotency key.
- Financial writes use transactions or equivalent atomic operations where relationships must stay consistent.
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
- contract tests for Firestore adapters and CSV schema;
- migration dry-run, idempotency, duplicate, orphan, and rollback tests;
- upload parsing, batch, file hash, confirmation, cancellation, and retry tests;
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
- 100% of shipped user-facing tables offer date-aware CSV where a meaningful date exists.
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
| Hard-coded legacy reports disagree | Remove only after canonical service reproduces or explicitly corrects them |

## 14. Assumptions and decisions requiring confirmation

The draft currently assumes:

- “Eliminate auto-gen invoice” means no background or scheduled creation of invoice records. A user may still request a number suggestion and manually generate a PDF/DOCX after confirming the invoice.
- `Resident` becomes the v2 canonical housing term; legacy `employees` remains an adapter/source name.
- Payment advice is evidence pending confirmation, not proof that a payment should immediately be marked paid.
- A remote LLM is optional and disabled unless privacy and provider configuration are approved.
- The first migration is copy-forward and preserves legacy records instead of renaming collections in place.

Before Stage 3 schema freeze, confirm:

- whether bed-level assignments are required or property-level occupancy is sufficient;
- roles allowed to confirm payments, merge duplicates, export financial data, and approve migrations;
- supported currencies and handling of overpayments/prepayments;
- file retention period and permitted LLM/OCR processing location;
- whether utility screenshots represent bills, payment evidence, or both in current operations;
- the final priority order of P1 business-intelligence metrics.

## 15. Definition of v2 done

v2 is done only when:

- the dashboard invariants hold for every tested period and cutoff;
- all shipped pages and exports use the canonical reporting contract;
- refactor parity and migration reconciliation have zero unexplained differences;
- automatic invoice creation is absent from deployed code and active Firebase schedulers/triggers;
- database cleanup is reversible, traceable, and approved;
- batch uploads require human confirmation and cannot create duplicates on retry;
- every shipped table has compliant CSV export;
- production backup, restore rehearsal, smoke test, rollback plan, and user approval are complete;
- no unresolved critical security, data-integrity, or reconciliation defect remains.
