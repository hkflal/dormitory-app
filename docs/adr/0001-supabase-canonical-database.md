---
status: accepted
---

# Use Supabase/PostgreSQL as the v2 canonical database

## Context

V2 needs contract-scoped invoice uniqueness, monetary conversion evidence, relationship integrity, reconciliation, audit history, and row-level authorization. Keeping Firebase plus an editable Airtable copy would create multiple sources of truth and make before/after parity harder to prove.

## Decision

Dormitory Management v2 will use Supabase/PostgreSQL as its single canonical database. Airtable will not be used, including as a mirror. Legacy Firebase remains read-only during copy-forward migration and parity verification until an approved production cutover.

## Consequences

- The editable Financial Ledger belongs in the authenticated v2 application; Supabase Studio remains a developer/DBA tool.
- Integrity rules and authorization are enforced in PostgreSQL with constraints, transactions, audit events, and RLS.
- Migration is copy-forward and reversible. No Firebase production write, dual write, or cutover is implied by this decision.
- Supabase availability, backups, RLS verification, and migration rehearsals become release requirements.
