-- Local/test-only smoke tests for docs/v2-supabase-schema.sql.
-- Requires a Supabase-like auth.users table and auth.uid() function.
-- Covers Contract-scoped invoice references, uniqueness, CNY-to-HKD evidence,
-- three-type uploader submission, duplicate-file decisions, RLS, and dashboard parity.
-- The transaction rolls back all fixture data.

begin;

insert into auth.users (id) values
  ('00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-000000000002');

insert into public.profiles (id, display_name, email_snapshot, role) values
  ('00000000-0000-0000-0000-000000000001', 'Schema Admin', 'admin@example.test', 'admin'),
  ('00000000-0000-0000-0000-000000000002', 'Schema Uploader', 'uploader@example.test', 'uploader');

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000001', false);
set local role authenticated;

insert into public.exchange_rates (
  id, source_currency, target_currency, hkd_per_source_unit,
  rate_effective_date, retrieved_at, source_name, source_reference,
  confirmed_by_user_id, confirmed_at
) values (
  '00000000-0000-0000-0000-0000000000f0', 'CNY', 'HKD', 1.10000000,
  '2026-08-08', '2026-08-08T10:00:00+08', 'hkma_daily',
  'https://api.hkma.gov.hk/public/market-data-and-statistics/monthly-statistical-bulletin/er-ir/er-eeri-daily',
  '00000000-0000-0000-0000-000000000001', '2026-08-08T10:01:00+08'
);

insert into public.client_companies (id, code, name)
values ('00000000-0000-0000-0000-000000000010', 'TESTCO', 'Test Company');

insert into public.residents (id, resident_code, display_name)
values ('00000000-0000-0000-0000-000000000020', 'R-001', 'Test Resident');

insert into public.properties (id, property_code, name)
values ('00000000-0000-0000-0000-000000000030', 'P-001', 'Test Property');

insert into public.contracts (
  id, contract_number, client_company_id, property_id, resident_id,
  starts_on, billing_day, default_rent_minor, currency, status
) values (
  '00000000-0000-0000-0000-000000000040', 'D10156',
  '00000000-0000-0000-0000-000000000010',
  '00000000-0000-0000-0000-000000000030',
  '00000000-0000-0000-0000-000000000020',
  '2026-08-01', 1, 330000, 'HKD', 'active'
);

do $$
declare
  bad_contract_number_blocked boolean := false;
begin
  begin
    insert into public.contracts (
      contract_number, client_company_id, property_id, starts_on, currency, status
    ) values (
      'D1234',
      '00000000-0000-0000-0000-000000000010',
      '00000000-0000-0000-0000-000000000030',
      '2026-08-01', 'HKD', 'active'
    );
  exception when check_violation then
    bad_contract_number_blocked := true;
  end;

  if not bad_contract_number_blocked then
    raise exception 'invalid DXXXXX contract number was not blocked';
  end if;
end;
$$;

insert into public.occupancies (
  id, resident_id, property_id, contract_id, starts_on, status
) values (
  '00000000-0000-0000-0000-000000000050',
  '00000000-0000-0000-0000-000000000020',
  '00000000-0000-0000-0000-000000000030',
  '00000000-0000-0000-0000-000000000040',
  '2026-08-01', 'active'
);

insert into public.rent_charges (
  id, occupancy_id, contract_id, resident_id, client_company_id, property_id,
  reporting_month, coverage_start, coverage_end, expected_issue_date, due_date,
  amount_minor, currency, status, approved_at, approved_by_user_id
) values (
  '00000000-0000-0000-0000-000000000060',
  '00000000-0000-0000-0000-000000000050',
  '00000000-0000-0000-0000-000000000040',
  '00000000-0000-0000-0000-000000000020',
  '00000000-0000-0000-0000-000000000010',
  '00000000-0000-0000-0000-000000000030',
  '2026-08-01', '2026-08-01', '2026-08-31', '2026-08-01', '2026-08-15',
  330000, 'HKD', 'approved', '2026-08-01T00:00:00+08',
  '00000000-0000-0000-0000-000000000001'
);

insert into public.invoice_sequences (id, scope_key, name, prefix, contract_id)
values (
  '00000000-0000-0000-0000-000000000070', 'D10156', 'D10156 invoice sequence',
  'D10156-INV-Z',
  '00000000-0000-0000-0000-000000000040'
);

