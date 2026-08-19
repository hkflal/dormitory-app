# v2 test plan

This plan covers the first testable v2 preview. It is derived from `v2PRD.md`, `CONTEXT.md`, and the v2 Supabase schema. It does not authorize a Firebase production migration or a production cutover.

## Public seams

| Seam | Public contract | Acceptance evidence |
| --- | --- | --- |
| Reporting contract | `calculateRentKpis(records, period, cutoff)` | Same scoped records always satisfy receivable = received + outstanding; issued rent only counts explicit `issued_at` at or before cutoff; unknown legacy issuance stays separate. |
| Invoice reference validation | `validateInvoiceReference(contractNumber, referenceNumber)` | `D10156-INV-Z001` is accepted; wrong contract prefix, malformed numbers, and non-`DXXXXX` contracts are rejected. |
| Duplicate decision | `resolveDuplicateUpload(review, decision)` | A duplicate cannot be silently overwritten; replacement requires a note and preserves the original attachment reference. |
| v2 dashboard route | `/` | Four KPI cards, invariant status, anomaly queue, reminders, period/cutoff controls, and no legacy Firebase requests. |
| Financial Ledger route | `/v2/ledger` | Admin-style table shows canonical HKD and original CNY/HKD, filters, readable row details, and CSV download. |
| Quick Upload route | `/v2/upload` | A user can create `invoice`, `deposit`, or `utility_payment` pending review; duplicate decision is explicit; CNY conversion is visible before submission. |
| Supabase schema | `docs/v2-supabase-schema.sql` | Disposable database smoke test passes; RLS is enabled for all public tables; `anon` has no table grants. |

## First-preview fixtures

- August rent charge: HKD 1,122,461.29; received HKD 464,724.38; outstanding HKD 657,736.91.
- One invoice with `issued_at` inside the cutoff and one record with `issuance_unknown` legacy history.
- Contract `D10156`, invoice `D10156-INV-Z004`, and sequence-gap candidate `D10156-INV-Z006`.
- A CNY 100.00 utility payment with a 1.10000000 HKD/CNY approved rate, resulting in HKD 110.00.

## Test order

1. Write and run a failing Node test for each pure business seam.
2. Implement the smallest pure module needed to pass it.
3. Build the route against the same fixture adapter, then verify it in the browser at desktop and mobile widths.
4. Run the Supabase SQL smoke test only against a disposable database or the new v2 Supabase project; never against Firebase production.
5. Before deployment, run lint, unit tests, build, browser smoke, and a visual comparison against the v2 design reference.

