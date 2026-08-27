import { useMemo, useState } from 'react';
import Link from 'next/link';
import { ArrowPathIcon, ArrowTopRightOnSquareIcon, CheckCircleIcon, ExclamationTriangleIcon, InformationCircleIcon } from '@heroicons/react/24/outline';
import { V2Shell } from '../components/v2/V2Shell';
import { KpiCard } from '../components/v2/KpiCard';
import { calculateRentKpis } from '../lib/v2/reporting';
import { anomalyRows, reminderRows, rentChargeRows } from '../lib/v2/demo-data';
import styles from '../styles/v2/dashboard.module.css';

const currencyFormatter = new Intl.NumberFormat('zh-HK', { style: 'currency', currency: 'HKD', minimumFractionDigits: 2 });
const formatMoney = (minor) => currencyFormatter.format(minor / 100);

export default function V2DashboardPage() {
  const [period, setPeriod] = useState('2026-08');
  const [cutoffDate, setCutoffDate] = useState('2026-08-08');
  const [scope, setScope] = useState('全部宿舍');
  const [refreshCount, setRefreshCount] = useState(0);
  const kpis = useMemo(() => {
    const [year, month] = period.split('-').map(Number);
    const periodStart = `${period}-01`;
    const periodEnd = new Date(Date.UTC(year, month, 0)).toISOString().slice(0, 10);
    return calculateRentKpis(rentChargeRows, { periodStart, periodEnd, cutoff: `${cutoffDate}T23:59:59+08:00` });
  }, [period, cutoffDate, refreshCount]);

  return <V2Shell title="財務總覽" active="dashboard">
    <section className={styles.previewNotice} aria-label="Preview environment notice"><InformationCircleIcon aria-hidden="true" /><span>v2 preview 使用可重複的示範資料；沒有讀取、寫入或遷移 Firebase production。</span></section>
    <section className={styles.toolbar} aria-label="Dashboard filters">
      <label><span>租期月份</span><input type="month" value={period} onChange={(event) => setPeriod(event.target.value)} /></label>
      <label><span>截止日（Cutoff）</span><input type="date" value={cutoffDate} onChange={(event) => setCutoffDate(event.target.value)} /></label>
      <label><span>資料範圍</span><select value={scope} onChange={(event) => setScope(event.target.value)}><option>全部宿舍</option><option>第一宿舍</option><option>第二宿舍</option></select></label>
      <button className={styles.ghostButton} type="button" onClick={() => setRefreshCount((count) => count + 1)}><ArrowPathIcon aria-hidden="true" />重新整理</button>
    </section>
    <p className={styles.contextLine}>範圍：{scope} · {period} · 截止於香港時間 {cutoffDate} 23:59</p>
    <section className={styles.kpiGrid} aria-label="Rent KPI cards">
      <KpiCard tone="blue" label="應收租金" value={formatMoney(kpis.receivableMinor)} detail="本期所有已核准租金 charge" />
      <KpiCard tone="teal" label="已開票租金" value={formatMoney(kpis.issuedMinor)} detail="僅計實際 issued_at 不晚於 cutoff 的記錄" />
      <KpiCard tone="green" label="已收租金" value={formatMoney(kpis.receivedMinor)} detail="已分配到本期且不晚於 cutoff 的收款" />
      <KpiCard tone="rose" label="未收租金" value={formatMoney(kpis.outstandingMinor)} detail="應收租金 − 已收租金" />
    </section>
    <section className={`${styles.invariant} ${kpis.invariantSatisfied ? styles.invariantPass : styles.invariantFail}`}>
      {kpis.invariantSatisfied ? <CheckCircleIcon aria-hidden="true" /> : <ExclamationTriangleIcon aria-hidden="true" />}<div><strong>對帳恆等式</strong><span>應收 {formatMoney(kpis.receivableMinor)} = 已收 {formatMoney(kpis.receivedMinor)} + 未收 {formatMoney(kpis.outstandingMinor)}</span></div><span className={styles.invariantStatus}>{kpis.invariantSatisfied ? '已平衡' : '需要覆核'}</span>
    </section>
    <section className={styles.insightGrid}>
      <article className={styles.panel}>
        <div className={styles.panelHeading}><div><p className={styles.eyebrow}>租金狀態分解</p><h2>本期發票及收款</h2></div><span className={styles.mutedPill}>HKD</span></div>
        <div className={styles.breakdownList}><div><span>已開票但未收</span><strong>{formatMoney(kpis.issuedUnpaidMinor)}</strong></div><div><span>尚未開票</span><strong>{formatMoney(kpis.notIssuedMinor)}</strong></div><div><span>legacy 開票時間未知</span><strong>{formatMoney(kpis.issuanceUnknownMinor)}</strong></div></div>
        <div className={styles.barChart} aria-label="Rent status visual breakdown"><span style={{ width: `${kpis.receivableMinor ? (kpis.receivedMinor / kpis.receivableMinor) * 100 : 0}%` }} className={styles.receivedBar} /><span style={{ width: `${kpis.receivableMinor ? (kpis.issuedUnpaidMinor / kpis.receivableMinor) * 100 : 0}%` }} className={styles.issuedBar} /><span style={{ width: `${kpis.receivableMinor ? (kpis.notIssuedMinor / kpis.receivableMinor) * 100 : 0}%` }} className={styles.notIssuedBar} /></div>
        <p className={styles.caption}>全部租金分母一致；押金、utility 和未分配預收款不混入此圖。</p>
      </article>
      <article className={styles.panel}>
        <div className={styles.panelHeading}><div><p className={styles.eyebrow}>資料品質</p><h2>開票異常清單</h2></div><Link href="/v2/anomalies" className={styles.textLink}>查看全部 <ArrowTopRightOnSquareIcon aria-hidden="true" /></Link></div>
        <div className={styles.compactTableWrap}><table className={styles.compactTable}><thead><tr><th>Reference</th><th>異常</th><th>金額</th><th>狀態</th></tr></thead><tbody>{anomalyRows.slice(0, 4).map((row) => <tr key={row.id}><td><strong>{row.reference}</strong></td><td>{row.kind}</td><td>{formatMoney(row.amountMinor)}</td><td><span className={row.status === '待覆核' ? styles.warningTag : styles.infoTag}>{row.status}</span></td></tr>)}</tbody></table></div>
      </article>
    </section>
    <section className={styles.panel}>
      <div className={styles.panelHeading}><div><p className={styles.eyebrow}>Human-only workflow</p><h2>即將到期人工開立發票提醒</h2></div><span className={styles.countBadge}>{reminderRows.length} 項</span></div>
      <div className={styles.compactTableWrap}><table className={styles.compactTable}><thead><tr><th>到期日</th><th>Contract</th><th>建議 reference</th><th>租期</th><th>預計金額</th><th>狀態</th></tr></thead><tbody>{reminderRows.map((row) => <tr key={row.id}><td>{row.dueDate}</td><td>{row.contractNumber}</td><td><strong>{row.suggestedReference}</strong></td><td>{row.coverage}</td><td>{formatMoney(row.amountMinor)}</td><td><span className={styles.warningTag}>{row.status}</span></td></tr>)}</tbody></table></div>
      <p className={styles.caption}>提醒只提示人手準備；不建立、不保留也不計入任何 invoice record。</p>
    </section>
  </V2Shell>;
}
