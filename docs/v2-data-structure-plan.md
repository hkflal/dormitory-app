# v2 資料結構與租金 KPI 計畫

狀態：只完成設計與隔離工作區建立；尚未執行 production migration，也尚未把 v2 deploy。

完整產品範圍、分階段驗收和 release gates 以根目錄 `v2PRD.md` 為準；本文件保留作租金 KPI 與資料結構的初始技術說明。

## 目標

把租金 KPI 建立在可追溯但彼此分離的 `rent_charges`、Financial Ledger invoice entries、`payments` 和 `payment_allocations` 上，讓 dashboard、Invoice Detail、租盤明細和 Payment Details 使用同一個 cutoff contract。

## Legacy baseline

- `main` 與 `/Users/kazaf/Documents/港舍系統-update` 保留原有資料和行為，作為 parity 對照。
- legacy invoice 可能只有 `is_issued`，沒有真實的 `issued_at`；不可從目前旗標倒推歷史開票日。
- 舊資料的未知開票時間要保留原值，並標記為 `legacy_review_required`，不能用推測日期補齊。

## v2 建議結構

以下是產品層的 proposed structure，仍需在 Stage 3 field audit 後才可 schema freeze。P0 的 admin Financial Ledger 只包含 `invoice`、`deposit`、`utility_payment` 三類，不冒充完整會計總帳。

```mermaid
flowchart LR
    O["Occupancy / contract schedule"] --> C["Rent charge"]
    C --> R["Invoice issuance reminder"]
    R -->|"human confirms"| L["Financial ledger entry: invoice"]
    Q["Authenticated quick upload submission"] -->|"validate and confirm"| L
    Q -->|"validate and confirm"| D["Financial ledger entry: deposit or utility payment"]
    L --> A["Attachment"]
    D --> A
    L --> F["Invoice anomaly"]
    P["Payment"] --> PA["Payment allocation"]
    PA --> C
    PA --> L
```

### Source-of-truth boundaries

- `rent_charges` 表示某個 coverage period 的應收租金，與有沒有開 invoice 分開。
- `financial_ledger` 是 admin 可見的 confirmed financial register；P0 entry type 只有 `invoice`、`deposit`、`utility_payment`。
- Invoice Detail 讀取同一筆 `financial_ledger` invoice entry 及其 type-specific fields，不維護另一份 reference/date/amount source。
- `payments` 與 `payment_allocations` 仍是獨立實體，因為「收到款項」不能由 invoice 或 ledger row 自己推測。
- `invoice_issuance_reminders` 只提醒人手開票，不建立 draft invoice、不預留 invoice record，也不改 dashboard issued amount。
- `invoice_anomalies` 保存偵測與人工覆核歷史；unflag 是狀態轉換，不是刪除 evidence。
- `quick_upload_submissions` 是 authenticated staging record；只有確認後才可建立或更新 `financial_ledger`。
- `attachments` 以 SHA-256、metadata 和 business links 保存文件，不再散落成多組 URL 欄位。

### `financial_ledger`

每一個 confirmed entry 的共同欄位：

| Field | Meaning |
| --- | --- |
| `id` | Immutable system ID |
| `type` | `invoice`, `deposit`, or `utility_payment` |
| `reference_number` | Human-facing reference; invoice type 時即 invoice number |
| `normalized_reference_number` | 用於 uniqueness 與 duplicate matching 的正規化值 |
| `entry_date` | UI 的 `date`；invoice 對應 issue date、deposit 對應主要 document/transaction date、utility payment 對應 payment date，同時保留 type-specific timestamps |
| `submitted_by_user_id` | UI 的 `by_who`；由登入帳戶自動填入並保持 immutable |
| `submitted_by_label_snapshot` | 提交當刻的 readable display name/email，供 table/export 核對 |
| `submitted_at` | Authenticated user 提交或上傳的時間 |
| `amount_minor` | Integer minor units |
| `currency` | Canonical currency，P0 固定 `HKD` |
| `original_amount_minor`, `original_currency` | 上載文件原額；P0 只接受 `HKD` 或 `CNY`（UI 可顯示 RMB） |
| `fx_rate_id` | CNY 文件必填，連到已確認的 CNY→HKD rate evidence；HKD 文件為空 |
| `remarks` | Human-entered notes |
| `status` | `confirmed`, `void`, or `superseded`; unconfirmed data 留在 submission |
| `attachment_ids` | Linked supporting files |
| `source` | `manual`, `quick_upload`, or `legacy_migration` |
| `legacy_source`, `legacy_id`, `migration_version` | Migration traceability |
| `created_at`, `confirmed_at`, `confirmed_by_user_id` | Ledger confirmation audit；可與 submitter 不同 |
| `updated_at`, `updated_by_user_id`, `version` | Edit audit and optimistic concurrency |

