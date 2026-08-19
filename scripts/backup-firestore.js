#!/usr/bin/env node
/**
 * Back up Firestore collections to JSON files without writing to Firestore.
 *   node scripts/backup-firestore.js                  -> application collections
 *   node scripts/backup-firestore.js employees,props  -> custom list
 *
 * Optional environment variables:
 *   FIREBASE_PROJECT_ID       explicit project guard (defaults to this app)
 *   FIRESTORE_BACKUP_DIR      output root outside the source tree
 *   FIRESTORE_BACKUP_TIMESTAMP deterministic folder name
 *
 * Requires GOOGLE_APPLICATION_CREDENTIALS *or*
 *   gcloud auth application-default login
 */
const admin = require('firebase-admin');
const crypto = require('crypto');
const fs = require('fs/promises');
const path = require('path');

const projectId = process.env.FIREBASE_PROJECT_ID || 'dormitory-management-6c1a5';
const backupRoot = process.env.FIRESTORE_BACKUP_DIR || path.join(__dirname, '..', 'backups');

const serviceAccountPath = path.join(__dirname, '..', 'serviceAccountKey.json');
let credential;
if (require('fs').existsSync(serviceAccountPath)) {
  credential = admin.credential.cert(require(serviceAccountPath));
} else {
  credential = admin.credential.applicationDefault();
}

admin.initializeApp({ credential, projectId });
const db = admin.firestore();

const timestamp = () => new Date().toISOString().replace(/[:.]/g, '-');

(async () => {
  const list = (process.argv[2]?.split(',') || [
    'employees',
    'properties',
    'invoices',
    'contracts',
    'contract_documents',
    'maintenance',
    'history_logs',
    'monthly_financial_snapshots',
    'financial_snapshots',
    'financial_records',
    'financials'
  ]).map(s => s.trim()).filter(Boolean);

  const outDir = path.join(
    backupRoot,
    process.env.FIRESTORE_BACKUP_TIMESTAMP || timestamp()
  );
  await fs.mkdir(outDir, { recursive: true });
  console.log(`📂 Saving read-only backup for ${projectId} in ${outDir}`);

  const counts = {};
  const checksums = {};

  for (const col of list) {
    process.stdout.write(`↪ ${col} …`);
    const docs = (await db.collection(col).get())
      .docs.map(d => ({ id: d.id, ...d.data() }));
    const fileName = `${col}.json`;
    const serialized = JSON.stringify(docs, null, 2);
    await fs.writeFile(path.join(outDir, fileName), serialized);
    counts[col] = docs.length;
    checksums[fileName] = crypto
      .createHash('sha256')
      .update(serialized)
      .digest('hex');
    console.log(` ${docs.length} docs`);
  }

  await fs.writeFile(
    path.join(outDir, 'manifest.json'),
    JSON.stringify({
      generated_at_utc: new Date().toISOString(),
      project_id: projectId,
      source: 'Firestore Admin SDK collection reads only',
      collections: counts,
      sha256: checksums,
      includes: 'Firestore documents only; not Auth users, Storage objects, Hosting, or Functions runtime state'
    }, null, 2)
  );

  console.log('✅ Backup complete');
  process.exit(0);
})().catch(err => {
  console.error('❌ Backup failed', err);
  process.exit(1);
});
