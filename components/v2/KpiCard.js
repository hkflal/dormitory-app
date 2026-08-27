import { BanknotesIcon, CheckBadgeIcon, ClockIcon, DocumentCheckIcon } from '@heroicons/react/24/outline';
import styles from '../../styles/v2/dashboard.module.css';

const icons = { blue: BanknotesIcon, teal: DocumentCheckIcon, green: CheckBadgeIcon, rose: ClockIcon };

export function KpiCard({ tone, label, value, detail }) {
  const Icon = icons[tone];
  return <article className={`${styles.kpiCard} ${styles[`tone${tone[0].toUpperCase()}${tone.slice(1)}`]}`}><div className={styles.kpiIcon}><Icon aria-hidden="true" /></div><div><p>{label}</p><strong>{value}</strong><span>{detail}</span></div></article>;
}
