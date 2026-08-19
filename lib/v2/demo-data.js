const rentChargeRows = [
  { id: 'charge-issued-august', coverageStart: '2026-08-01', coverageEnd: '2026-08-31', amountMinor: 71363500, paidMinor: 46472438, paidAt: '2026-08-08T10:15:00+08:00', issuedAt: '2026-08-08T09:12:00+08:00' },
  { id: 'charge-not-issued-august', coverageStart: '2026-08-01', coverageEnd: '2026-08-31', amountMinor: 40882629, paidMinor: 0, issuedAt: null },
];

const ledgerRows = [
  { id: 'ledger-1', reference: 'D10156-INV-Z004', entryDate: '2026-08-08', type: 'invoice', amountMinor: 330000, originalAmountMinor: 330000, originalCurrency: 'HKD', byWho: '林小美', status: 'confirmed', anomalyCount: 1, remarks: '2026/08 月租；人工確認開票。' },
  { id: 'ledger-2', reference: 'DEP-D10156-001', entryDate: '2026-08-07', type: 'deposit', amountMinor: 660000, originalAmountMinor: 660000, originalCurrency: 'HKD', byWho: '王大明', status: 'confirmed', anomalyCount: 0, remarks: '入住押金，待日後退還或扣減。' },
  { id: 'ledger-3', reference: 'UT-CN-001', entryDate: '2026-08-08', type: 'utility_payment', amountMinor: 11000, originalAmountMinor: 10000, originalCurrency: 'CNY', fxRate: 1.1, fxDate: '2026-08-08', byWho: '陳美儀', status: 'confirmed', anomalyCount: 0, remarks: '原幣 RMB 100.00 × 1.10000000 = HKD 110.00；HKMA 2026-08-08。' },
  { id: 'ledger-4', reference: 'D10156-INV-Z006', entryDate: '2026-08-10', type: 'invoice', amountMinor: 30000, originalAmountMinor: 30000, originalCurrency: 'HKD', byWho: '林小美', status: 'pending_review', anomalyCount: 2, remarks: '金額異常及 sequence gap，等待人工覆核。' },
];

const anomalyRows = [
  { id: 'anomaly-1', reference: 'D10156-INV-Z006', kind: 'Z005 sequence gap', amountMinor: 30000, status: '待覆核' },
  { id: 'anomaly-2', reference: 'D10156-INV-Z006', kind: '金額偏離預期', amountMinor: 30000, status: '待覆核' },
  { id: 'anomaly-3', reference: 'D10157-INV-Z012', kind: '租期重疊', amountMinor: 330000, status: '待覆核' },
  { id: 'anomaly-4', reference: 'D10158-INV-Z003', kind: 'Reference 重複', amountMinor: 420000, status: '已處理' },
];

const reminderRows = [
  { id: 'reminder-1', dueDate: '2026-08-20', contractNumber: 'D10156', suggestedReference: 'D10156-INV-Z007', coverage: '2026-09-01 → 2026-09-30', amountMinor: 330000, status: '即將到期' },
  { id: 'reminder-2', dueDate: '2026-08-21', contractNumber: 'D10157', suggestedReference: 'D10157-INV-Z013', coverage: '2026-09-01 → 2026-09-30', amountMinor: 420000, status: '即將到期' },
  { id: 'reminder-3', dueDate: '2026-08-22', contractNumber: 'D10159', suggestedReference: 'D10159-INV-Z019', coverage: '2026-09-01 → 2026-09-30', amountMinor: 270000, status: '待處理' },
];

module.exports = { anomalyRows, ledgerRows, reminderRows, rentChargeRows };
