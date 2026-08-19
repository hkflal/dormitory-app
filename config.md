# Dormitory App v2 設定與版本邊界

## Source of truth

- GitHub repo：[hkflal/dormitory-app](https://github.com/hkflal/dormitory-app.git)
- Legacy baseline：upstream `main`、`/Users/kazaf/Documents/港舍系統-update`
- v2 worktree：`/Users/kazaf/Documents/港舍系統-update-v2`
- v2 branch：`codex/v2-data-structure`
- Firebase project：`dormitory-management-6c1a5`
- Product requirements：`v2PRD.md`
- Domain glossary：`CONTEXT.md`

## Firebase Web SDK

```js
const firebaseConfig = {
  apiKey: "AIzaSyDPbwDZ2a0cgbRoRZiuoO2Ywh5vq4xKGFo",
  authDomain: "dormitory-management-6c1a5.firebaseapp.com",
  projectId: "dormitory-management-6c1a5",
  storageBucket: "dormitory-management-6c1a5.firebasestorage.app",
  messagingSenderId: "600480501319",
  appId: "1:600480501319:web:eb1350c03dbcba3cbeeb62",
  measurementId: "G-GG7YB73731"
};
```

這些是前端設定，不是 server credentials。不要提交 service-account JSON、private token 或其他管理員憑證。

## Backup scope

今日 backup 只讀取 production Firestore，不會寫入 Firebase。範圍應涵蓋應用程式使用的 collections：

`employees`, `properties`, `invoices`, `contracts`, `contract_documents`, `maintenance`, `history_logs`, `monthly_financial_snapshots`, `financial_snapshots`, `financial_records`。

Raw production JSON 應保存在 source tree 外，並以 manifest、文件數量和 SHA-256 留下可核對記錄，不提交 Git。Firebase Auth users、Storage objects、Hosting 與 Functions runtime state 不包含在這份 Firestore backup 內。

## 已驗證的今日 backup

- 日期（Asia/Shanghai）：2026-08-19
- 目錄：`/Users/kazaf/Documents/港舍系統-backups/2026-08-19T11-57-49+0800`
- Manifest：`/Users/kazaf/Documents/港舍系統-backups/2026-08-19T11-57-49+0800/manifest.json`
- 驗證結果：11 個 collection JSON 的文件數量和 SHA-256 全部通過。
