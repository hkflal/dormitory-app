import { useState } from 'react';
import Link from 'next/link';
import Head from 'next/head';
import { Bars3Icon, ChartBarSquareIcon, DocumentArrowUpIcon, ExclamationTriangleIcon, TableCellsIcon, XMarkIcon } from '@heroicons/react/24/outline';
import styles from '../../styles/v2/dashboard.module.css';

const navItems = [
  { key: 'dashboard', href: '/', label: '財務總覽', icon: ChartBarSquareIcon },
  { key: 'ledger', href: '/v2/ledger', label: 'Financial Ledger', icon: TableCellsIcon },
  { key: 'anomalies', href: '/v2/anomalies', label: '發票異常', icon: ExclamationTriangleIcon },
  { key: 'upload', href: '/v2/upload', label: 'Quick Upload', icon: DocumentArrowUpIcon },
];

export function V2Shell({ title, active, children }) {
  const [isOpen, setIsOpen] = useState(false);
  return <div className={styles.appShell}>
    <Head><title>{`Dormitory Management v2 — ${title}`}</title></Head>
    <a className={styles.skipLink} href="#main-content">跳至主要內容</a>
    <aside className={`${styles.sidebar} ${isOpen ? styles.sidebarOpen : ''}`} aria-label="v2 navigation">
      <div className={styles.brand}><span>宿舍管理系統</span><strong>v2</strong></div>
      <nav>{navItems.map(({ key, href, label, icon: Icon }) => <Link key={key} href={href} aria-current={active === key ? 'page' : undefined} className={`${styles.navItem} ${active === key ? styles.navActive : ''}`} onClick={() => setIsOpen(false)}><Icon aria-hidden="true" /><span>{label}</span></Link>)}</nav>
      <div className={styles.sidebarFooter}><span>Preview workspace</span><strong>Finance operator</strong><small>未連接 production data</small></div>
    </aside>
    <div className={styles.mainFrame}>
      <header className={styles.topbar}><button className={styles.iconButton} type="button" aria-label="開啟導覽" onClick={() => setIsOpen((value) => !value)}>{isOpen ? <XMarkIcon aria-hidden="true" /> : <Bars3Icon aria-hidden="true" />}</button><div><p>宿舍管理系統 v2</p><h1>{title}</h1></div><div className={styles.topbarMeta}><span>香港時間</span><strong>2026-08-19</strong></div></header>
      <main id="main-content" className={styles.pageContent}>{children}</main>
    </div>
  </div>;
}
