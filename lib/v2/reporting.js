const HK_TIME_ZONE = 'Asia/Hong_Kong';

function inSelectedPeriod(record, periodStart, periodEnd) {
  return record.coverageStart <= periodEnd && record.coverageEnd >= periodStart;
}

function calculateRentKpis(records, { periodStart, periodEnd, cutoff }) {
  const cutoffTime = new Date(cutoff).getTime();
  const result = {
    receivableMinor: 0,
    issuedMinor: 0,
    receivedMinor: 0,
    outstandingMinor: 0,
    notIssuedMinor: 0,
    issuanceUnknownMinor: 0,
    issuedUnpaidMinor: 0,
    invariantSatisfied: false,
  };

  records
    .filter((record) => inSelectedPeriod(record, periodStart, periodEnd))
    .forEach((record) => {
      const amountMinor = Number(record.amountMinor || 0);
      const paidAt = record.paidAt ? new Date(record.paidAt).getTime() : null;
      // An as-at KPI includes a payment only after its allocation date. We do
      // not invent an allocation date for legacy records that lack one.
      const paidMinor = paidAt !== null && paidAt <= cutoffTime
        ? Math.min(Number(record.paidMinor || 0), amountMinor)
        : 0;
      const issuedAt = record.issuedAt ? new Date(record.issuedAt).getTime() : null;

      result.receivableMinor += amountMinor;
      result.receivedMinor += paidMinor;

      if (issuedAt !== null && issuedAt <= cutoffTime) {
        result.issuedMinor += amountMinor;
        result.issuedUnpaidMinor += amountMinor - paidMinor;
      } else if (record.legacyIssuanceUnknown) {
        result.issuanceUnknownMinor += amountMinor;
      } else {
        result.notIssuedMinor += amountMinor;
      }
    });

  result.outstandingMinor = result.receivableMinor - result.receivedMinor;
  result.invariantSatisfied =
    result.receivableMinor === result.receivedMinor + result.outstandingMinor;

  return result;
}

function validateInvoiceReference(contractNumber, referenceNumber) {
  if (!/^D\d{5}$/.test(contractNumber || '')) {
    return { valid: false, reason: 'Contract number must use D plus five digits.' };
  }

  const expected = new RegExp(`^${contractNumber}-INV-Z(?!000$)\\d{3}$`);
  if (!expected.test(referenceNumber || '')) {
    return { valid: false, reason: 'Invoice reference does not match its Contract sequence.' };
  }

  return { valid: true };
}

function resolveDuplicateUpload(review, decision, decisionNote) {
  const allowed = new Set([
    'cancel_upload',
    'use_existing_attachment',
    'replace_with_new_version',
    'keep_as_distinct',
  ]);

  if (!allowed.has(decision)) {
    throw new Error('A duplicate upload needs an explicit allowed decision.');
  }
  if (
    ['replace_with_new_version', 'keep_as_distinct'].includes(decision) &&
    !String(decisionNote || '').trim()
  ) {
    throw new Error('A note is required for this duplicate decision.');
  }

  return {
    ...review,
    decision,
    ...(decisionNote ? { decisionNote: decisionNote.trim() } : {}),
    ...(decision === 'replace_with_new_version'
      ? { preserveAttachmentId: review.candidateAttachmentId }
      : {}),
  };
}

module.exports = {
  HK_TIME_ZONE,
  calculateRentKpis,
  resolveDuplicateUpload,
  validateInvoiceReference,
};
