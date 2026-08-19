-- Local/test-only smoke tests for docs/v2-supabase-schema.sql.
-- Requires a Supabase-like auth.users table and auth.uid() function.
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
  '00000000-0000-0000-0000-000000000040', 'C-001',
  '00000000-0000-0000-0000-000000000010',
  '00000000-0000-0000-0000-000000000030',
  '00000000-0000-0000-0000-000000000020',
  '2026-08-01', 1, 330000, 'HKD', 'active'
);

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

insert into public.invoice_sequences (id, scope_key, name, client_company_id)
values (
  '00000000-0000-0000-0000-000000000070', 'TESTCO-2026', 'Test Company 2026',
  '00000000-0000-0000-0000-000000000010'
);

insert into public.financial_ledger (
  id, entry_type, reference_number, invoice_sequence_id, entry_date,
  amount_minor, currency, status, source, submitted_by_user_id,
  submitted_by_label_snapshot, submitted_at, confirmed_by_user_id, confirmed_at
) values (
  '00000000-0000-0000-0000-000000000080', 'invoice', 'Z004',
  '00000000-0000-0000-0000-000000000070', '2026-08-03',
  330000, 'HKD', 'confirmed', 'manual',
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
  id, direction, reference_number, paid_at, amount_minor, currency, status, source,
  submitted_by_user_id, submitted_by_label_snapshot, confirmed_by_user_id, confirmed_at
) values (
  '00000000-0000-0000-0000-000000000090', 'incoming', 'PAY-001',
  '2026-08-05T10:00:00+08', 100000, 'HKD', 'confirmed', 'manual',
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
      amount_minor, currency, status, source, submitted_by_user_id,
      submitted_by_label_snapshot, confirmed_by_user_id
    ) values (
      'invoice', ' z004 ', '00000000-0000-0000-0000-000000000070', '2026-08-04',
      330000, 'HKD', 'confirmed', 'manual',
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

insert into public.invoice_issuance_reminders (
  id, rent_charge_id, invoice_sequence_id, reminder_due_at,
  suggested_reference_number, status
) values (
  '00000000-0000-0000-0000-0000000000a0',
  '00000000-0000-0000-0000-000000000060',
  '00000000-0000-0000-0000-000000000070',
  '2026-08-01T09:00:00+08', 'Z005', 'due'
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
  amount_minor, currency, submitted_by_user_id,
  submitted_by_label_snapshot, status, idempotency_key
) values (
  '00000000-0000-0000-0000-0000000000b1',
  '00000000-0000-0000-0000-0000000000b0', 'deposit', 'DEP-001',
  '2026-08-08', 50000, 'HKD',
  '00000000-0000-0000-0000-000000000002', 'Schema Uploader',
  'pending_review', 'deposit-001'
);

do $$
begin
  if (select count(*) from public.financial_ledger) <> 0 then
    raise exception 'uploader can read admin-only Financial Ledger rows';
  end if;
  if (select count(*) from public.quick_upload_submissions) <> 1 then
    raise exception 'uploader cannot read their own Quick Upload submission';
  end if;
end;
$$;

rollback;