insert into public.financial_ledger (
  id, entry_type, reference_number, invoice_sequence_id, entry_date,
  amount_minor, currency, original_amount_minor, original_currency,
  status, source, submitted_by_user_id,
  submitted_by_label_snapshot, submitted_at, confirmed_by_user_id, confirmed_at
) values (
  '00000000-0000-0000-0000-000000000080', 'invoice', 'D10156-INV-Z004',
  '00000000-0000-0000-0000-000000000070', '2026-08-03',
  330000, 'HKD', 330000, 'HKD', 'confirmed', 'manual',
  '00000000-0000-0000-0000-000000000001', 'Schema Admin',
  '2026-08-03T09:00:00+08',
  '00000000-0000-0000-0000-000000000001', '2026-08-03T09:05:00+08'
);

insert into public.invoice_details (
  ledger_entry_id, issue_time_status, issued_at, due_at, invoice_status,
  client_company_id, resident_id, property_id, contract_id
) values (
  '00000000-0000-0000-0000-000000000080', 'known',
  '2026-08-03T09:05:00+08', '2026-08-15T23:59:59+08', 'issued',
  '00000000-0000-0000-0000-000000000010',
  '00000000-0000-0000-0000-000000000020',
  '00000000-0000-0000-0000-000000000030',
  '00000000-0000-0000-0000-000000000040'
);

insert into public.invoice_lines (
  id, invoice_ledger_entry_id, line_number, line_type, rent_charge_id,
  description, coverage_start, coverage_end, amount_minor, currency
) values (
  '00000000-0000-0000-0000-000000000081',
  '00000000-0000-0000-0000-000000000080', 1, 'rent',
  '00000000-0000-0000-0000-000000000060', 'August rent',
  '2026-08-01', '2026-08-31', 330000, 'HKD'
);

insert into public.payments (
  id, direction, reference_number, paid_at, amount_minor, currency,
  original_amount_minor, original_currency, status, source,
  submitted_by_user_id, submitted_by_label_snapshot, confirmed_by_user_id, confirmed_at
) values (
  '00000000-0000-0000-0000-000000000090', 'incoming', 'PAY-001',
  '2026-08-05T10:00:00+08', 100000, 'HKD', 100000, 'HKD', 'confirmed', 'manual',
  '00000000-0000-0000-0000-000000000001', 'Schema Admin',
  '00000000-0000-0000-0000-000000000001', '2026-08-05T10:05:00+08'
);

insert into public.payment_allocations (
  id, payment_id, rent_charge_id, invoice_ledger_entry_id,
  amount_minor, currency, allocated_by_user_id
) values (
  '00000000-0000-0000-0000-000000000091',
  '00000000-0000-0000-0000-000000000090',
  '00000000-0000-0000-0000-000000000060',
  '00000000-0000-0000-0000-000000000080',
  100000, 'HKD', '00000000-0000-0000-0000-000000000001'
);

set constraints all immediate;
set constraints all deferred;

do $$
declare
  metric record;
begin
  select * into metric
  from public.get_rent_dashboard(
    '2026-08-01',
    '2026-08-31',
    '2026-08-08T23:59:59+08'
  );

  if metric.receivable_minor <> 330000
     or metric.issued_rent_minor <> 330000
     or metric.received_minor <> 100000
     or metric.outstanding_minor <> 230000
     or metric.receivable_minor <> metric.received_minor + metric.outstanding_minor then
    raise exception 'dashboard reconciliation smoke test failed: %', row_to_json(metric);
  end if;
end;
$$;

do $$
declare
  metric record;
begin
  select * into metric
  from public.get_rent_dashboard(
    '2026-08-01',
    '2026-08-31',
    '2026-08-01T23:59:59+08'
  );

  if metric.receivable_minor <> 330000
     or metric.issued_rent_minor <> 0
     or metric.received_minor <> 0
     or metric.outstanding_minor <> 330000 then
    raise exception 'August 1 cutoff incorrectly counts future invoices/payments: %', row_to_json(metric);
  end if;
end;
$$;

do $$
declare
  duplicate_blocked boolean := false;
begin
  begin
    insert into public.financial_ledger (
      entry_type, reference_number, invoice_sequence_id, entry_date,
      amount_minor, currency, original_amount_minor, original_currency,
      status, source, submitted_by_user_id,
      submitted_by_label_snapshot, confirmed_by_user_id
    ) values (
      'invoice', 'D10156-INV-Z004', '00000000-0000-0000-0000-000000000070', '2026-08-04',
      330000, 'HKD', 330000, 'HKD', 'confirmed', 'manual',
      '00000000-0000-0000-0000-000000000001', 'Schema Admin',
      '00000000-0000-0000-0000-000000000001'
    );
  exception when unique_violation then
    duplicate_blocked := true;
  end;

  if not duplicate_blocked then
    raise exception 'duplicate invoice reference was not blocked';
  end if;
end;
$$;

do $$
declare
  mismatched_contract_blocked boolean := false;
