import { useMemo, useState } from 'react';
import { ArrowDownTrayIcon, FunnelIcon, InformationCircleIcon } from '@heroicons/react/24/outline';
import { V2Shell } from '../../components/v2/V2Shell';
import { ledgerRows } from '../../lib/v2/demo-data';
import { createHumanReadableCsv } from '../../lib/v2/csv';
import styles from '../../styles/v2/dashboard.module.css';

const currencyFormatter = new Intl.NumberFormat('zh-HK', { style: 'currency', currency: 'HKD', minimumFractionDigits: 2 });
const formatMoney = (minor) => currencyFormatter.format(minor / 100);

export default function LedgerPage() {
  const [search, setSearch] = useState('');
  const [type, setType] = useState('all');
  const filtered = useMemo(() => ledgerRows.filter((row) => {
    const matchesSearch = `${row.reference} ${row.byWho} ${row.remarks}`.toLowerCase().includes(search.toLowerCase());
    return matchesSearch && (type === 'all' || row.type === type);
  }), [search, type]);

  const downloadCsv = () => {
    const headers = ['row_index', 'reference_number', 'entry_date', 'by_who', 'type', 'canonical_hkd_amount', 'original_amount', 'original_currency', 'fx_rate_hkd_per_cny', 'fx_effective_date', 'status', 'anomaly_count', 'remarks'];
    const body = filtered.map((row, index) => [index + 1, row.reference, row.entryDate, row.byWho, row.type, (row.amountMinor / 100).toFixed(2), (row.originalAmountMinor / 100).toFixed(2), row.originalCurrency, row.fxRate || '', row.fxDate || '', row.status, row.anomalyCount, row.remarks]);
    const blob = new Blob([createHumanReadableCsv(headers, body)], { type: 'text/csv;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.href = url;
    link.download = `financial-ledger-2026-08-01-to-2026-08-31-${new Date().toISOString().slice(0, 10)}.csv`;
    link.click();
    URL.revokeObjectURL(url);
  };

  return <V2Shell title="Financial Ledger" active="ledger">
    <section className={styles.previewNotice}><InformationCircleIcon aria-hidden="true" /><span>Admin table preview。部署後將由 Supabase RLS 與 server-side export endpoint 取代這個示範資料 adapter。</span></section>
    <section className={styles.panel}>
      <div className={styles.panelHeading}><div><p className={styles.eyebrow}>Admin only register</p><h2>已確認財務紀錄</h2></div><span className={styles.countBadge}>{filtered.length} 筆</span></div>
      <div className={styles.tableToolbar}>
        <label><span>搜尋 reference、上載人或備註</span><input className={styles.formControl} value={search} onChange={(event) => setSearch(event.target.value)} placeholder="例如 D10156 或 RMB" /></label>
        <label><span>類型</span><select className={styles.formControl} value={type} onChange={(event) => setType(event.target.value)}><option value="all">全部類型</option><option value="invoice">Invoice</option><option value="deposit">Deposit</option><option value="utility_payment">Utility payment</option></select></label>
        <button className={styles.secondaryButton} type="button" onClick={() => { setSearch(''); setType('all'); }}><FunnelIcon aria-hidden="true" />清除篩選</button>
        <button className={styles.primaryButton} type="button" onClick={downloadCsv}><ArrowDownTrayIcon aria-hidden="true" />Download CSV</button>
      </div>
      <div className={styles.tableViewport}><table className={styles.dataTable}><thead><tr><th>#</th><th>Reference</th><th>日期</th><th>類型</th><th>帳面 HKD</th><th>原始金額</th><th>By whom</th><th>狀態</th><th>異常</th><th>備註</th></tr></thead><tbody>{filtered.map((row, index) => <tr key={row.id}><td className={styles.rowIndex}>{index + 1}</td><td className={styles.referenceCell}><strong>{row.reference}</strong><span>{row.originalCurrency === 'CNY' ? `FX ${row.fxRate} · ${row.fxDate}` : '原幣 HKD'}</span></td><td>{row.entryDate}</td><td>{row.type}</td><td className={`${styles.moneyCell} ${styles.moneyCell}`}>{formatMoney(row.amountMinor)}</td><td className={styles.moneyCell}>{row.originalCurrency === 'CNY' ? `RMB ${(row.originalAmountMinor / 100).toFixed(2)}` : formatMoney(row.originalAmountMinor)}</td><td>{row.byWho}</td><td><span className={row.status === 'confirmed' ? styles.successTag : styles.warningTag}>{row.status}</span></td><td>{row.anomalyCount ? <span className={styles.anomalyDot} aria-label={`${row.anomalyCount} 個異常`}>{row.anomalyCount}</span> : '—'}</td><td className={styles.detailText}>{row.remarks}</td></tr>)}</tbody></table></div>
      <p className={styles.caption}>CSV 使用 UTF-8 BOM、formula-injection protection、目前篩選與排序順序。表頭與 reference column 在橫向捲動時固定。</p>
    </section>
  </V2Shell>;
}