Type-specific detail：

- `invoice`: `sequence_scope`, `coverage_start`, `coverage_end`, `issued_at`, `due_at`, `invoice_status`, related resident/company/property/contract IDs。
- `deposit`: deposit purpose、held/paid/returned status，以及 resident/company/property/contract links。
- `utility_payment`: property、utility type、provider、billing period、paid/due dates。

`submitted_by_user_id` / `by_who` 不可 inline edit。直接 edit `reference_number`、`type`、`amount_minor` 或 type-specific dates 時，必須重新驗證 uniqueness/anomaly rules，並留下完整 before/after audit。刪除不屬於 P0 table 操作；錯誤 row 使用 `void` 或 `superseded`。

### Invoice uniqueness and human issuance

- 每份 Contract 擁有一個 Invoice Sequence Scope。合約號碼固定 `D` 加五位數，例如 `D10156`；invoice reference 固定 `{contract_number}-INV-Z{三位數}`，例如 `D10156-INV-Z001`。
- Invoice uniqueness 由 `(invoice_sequence_id, normalized_reference_number)` 定義；另保存數字序號供 gap detection。
- 若採用 proposed Supabase/PostgreSQL schema，`financial_ledger` 的 partial unique index 會在確認 transaction 內原子保留 `(invoice_sequence_id, normalized_reference_number)`；不另設一份可漂移的 registry table。若最終仍用 Firestore，才需要等價的 transaction registry document。
- 號碼正規化只處理大小寫、首尾空白和已批准的分隔符規則，不可把兩個原本不同的號碼誤合併。
- Reminder 可建議 next expected number 和開票日期，但只有人按下確認後才會建立 `financial_ledger` invoice entry。
- Historical auto-generated invoices 保留 provenance，不會因關閉 automation 而刪除。

### Invoice anomaly review

`invoice_anomalies` 每個 document 代表一個 invoice 的一個 rule result：

- `invoice_id`, `rule_code`, `rule_version`, `severity`。
- `observed_value`, `expected_context`, `detected_at`。
- `status`: `open`, `resolved`, `accepted_exception`, `false_positive`。
- `reviewed_by_user_id`, `reviewed_at`, `review_note`。
- `reopened_at`，當 invoice 改動後同一 anomaly 再次成立。

P0 rules：

- duplicate reference number 或高度相似 business duplicate；
- sequence gap，例如同一 `D10156` scope 由 `D10156-INV-Z004` 跳到 `D10156-INV-Z006`，且沒有 void/reserved/explanation；
- amount outlier，例如 expected/previous amount 約 `$3,300`，新值變成 `$300`；threshold 必須 configurable；
- coverage date gap、overlap、start-after-end 或 period length 不符合 schedule；
- 缺少 reference/date/submitted-by identity/type/amount/currency 或必要關聯 ID；
- ledger entry 與 invoice detail 的 reference、date、amount 或 status 不一致。

系統只 flag，不自動修改 invoice。只有人手覆核可以 close/unflag，並且必須保留 review history；若 underlying data 之後再次觸發 rule，anomaly 可以 reopen。

### Quick upload staging

`quick_upload_submissions` 保存：

- `reference_number`, `entry_date`, `type`, `amount_minor`, `currency`, `remarks`；
- canonical `amount_minor/currency=HKD`，以及 source document 的 `original_amount_minor/original_currency`；
- CNY 文件的 rate evidence：HKD per CNY、effective date、retrieved time、source reference 和 confirmer；remarks 顯示原 CNY 金額、rate 與 HKD 結果；
- Auth 自動填入的 `submitted_by_user_id`、readable label snapshot 和 submit time；
- optional attachment、file hash、extraction suggestions 和 validation results；
- `status`: `draft`, `pending_review`, `confirmed`, `rejected`；
- submitter、reviewer、timestamps 和 idempotency key。

QR code 只包含 Quick Upload route，不包含 token、帳戶或 business data。登入後回到同一頁；一般 authenticated uploader 提交 `pending_review`，只有有權限的 admin/finance confirmer 可以 transactionally 建立 ledger entry。Admin 自己提交時也要經 final confirmation。

所有 authenticated uploader 都可提交 `invoice`、`deposit`、`utility_payment`。若 SHA-256 或 business key 命中重複，畫面必須要求 user 選擇取消、沿用現有附件、申請新附件版本，或確認為另一筆合法紀錄。所謂「replace」不會 overwrite：新檔案建立新 attachment row，舊檔保留並以 supersede link 串起。

P0 報表基準貨幣固定 HKD。Production 自動換算優先使用 HKMA daily CNY rate，取不晚於香港上載日期的最新 available effective date。Google Finance 只可作人工 cross-check；未確認商業資料使用權前，不建立自動抓取或保存 feed 的流程。