begin
  begin
    insert into public.financial_ledger (
      entry_type, reference_number, invoice_sequence_id, entry_date,
      amount_minor, currency, original_amount_minor, original_currency,
      status, source, submitted_by_user_id,
      submitted_by_label_snapshot, confirmed_by_user_id
    ) values (
      'invoice', 'D99999-INV-Z005',
      '00000000-0000-0000-0000-000000000070', '2026-08-04',
      330000, 'HKD', 330000, 'HKD', 'confirmed', 'manual',
      '00000000-0000-0000-0000-000000000001', 'Schema Admin',
      '00000000-0000-0000-0000-000000000001'
    );
  exception when check_violation or raise_exception then
    mismatched_contract_blocked := true;
  end;

  if not mismatched_contract_blocked then
    raise exception 'invoice reference with the wrong contract prefix was not blocked';
  end if;
end;
$$;

insert into public.invoice_issuance_reminders (
  id, rent_charge_id, invoice_sequence_id, reminder_due_at,
  suggested_reference_number, status
) values (
  '00000000-0000-0000-0000-0000000000a0',
  '00000000-0000-0000-0000-000000000060',
  '00000000-0000-0000-0000-000000000070',
  '2026-08-01T09:00:00+08', 'D10156-INV-Z005', 'due'
);

do $$
begin
  if (select count(*) from public.financial_ledger where entry_type = 'invoice') <> 1 then
    raise exception 'reminder created or counted an invoice';
  end if;
end;
$$;

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000002', false);

insert into public.upload_batches (
  id, entry_type, status, submitted_by_user_id, submitted_by_label_snapshot
) values (
  '00000000-0000-0000-0000-0000000000b0', 'deposit', 'draft',
  '00000000-0000-0000-0000-000000000002', 'Schema Uploader'
);

insert into public.quick_upload_submissions (
  id, upload_batch_id, entry_type, reference_number, entry_date,
  amount_minor, currency, original_amount_minor, original_currency,
  submitted_by_user_id,
  submitted_by_label_snapshot, status, idempotency_key
) values (
  '00000000-0000-0000-0000-0000000000b1',
  '00000000-0000-0000-0000-0000000000b0', 'deposit', 'DEP-001',
  '2026-08-08', 50000, 'HKD', 50000, 'HKD',
  '00000000-0000-0000-0000-000000000002', 'Schema Uploader',
  'pending_review', 'deposit-001'
);

insert into public.upload_batches (
  id, entry_type, status, submitted_by_user_id, submitted_by_label_snapshot
) values (
  '00000000-0000-0000-0000-0000000000b2', 'utility_payment', 'draft',
  '00000000-0000-0000-0000-000000000002', 'Schema Uploader'
);

insert into public.quick_upload_submissions (
  id, upload_batch_id, entry_type, reference_number, entry_date,
  amount_minor, currency, original_amount_minor, original_currency, fx_rate_id,
  remarks, submitted_by_user_id, submitted_by_label_snapshot, status, idempotency_key
) values (
  '00000000-0000-0000-0000-0000000000b3',
  '00000000-0000-0000-0000-0000000000b2', 'utility_payment', 'UT-CN-001',
  '2026-08-08', 11000, 'HKD', 10000, 'CNY',
  '00000000-0000-0000-0000-0000000000f0',
  'Original CNY 100.00 x 1.10000000 = HKD 110.00; HKMA 2026-08-08',
  '00000000-0000-0000-0000-000000000002', 'Schema Uploader',
  'pending_review', 'utility-cny-001'
);

insert into public.upload_batches (
  id, entry_type, status, submitted_by_user_id, submitted_by_label_snapshot
) values (
  '00000000-0000-0000-0000-0000000000b5', 'invoice', 'draft',
  '00000000-0000-0000-0000-000000000002', 'Schema Uploader'
);

insert into public.quick_upload_submissions (
  id, upload_batch_id, entry_type, invoice_sequence_id, reference_number, entry_date,
  amount_minor, currency, original_amount_minor, original_currency,
  submitted_by_user_id, submitted_by_label_snapshot, status, idempotency_key
) values (
  '00000000-0000-0000-0000-0000000000b6',
  '00000000-0000-0000-0000-0000000000b5', 'invoice',
  '00000000-0000-0000-0000-000000000070',
  'D10156-INV-Z006', '2026-08-08', 330000, 'HKD', 330000, 'HKD',
  '00000000-0000-0000-0000-000000000002', 'Schema Uploader',
  'pending_review', 'invoice-001'
);

do $$
declare
  bad_invoice_submission_blocked boolean := false;
