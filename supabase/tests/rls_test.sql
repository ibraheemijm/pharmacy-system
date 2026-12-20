-- Run after 0001_init.sql on a DB with a stub/real `auth` schema. Aborts on first failure.
\set ON_ERROR_STOP on
insert into auth.users(id) values ('00000000-0000-0000-0000-0000000000a1'),('00000000-0000-0000-0000-0000000000b2'),('00000000-0000-0000-0000-0000000000c3');
insert into app_members(user_id, role) values
  ('00000000-0000-0000-0000-0000000000a1','device'),
  ('00000000-0000-0000-0000-0000000000b2','owner');

create or replace function expect_fail(q text) returns void language plpgsql as $$
begin
  begin execute q; exception when others then return; end;
  raise exception 'expected failure but succeeded: %', q;
end $$;
grant execute on function expect_fail(text) to authenticated;

-- device writes
set role authenticated; set request.uid = '00000000-0000-0000-0000-0000000000a1';
insert into suppliers(id, created_at, updated_at, name) values ('11111111-1111-1111-1111-111111111111', now(), now(), 'S1');
update suppliers set name = 'S1b' where id = '11111111-1111-1111-1111-111111111111';
do $$ begin
  if (select server_updated_at from suppliers) is null then raise exception 'no server ts'; end if;
  if (select count(*) from suppliers) <> 1 then raise exception 'device cannot read'; end if;
end $$;
insert into customers(id, created_at, updated_at, name) values ('22222222-2222-2222-2222-222222222222', now(), now(), 'C');
insert into customer_ledger(id, created_at, customer_id, type, amount) values ('33333333-3333-3333-3333-333333333333', now(), '22222222-2222-2222-2222-222222222222', 'invoice', 100);
-- append-only: no update, idempotent re-insert is the client's job (on conflict do nothing)
update customer_ledger set amount = 5;   -- RLS: no policy, so 0 rows are touched
select expect_fail($q$delete from customer_ledger$q$);   -- no DELETE privilege at all
do $$ begin
  if (select amount from customer_ledger) <> 100 then raise exception 'ledger was modified'; end if;
end $$;
insert into customer_ledger(id, created_at, customer_id, type, amount) values ('33333333-3333-3333-3333-333333333333', now(), '22222222-2222-2222-2222-222222222222', 'invoice', 100) on conflict (id) do nothing;
select expect_fail($q$insert into customer_ledger(id, created_at, customer_id, type, amount) values (gen_random_uuid(), now(), '22222222-2222-2222-2222-222222222222', 'bogus', 1)$q$);
select expect_fail($q$delete from suppliers$q$);
do $$ begin if (select count(*) from suppliers) <> 1 then raise exception 'device deleted a row'; end if; end $$;

-- even a privileged role cannot change an append-only row (trigger backstop)
reset role;
select expect_fail($q$update customer_ledger set amount = 5$q$);
select expect_fail($q$delete from customer_ledger$q$);

-- owner: read only
reset role; set role authenticated; set request.uid = '00000000-0000-0000-0000-0000000000b2';
do $$ begin if (select count(*) from suppliers) <> 1 then raise exception 'owner cannot read'; end if; end $$;
select expect_fail($q$insert into suppliers(id, created_at, updated_at, name) values (gen_random_uuid(), now(), now(), 'X')$q$);
do $$ begin
  update suppliers set name = 'hack';
  if exists (select 1 from suppliers where name = 'hack') then raise exception 'owner updated'; end if;
end $$;

-- stranger: sees nothing, writes nothing
reset role; set role authenticated; set request.uid = '00000000-0000-0000-0000-0000000000c3';
do $$ begin if (select count(*) from suppliers) <> 0 then raise exception 'stranger can read'; end if; end $$;
select expect_fail($q$insert into suppliers(id, created_at, updated_at, name) values (gen_random_uuid(), now(), now(), 'X')$q$);
reset role;
select 'RLS OK' as result;
