import { useState } from 'react';
import { CheckCircleIcon, ExclamationTriangleIcon, InformationCircleIcon } from '@heroicons/react/24/outline';
import { V2Shell } from '../../components/v2/V2Shell';
import { anomalyRows } from '../../lib/v2/demo-data';
import styles from '../../styles/v2/dashboard.module.css';

export default function AnomaliesPage() {
  const [rows, setRows] = useState(anomalyRows);
  const [note, setNote] = useState('');
  const [message, setMessage] = useState('');
  const resolve = (id) => {
    if (!note.trim()) { setMessage('覆核前請先填寫人手覆核備註。'); return; }
    setRows((current) => current.map((row) => row.id === id ? { ...row, status: '已處理' } : row));
    setMessage('Preview 已記錄覆核結果；正式版本會將 reviewer、時間、rule version 與 note 寫入 append-only audit history。');
  };
  return <V2Shell title="發票異常" active="anomalies">
    <section className={styles.previewNotice}><InformationCircleIcon aria-hidden="true" /><span>異常只是一項 review signal。它不會自動改正、刪除或重新編號任何 invoice。</span></section>
    <section className={styles.panel}>
      <div className={styles.panelHeading}><div><p className={styles.eyebrow}>Human review queue</p><h2>發票異常與處理紀錄</h2></div><span className={styles.countBadge}>{rows.filter((row) => row.status === '待覆核').length} 項待覆核</span></div>
      <div className={styles.formGroup}><label htmlFor="review-note">本次覆核備註（處理任何 flag 前必填）</label><textarea id="review-note" className={styles.formControl} value={note} onChange={(event) => setNote(event.target.value)} placeholder="例如：Z005 已 void，附件及原因已由 finance operator 覆核。" /></div>
      {message && <p className={message.startsWith('覆核前') ? styles.errorMessage : styles.successMessage} role="status">{message}</p>}
      <div className={styles.tableViewport}><table className={styles.dataTable}><thead><tr><th>#</th><th>Reference</th><th>規則訊號</th><th>金額</th><th>狀態</th><th>操作</th></tr></thead><tbody>{rows.map((row, index) => <tr key={row.id}><td className={styles.rowIndex}>{index + 1}</td><td className={styles.referenceCell}><strong>{row.reference}</strong><span>rule v1</span></td><td><ExclamationTriangleIcon aria-hidden="true" className={styles.warningIcon} />{row.kind}</td><td className={styles.moneyCell}>{new Intl.NumberFormat('zh-HK', { style: 'currency', currency: 'HKD' }).format(row.amountMinor / 100)}</td><td><span className={row.status === '待覆核' ? styles.warningTag : styles.successTag}>{row.status}</span></td><td>{row.status === '待覆核' ? <button className={styles.secondaryButton} type="button" onClick={() => resolve(row.id)}><CheckCircleIcon aria-hidden="true" />人手處理</button> : '已保留歷史'}</td></tr>)}</tbody></table></div>
    </section>
  </V2Shell>;
}