begin
  begin
    insert into public.quick_upload_submissions (
      upload_batch_id, entry_type, invoice_sequence_id, reference_number, entry_date,
      amount_minor, currency, original_amount_minor, original_currency,
      submitted_by_user_id, submitted_by_label_snapshot, status, idempotency_key
    ) values (
      '00000000-0000-0000-0000-0000000000b5', 'invoice',
      '00000000-0000-0000-0000-000000000070',
      'D99999-INV-Z007', '2026-08-08', 330000, 'HKD', 330000, 'HKD',
      '00000000-0000-0000-0000-000000000002', 'Schema Uploader',
      'pending_review', 'invoice-invalid-contract'
    );
  exception when check_violation or raise_exception then
    bad_invoice_submission_blocked := true;
  end;

  if not bad_invoice_submission_blocked then
    raise exception 'pending invoice upload with the wrong contract prefix was not blocked';
  end if;
end;
$$;

do $$
declare
  wrong_conversion_blocked boolean := false;
begin
  begin
    insert into public.quick_upload_submissions (
      upload_batch_id, entry_type, reference_number, entry_date,
      amount_minor, currency, original_amount_minor, original_currency, fx_rate_id,
      remarks, submitted_by_user_id, submitted_by_label_snapshot, status, idempotency_key
    ) values (
      '00000000-0000-0000-0000-0000000000b2', 'utility_payment', 'UT-CN-002',
      '2026-08-08', 10999, 'HKD', 10000, 'CNY',
      '00000000-0000-0000-0000-0000000000f0',
      'Original CNY 100.00 at 1.10000000',
      '00000000-0000-0000-0000-000000000002', 'Schema Uploader',
      'pending_review', 'utility-cny-invalid'
    );
  exception when check_violation or raise_exception then
    wrong_conversion_blocked := true;
  end;

  if not wrong_conversion_blocked then
    raise exception 'incorrect CNY to HKD conversion was not blocked';
  end if;
end;
$$;

insert into public.attachments (
  id, storage_path, original_filename, mime_type, byte_size, sha256,
  document_kind, scan_status, submitted_by_user_id
) values
  (
    '00000000-0000-0000-0000-0000000000c0', 'schema-uploader/original-utility.png',
    'original-utility.png', 'image/png', 1000,
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    'utility_bill', 'clean', '00000000-0000-0000-0000-000000000002'
  ),
  (
    '00000000-0000-0000-0000-0000000000c1', 'schema-uploader/duplicate-utility.png',
    'duplicate-utility.png', 'image/png', 1000,
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    'utility_bill', 'clean', '00000000-0000-0000-0000-000000000002'
  );

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000001', false);

insert into public.upload_duplicate_reviews (
  id, submission_id, candidate_attachment_id, match_type,
  match_evidence, decision
) values (
  '00000000-0000-0000-0000-0000000000d0',
  '00000000-0000-0000-0000-0000000000b3',
  '00000000-0000-0000-0000-0000000000c0',
  'exact_file_hash',
  '{"sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}'::jsonb,
  'pending'
);

select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000002', false);

do $$
declare
  missing_note_blocked boolean := false;
begin
  begin
    update public.upload_duplicate_reviews
       set decision = 'replace_with_new_version',
           decided_by_user_id = '00000000-0000-0000-0000-000000000002',
           decided_at = now()
     where id = '00000000-0000-0000-0000-0000000000d0';
  exception when check_violation or raise_exception then
    missing_note_blocked := true;
  end;

  if not missing_note_blocked then
    raise exception 'duplicate replacement decision without a note was not blocked';
  end if;
end;
$$;

update public.upload_duplicate_reviews
   set decision = 'replace_with_new_version',
       decided_by_user_id = '00000000-0000-0000-0000-000000000002',
       decided_at = now(),
       decision_note = 'Use the newly uploaded scan as a new attachment version.'
 where id = '00000000-0000-0000-0000-0000000000d0';

do $$
begin
  if (select count(*) from public.attachments where sha256 = repeat('a', 64)) <> 2 then
    raise exception 'duplicate decision overwrote or deleted immutable attachment evidence';
  end if;
  if not exists (
    select 1
    from public.upload_duplicate_reviews
    where id = '00000000-0000-0000-0000-0000000000d0'
      and decision = 'replace_with_new_version'
      and decided_by_user_id = '00000000-0000-0000-0000-000000000002'
  ) then
    raise exception 'uploader duplicate decision was not recorded';
  end if;
end;
$$;

do $$
begin
  if (select count(*) from public.financial_ledger) <> 0 then
    raise exception 'uploader can read admin-only Financial Ledger rows';
  end if;
  if (select count(*) from public.quick_upload_submissions) <> 3 then
    raise exception 'uploader cannot read their own Quick Upload submission';
  end if;
end;
$$;

rollback;
