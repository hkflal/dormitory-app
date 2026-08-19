# Dormitory Operations

This context covers residents, accommodation, billing, payments, supporting documents, and operational reporting for the dormitory business.

## People and accommodation

**Resident**:
A person who occupies, or is approved to occupy, dormitory accommodation. A resident may also be an employee of a client company, but employment is not the housing identity.
_Avoid_: Employee, tenant, worker

**Client Company**:
The organization responsible for one or more residents and, where applicable, their accommodation charges.
_Avoid_: Company, customer, employer

**Property**:
A managed dormitory location that contains accommodation capacity and incurs operating costs.
_Avoid_: House, dorm, site

**Occupancy**:
A time-bounded assignment of a resident to a property or accommodation space.
_Avoid_: Placement, assignment, housed status

**Contract**:
The accommodation agreement identified by a globally unique reference in the form `D` plus five digits, for example `D10156`.
_Avoid_: Invoice series, company code

## Billing and payment

**Rent Charge**:
An amount expected for a resident's accommodation over a defined coverage period. It exists independently of whether an invoice has been issued.
_Avoid_: Invoice amount, projected income

**Invoice**:
A billing document that has been explicitly confirmed and issued for one or more charges.
_Avoid_: Future charge, auto-generated record, payment request

**Invoice Sequence Scope**:
The single Contract that owns one invoice sequence. Its invoice references use the exact form `{contract_number}-INV-Z{three_digits}`, for example `D10156-INV-Z001`.
_Avoid_: Company sequence, global sequence, free-form invoice prefix

**Invoice Issuance Reminder**:
A notice that an invoice is expected to be prepared by a human. It is not an invoice, draft invoice, or reserved financial record.
_Avoid_: Auto-generated invoice, pending invoice

**Invoice Anomaly**:
A review signal that an invoice may be duplicated, missing from a sequence, inconsistent in amount, or misaligned in dates. It is not proof that the invoice is wrong.
_Avoid_: Invalid invoice, automatic correction

**Deposit**:
A refundable or recoverable amount held against a resident, contract, or property arrangement; it is not rent income.
_Avoid_: Rent, deposit invoice

**Utility Expense**:
A cost for a property and billing period, supported by a bill or payment record.
_Avoid_: Property rent, invoice

**Utility Payment**:
A confirmed payment of a utility expense, with its own reference, payment date, amount, and supporting evidence.
_Avoid_: Utility expense, utility invoice

**Payment Advice**:
A document or message suggesting that a payment was made. It is evidence awaiting operator confirmation, not the payment record itself.
_Avoid_: Payment, receipt

**Payment**:
A confirmed movement of money received or paid, with a date, amount, currency, and reference.
_Avoid_: Payment advice, invoice

**Payment Allocation**:
The explicit assignment of all or part of a payment to one or more charges or invoices.
_Avoid_: Payment match, paid status

**Reference Number**:
The human-facing identifier printed on or assigned to a financial document. For an invoice ledger entry, it is the invoice number.
_Avoid_: Document ID, database ID

**Submitted By**:
The authenticated user account that uploaded or manually submitted a financial record. It is immutable provenance and is distinct from the user who later confirms or edits the record.
_Avoid_: Counterparty, confirmed by, last edited by

**Canonical Amount**:
The HKD amount used by v2 ledgers, dashboard calculations, reconciliation, and exports.
_Avoid_: Original foreign-currency amount, display amount

**Original Amount**:
The amount and currency printed on the source document. P0 accepts HKD or CNY; the UI may label CNY as RMB.
_Avoid_: Converted HKD amount

**FX Rate Evidence**:
The approved CNY-to-HKD rate, expressed as HKD per CNY, together with its effective date, retrieval time, source, and confirmer.
_Avoid_: Current rate, estimated conversion

## Records and reporting

**Attachment**:
A stored file with a declared document type, source, checksum, and links to the business records it supports.
_Avoid_: Receipt URL, document field

**Financial Ledger Entry**:
A confirmed administrative record for an invoice, deposit, or utility payment, with a reference number, entry date, submitted-by identity, amount, and remarks.
_Avoid_: General ledger posting, payment advice, uploaded file

**Quick Upload Submission**:
An authenticated draft containing a selected financial type, common fields, and optional attachment while it awaits validation or confirmation.
_Avoid_: Ledger entry, confirmed invoice

**Duplicate Upload Review**:
A human decision on a detected file or business-record match: cancel, use the existing attachment, add a new attachment version, or keep it as a distinct record.
_Avoid_: Automatic overwrite, automatic duplicate deletion

**Attachment Replacement**:
A new immutable attachment version linked to the file it supersedes. The earlier file remains available for audit.
_Avoid_: File overwrite, delete-and-reupload

**Cutoff**:
The date and time through which issued, received, outstanding, and other time-sensitive metrics are calculated.
_Avoid_: Today, current status

**Legacy Record**:
A record retained from v1 whose fields or history may be incomplete but must remain traceable during migration.
_Avoid_: Bad data, old row

**Reconciliation**:
Evidence that two datasets or calculation versions represent the same approved business result, with every difference classified.
_Avoid_: Looks correct, spot check