### Monthly reporting read model

以「月份 + cutoff」產生一致的 read model：

- `receivable`: 該月份應收租金，含預計入住員工，但排除不屬於租金的事項。
- `issued`: `financial_ledger` 中 type=`invoice`、在 cutoff 前有真實 `issued_at`，並且對應該月份 rent charge 的金額。
- `received`: `payments` 經 `payment_allocations` 在 cutoff 前實際分配到該月份 rent charge 的金額。
- `outstanding`: `receivable - received`。
- `issued_unpaid`: 已開票但尚未收款，作為未收的拆分，不另造一筆總額。

KPI 不使用四個彼此獨立的查詢結果。必須由同一批已分類的 ledger rows 彙總，並驗證：

`receivable = received + outstanding`

若 dashboard 同時顯示「已開票／未開票」，則另驗證：

`receivable = issued + not_issued + issuance_unknown_legacy`

完整 timestamp scope 的 `issuance_unknown_legacy = 0`，才可簡化成 `receivable = issued + not_issued`。

兩組總和都必須以分為最小單位計算，顯示時才格式化小數。

## Test plan（實作前）

1. 以 production read-only backup 的匿名化 fixture 建立 Emulator/test-project dataset；不把 raw production JSON 接到自動化測試。
2. 測試同一月份：全部未開票、部分開票、全部開票、部分已收、全部已收。
3. 測試 cutoff date：八月一日不應自動代表八月全月已開票；只有真實 `issued_at <= cutoff` 才算已開票。
4. 測試 payment date、Payment Allocation、status 和部分付款，確認已收與未收互斥且總和守恆。
5. 測試押金、管理費和跨月 coverage 不會錯放進租金應收。
6. 對 legacy rows 做 parity report：保留原 document ID、原始金額和原始 `is_issued`；缺少歷史日期的 row 進入覆核清單。
7. 測試 dashboard、租盤明細、payment details 使用同一個 reporting service，並比較同月份總數。
8. 測試 invoice uniqueness transaction、並發建立相同 reference、sequence gap、amount outlier、date misalignment、人工 resolve/reopen。
9. 測試 Financial Ledger inline edit 的 validation、version conflict、audit history，以及 invoice detail/dashboard reconciliation。
10. 測試 QR route 不含 credential；未登入會先進 Auth，非 admin submission 只進 pending review，確認後才建立一筆 ledger entry。
11. 測試 Quick Upload retry idempotency、file hash duplicate 和同一 reference duplicate。
12. 測試 `D10156` 只能建立 `D10156-INV-Z001` 類型 reference，跨合約 prefix 與不符合三位序號的 reference 均被拒絕。
13. 測試 CNY 原額、HKD per CNY rate、HKD rounding、rate effective date 和 remarks；錯誤換算不能進 pending review 或 confirmed ledger。
14. 測試 uploader 可提交三種 P0 type；duplicate decision 必須由 user 明確選擇，而且 replacement 仍保留舊 attachment evidence。

## Acceptance criteria

- production Firestore 在開發和測試期間沒有任何 write；所有測試可在 Emulator 或獨立 test project 重現。
- dashboard 的已收與未收相加，恆等於同一 cutoff 下的應收；金額差異以分計算時為 0。
- 已開票金額只包含 cutoff 前有真實 `issued_at` 的租金，不能因月份開始或目前 `is_issued` 旗標而預先全開票。
- 租盤明細、payment details、dashboard 對相同月份和 cutoff 顯示相同的應收總額，差異可由明確 scope（租金／押金／管理費）解釋。
- migration 可重跑且不重複建立 ledger；每筆新資料可追溯到 legacy document ID。
- 同一 invoice sequence scope 不能存在兩筆 confirmed invoice 使用相同 normalized reference。
- 每份合約只有一個 sequence；Contract `D10156` 的 invoice 必須符合 `D10156-INV-Z999` pattern。
- Dashboard/ledger/export 的 canonical money 只有 HKD；CNY source document 保留原額和 rate evidence，換算差一分也不能確認。
- Reminder 到期只顯示通知；在 human confirm 前，invoice count、issued amount 和 ledger row count都不增加。
- 所有 open invoice anomaly 都可 drill down；human unflag 必須有 reviewer、時間和 note，history 不可消失。
- Financial Ledger、Invoice Detail 和 dashboard 對相同 filter/cutoff 的 reference、date、amount 和聚合結果差異為 0。
- Admin table edit 發生 version conflict 時不可覆蓋另一人的修改。
- 未取得使用者批准前，不 merge/push `main`，不 deploy，不執行 production migration。
