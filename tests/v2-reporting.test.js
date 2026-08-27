const test = require('node:test');
const assert = require('node:assert/strict');

const {
  calculateRentKpis,
  validateInvoiceReference,
  resolveDuplicateUpload,
} = require('../lib/v2/reporting');
const { createHumanReadableCsv } = require('../lib/v2/csv');

test('dashboard KPI contract separates issued, received, outstanding, and legacy unknown issuance', () => {
  const result = calculateRentKpis([
    {
      id: 'charge-1',
      coverageStart: '2026-08-01',
      coverageEnd: '2026-08-31',
      amountMinor: 112246129,
      paidMinor: 46472438,
      paidAt: '2026-08-08T10:15:00+08:00',
      issuedAt: '2026-08-08T08:30:00+08:00',
    },
    {
      id: 'charge-legacy',
      coverageStart: '2026-08-01',
      coverageEnd: '2026-08-31',
      amountMinor: 10000,
      paidMinor: 0,
      issuedAt: null,
      legacyIssuanceUnknown: true,
    },
  ], {
    periodStart: '2026-08-01',
    periodEnd: '2026-08-31',
    cutoff: '2026-08-08T23:59:59+08:00',
  });

  assert.deepEqual(result, {
    receivableMinor: 112256129,
    issuedMinor: 112246129,
    receivedMinor: 46472438,
    outstandingMinor: 65783691,
    notIssuedMinor: 0,
    issuanceUnknownMinor: 10000,
    issuedUnpaidMinor: 65773691,
    invariantSatisfied: true,
  });
});

test('dashboard excludes a payment allocated after the selected cutoff', () => {
  const result = calculateRentKpis([{
    coverageStart: '2026-08-01', coverageEnd: '2026-08-31', amountMinor: 330000,
    paidMinor: 330000, paidAt: '2026-08-09T09:00:00+08:00', issuedAt: '2026-08-08T09:00:00+08:00',
  }], { periodStart: '2026-08-01', periodEnd: '2026-08-31', cutoff: '2026-08-08T23:59:59+08:00' });

  assert.equal(result.receivedMinor, 0);
  assert.equal(result.outstandingMinor, 330000);
});

test('invoice reference is constrained to its DXXXXX contract sequence', () => {
  assert.equal(validateInvoiceReference('D10156', 'D10156-INV-Z001').valid, true);
  assert.equal(validateInvoiceReference('D10156', 'D99999-INV-Z001').valid, false);
  assert.equal(validateInvoiceReference('C10156', 'C10156-INV-Z001').valid, false);
  assert.equal(validateInvoiceReference('D10156', 'D10156-INV-Z000').valid, false);
});

test('human-readable CSV is UTF-8 compatible and blocks spreadsheet formulas', () => {
  const csv = createHumanReadableCsv(['reference', 'remarks'], [['D10156-INV-Z001', '=2+2']]);
  assert.equal(csv.startsWith('\uFEFF'), true);
  assert.match(csv, /"'=2\+2"/);
});

test('duplicate replacement requires a note and retains prior attachment evidence', () => {
  const review = {
    id: 'review-1',
    candidateAttachmentId: 'attachment-original',
    decision: 'pending',
  };

  assert.throws(
    () => resolveDuplicateUpload(review, 'replace_with_new_version', ''),
    /note/i,
  );

  assert.deepEqual(
    resolveDuplicateUpload(review, 'replace_with_new_version', 'New scan is clearer.'),
    {
      ...review,
      decision: 'replace_with_new_version',
      decisionNote: 'New scan is clearer.',
      preserveAttachmentId: 'attachment-original',
    },
  );
});
