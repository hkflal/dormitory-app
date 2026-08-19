# v2 資料結構與租金 KPI 計畫

狀態：只完成設計與隔離工作區建立；尚未執行 production migration，也尚未把 v2 deploy。

完整產品範圍、分階段驗收和 release gates 以根目錄 `v2PRD.md` 為準；本文件保留作租金 KPI 與資料結構的初始技術說明。

## 目標

把租金的「應收、已開票、已收、未收」變成同一份可追溯的月度 ledger，讓 dashboard、租盤明細和 payment details 使用同一個 cutoff contract。

## Legacy baseline

- `main` 與 `/Users/kazaf/Documents/港舍系統-update` 保留原有資料和行為，作為 parity 對照。
- legacy invoice 可能只有 `is_issued`，沒有真實的 `issued_at`；不可從目前旗標倒推歷史開票日。
- 舊資料的未知開票時間要保留原值，並標記為 `legacy_review_required`，不能用推測日期補齊。

## v2 建議結構

### Invoice / rent ledger

每筆租金事項保留 legacy document ID，並逐步具備：

- `kind`: `rent`、`deposit`、`management_fee` 等明確類型。
- `coverage_start`、`coverage_end`: 這筆款項實際涵蓋的期間。
- `amount_total`、`currency`: 金額與幣別，避免從顯示文字或多個舊欄位猜值。
- `issued_at`: 真實開票時間；未知時為空並標記覆核狀態。
- `paid_at`: 真實收款時間；未收款時為空。
- `status`: `draft`、`issued`、`partially_paid`、`paid`、`void`。
- `legacy_id`、`source_version`、`legacy_review_required`: migration traceability。

### Monthly reporting read model

以「月份 + cutoff」產生一致的 read model：

- `receivable`: 該月份應收租金，含預計入住員工，但排除不屬於租金的事項。
- `issued`: 在 cutoff 前有真實 `issued_at` 的租金。
- `received`: 在 cutoff 前實際收款的租金。
- `outstanding`: `receivable - received`。
- `issued_unpaid`: 已開票但尚未收款，作為未收的拆分，不另造一筆總額。

KPI 不使用四個彼此獨立的查詢結果。必須由同一批已分類的 ledger rows 彙總，並驗證：

`receivable = received + outstanding`

若 dashboard 同時顯示「已開票／未開票」，則另驗證：

`receivable = issued + not_issued`

兩組總和都必須以分為最小單位計算，顯示時才格式化小數。

## Test plan（實作前）

1. 以 production read-only backup 的匿名化 fixture 建立 Emulator/test-project dataset；不把 raw production JSON 接到自動化測試。
2. 測試同一月份：全部未開票、部分開票、全部開票、部分已收、全部已收。
3. 測試 cutoff date：八月一日不應自動代表八月全月已開票；只有真實 `issued_at <= cutoff` 才算已開票。
4. 測試 `paid_at`、`status` 和部分付款，確認已收與未收互斥且總和守恆。
5. 測試押金、管理費和跨月 coverage 不會錯放進租金應收。
6. 對 legacy rows 做 parity report：保留原 document ID、原始金額和原始 `is_issued`；缺少歷史日期的 row 進入覆核清單。
7. 測試 dashboard、租盤明細、payment details 使用同一個 reporting service，並比較同月份總數。

## Acceptance criteria

- production Firestore 在開發和測試期間沒有任何 write；所有測試可在 Emulator 或獨立 test project 重現。
- dashboard 的已收與未收相加，恆等於同一 cutoff 下的應收；金額差異以分計算時為 0。
- 已開票金額只包含 cutoff 前有真實 `issued_at` 的租金，不能因月份開始或目前 `is_issued` 旗標而預先全開票。
- 租盤明細、payment details、dashboard 對相同月份和 cutoff 顯示相同的應收總額，差異可由明確 scope（租金／押金／管理費）解釋。
- migration 可重跑且不重複建立 ledger；每筆新資料可追溯到 legacy document ID。
- 未取得使用者批准前，不 merge/push `main`，不 deploy，不執行 production migration。
