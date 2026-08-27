# Dormitory App v2 開發規則

## 版本邊界

- upstream `main` 與 `/Users/kazaf/Documents/港舍系統-update` 是 legacy baseline，只作唯讀參考。
- 本目錄 `/Users/kazaf/Documents/港舍系統-update-v2`、branch `codex/v2-data-structure` 是 v2 唯一開發位置。
- v2 未完成 test plan、驗收和使用者發布批准前，不得 merge 或 push 到 `main`，不得 deploy。

## Firebase 生產資料安全

- 本地 development、migration rehearsal 和自動化測試只可使用 Firebase Emulator 或獨立 test project。
- 不得在 production Firestore 建立、改寫、覆蓋、更新或刪除資料；不得在 production 執行 seed 或測試腳本。
- production migration 需要明確的欄位 mapping、完整 backup、rollback plan、驗收證據和使用者批准。
- Web SDK config 不是 server secret；service-account JSON、private token 和管理員憑證不可提交。

## 測試先行

- v2 產品範圍與 release gates 以 `v2PRD.md` 為準；業務詞彙以 `CONTEXT.md` 為準。
- 重大資料結構或 KPI 變更前，先更新 `docs/v2-data-structure-plan.md` 的 test plan 和 acceptance criteria。
- 驗收至少包含：資料讀取 parity、`應收 = 已收 + 未收`、完整 timestamp scope 的 `應收 = 已開票 + 未開票`、legacy `issuance_unknown` 分拆、cutoff date、跨月、押金排除，以及 legacy record 相容性。
- 測試完成前，v2 只視為 development worktree，不視為可發布版本。

## Legacy invoice history

- `is_issued` 只代表目前旗標，不能冒充歷史開票時間。
- v2 應以明確的 `issued_at`、`paid_at`、coverage period 和 status 建立可追溯的租金 ledger。
- 舊資料缺少真實 `issued_at` 時不得自行猜測；保留原值並標記 `legacy_review_required` 或進入人工覆核清單。
