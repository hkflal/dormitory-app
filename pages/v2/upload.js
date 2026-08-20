import { useMemo, useRef, useState } from 'react';
import { ArrowUpTrayIcon, CheckCircleIcon, ExclamationTriangleIcon, InformationCircleIcon } from '@heroicons/react/24/outline';
import { V2Shell } from '../../components/v2/V2Shell';
import { resolveDuplicateUpload, validateInvoiceReference } from '../../lib/v2/reporting';
import styles from '../../styles/v2/dashboard.module.css';

const types = [{ value: 'invoice', label: 'Invoice' }, { value: 'deposit', label: 'Deposit' }, { value: 'utility_payment', label: 'Utility payment' }];
const toMinor = (value) => Math.round(Number(value || 0) * 100);

export default function UploadPage() {
  const [form, setForm] = useState({ type: 'invoice', contractNumber: 'D10156', reference: 'D10156-INV-Z007', date: '2026-08-19', originalCurrency: 'HKD', originalAmount: '3300.00', fxRate: '1.10000000', remarks: '' });
  const attachmentInputRef = useRef(null);
  const [fileName, setFileName] = useState('');
  const [isDraggingFile, setIsDraggingFile] = useState(false);
  const [duplicate, setDuplicate] = useState(false);
  const [decision, setDecision] = useState('pending');
  const [decisionNote, setDecisionNote] = useState('');
  const [status, setStatus] = useState('');
  const canonicalMinor = useMemo(() => form.originalCurrency === 'CNY' ? Math.round(toMinor(form.originalAmount) * Number(form.fxRate || 0)) : toMinor(form.originalAmount), [form.originalAmount, form.originalCurrency, form.fxRate]);
  const update = (field, value) => setForm((current) => ({ ...current, [field]: value }));
  const selectAttachment = (file) => setFileName(file?.name || '');
  const onTypeChange = (value) => {
    update('type', value);
    if (value === 'invoice') update('reference', `${form.contractNumber}-INV-Z007`);
    if (value === 'deposit') update('reference', 'DEP-D10156-002');
    if (value === 'utility_payment') update('reference', 'UT-2026-08-002');
  };
  const submit = (event) => {
    event.preventDefault();
    setStatus('');
    if (form.type === 'invoice' && !validateInvoiceReference(form.contractNumber, form.reference).valid) { setStatus('Invoice reference 必須與所選 Contract 完全一致，例如 D10156-INV-Z007。'); return; }
    if (form.originalCurrency === 'CNY' && (!Number(form.fxRate) || !form.remarks.trim())) { setStatus('RMB 文件必須帶有匯率及可讀的換算備註。'); return; }
    if (duplicate) {
      try { resolveDuplicateUpload({ candidateAttachmentId: 'attachment-demo-original' }, decision, decisionNote); } catch (error) { setStatus(error.message); return; }
    }
    setStatus(`已建立 ${form.type} 的 pending_review submission。Preview 不會建立 Financial Ledger entry。`);
  };
  return <V2Shell title="Quick Upload" active="upload">
    <section className={styles.previewNotice}><InformationCircleIcon aria-hidden="true" /><span>這是 Auth-protected upload workflow 的前端驗收版。示範檔案只留在 browser session；真正 Storage 寫入會等待新 Supabase project 的 private bucket policy。</span></section>
    <section className={styles.panel}>
      <div className={styles.panelHeading}><div><p className={styles.eyebrow}>Authenticated uploader</p><h2>新增待覆核財務文件</h2></div><span className={styles.mutedPill}>By whom：preview.uploader@dormitory.test</span></div>
      <form className={styles.formGrid} onSubmit={submit}>
        <div className={styles.formGroup}><label htmlFor="upload-type">類型</label><select id="upload-type" className={styles.formControl} value={form.type} onChange={(event) => onTypeChange(event.target.value)}>{types.map((type) => <option key={type.value} value={type.value}>{type.label}</option>)}</select></div>
        <div className={styles.formGroup}><label htmlFor="entry-date">日期</label><input id="entry-date" className={styles.formControl} type="date" value={form.date} onChange={(event) => update('date', event.target.value)} required /></div>
        {form.type === 'invoice' && <><div className={styles.formGroup}><label htmlFor="contract-number">Contract</label><select id="contract-number" className={styles.formControl} value={form.contractNumber} onChange={(event) => { update('contractNumber', event.target.value); update('reference', `${event.target.value}-INV-Z007`); }}><option>D10156</option><option>D10157</option></select><small>每個 Contract 擁有自己的 Invoice Sequence Scope。</small></div><div className={styles.formGroup}><label htmlFor="reference-number">Invoice reference</label><input id="reference-number" className={styles.formControl} value={form.reference} onChange={(event) => update('reference', event.target.value)} required /><small>格式：{form.contractNumber}-INV-ZXXX</small></div></>}
        {form.type !== 'invoice' && <div className={styles.formGroup}><label htmlFor="reference-number">Reference number</label><input id="reference-number" className={styles.formControl} value={form.reference} onChange={(event) => update('reference', event.target.value)} required /></div>}
        <div className={styles.formGroup}><label htmlFor="original-currency">原始幣別</label><select id="original-currency" className={styles.formControl} value={form.originalCurrency} onChange={(event) => update('originalCurrency', event.target.value)}><option value="HKD">HKD</option><option value="CNY">RMB / CNY</option></select></div>
        <div className={styles.formGroup}><label htmlFor="original-amount">文件原始金額</label><input id="original-amount" className={styles.formControl} type="number" step="0.01" min="0.01" value={form.originalAmount} onChange={(event) => update('originalAmount', event.target.value)} required /></div>
        {form.originalCurrency === 'CNY' && <><div className={styles.formGroup}><label htmlFor="fx-rate">HKD per CNY rate</label><input id="fx-rate" className={styles.formControl} type="number" step="0.00000001" min="0.00000001" value={form.fxRate} onChange={(event) => update('fxRate', event.target.value)} required /><small>正式版採 HKMA daily rate evidence，取上載日或之前最近有效值。</small></div><div className={`${styles.conversionBox} ${styles.formGroup}`}><strong>Canonical ledger amount：HKD {(canonicalMinor / 100).toFixed(2)}</strong><span>RMB {form.originalAmount} × {form.fxRate}，換算金額只作 display；實際確認會由 server transaction 重新驗證。</span></div></>}
        <div className={`${styles.formGroup} ${styles.formGroupWide}`}><label htmlFor="remarks">Remarks</label><textarea id="remarks" className={styles.formControl} value={form.remarks} onChange={(event) => update('remarks', event.target.value)} placeholder={form.originalCurrency === 'CNY' ? `原幣 RMB ${form.originalAmount} × ${form.fxRate} = HKD ${(canonicalMinor / 100).toFixed(2)}；匯率日期及來源。` : '加入覆核人需要知道的業務背景。'} /></div>
        <div className={`${styles.formGroup} ${styles.formGroupWide}`}><label htmlFor="attachment">附件</label><div className={`${styles.attachmentPicker} ${isDraggingFile ? styles.attachmentPickerActive : ''}`} onDragEnter={(event) => { event.preventDefault(); setIsDraggingFile(true); }} onDragOver={(event) => event.preventDefault()} onDragLeave={(event) => { if (event.currentTarget === event.target) setIsDraggingFile(false); }} onDrop={(event) => { event.preventDefault(); setIsDraggingFile(false); selectAttachment(event.dataTransfer.files?.[0]); }}><input ref={attachmentInputRef} id="attachment" className={styles.visuallyHiddenFileInput} type="file" accept="image/*,.pdf" aria-describedby="attachment-status attachment-hint" onChange={(event) => selectAttachment(event.target.files?.[0])} /><button type="button" className={styles.filePickerButton} onClick={() => attachmentInputRef.current?.click()}><ArrowUpTrayIcon aria-hidden="true" />{fileName ? '更換附件' : '選擇附件'}</button><span id="attachment-status" className={styles.filePickerStatus} aria-live="polite">{fileName || '尚未選擇檔案'}</span></div><div id="attachment-hint" className={styles.previewFile}>可選 payment advice、utility bill、deposit invoice 或 normal invoice；也可拖放檔案到上方區域。</div></div>
        <div className={`${styles.previewUtility} ${styles.formGroupWide}`}><span>Preview only：可先確認重複檔案的人工決策流程。</span><button type="button" className={styles.secondaryButton} onClick={() => { setDuplicate(true); setDecision('pending'); setStatus('已載入重複檔案情景，請選擇如何處理。'); }}><ExclamationTriangleIcon aria-hidden="true" />載入重複檔案情景</button></div>
        {duplicate && <section className={`${styles.decisionPanel} ${styles.formGroupWide}`} aria-labelledby="duplicate-heading"><h3 id="duplicate-heading">發現相同 SHA-256 的附件</h3><p>已找到原附件 `attachment-demo-original`。不會自動覆蓋或刪除任何既有 evidence。</p><div className={styles.radioStack}>{[['cancel_upload', '取消這次上載'], ['use_existing_attachment', '沿用已有附件'], ['replace_with_new_version', '建立新附件版本（必填原因）'], ['keep_as_distinct', '保留為另一筆合法紀錄（必填原因）']].map(([value, label]) => <label key={value}><input type="radio" name="duplicate-decision" value={value} checked={decision === value} onChange={() => setDecision(value)} />{label}</label>)}</div>{['replace_with_new_version', 'keep_as_distinct'].includes(decision) && <input className={styles.formControl} aria-label="重複檔案決策備註" value={decisionNote} onChange={(event) => setDecisionNote(event.target.value)} placeholder="請說明為何需要保留新版本或獨立紀錄" />}</section>}
        {status && <p className={status.startsWith('已建立') ? styles.successMessage : styles.errorMessage} role="status">{status}</p>}
        <div className={styles.formActions}><button className={styles.secondaryButton} type="button" onClick={() => setStatus('草稿在 preview 中只保留於目前 browser session。')}>儲存草稿</button><button className={styles.primaryButton} type="submit"><CheckCircleIcon aria-hidden="true" />送交覆核</button></div>
      </form>
    </section>
  </V2Shell>;
}
