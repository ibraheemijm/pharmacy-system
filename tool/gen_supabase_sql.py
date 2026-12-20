#!/usr/bin/env python3
"""Generates supabase/migrations/0001_init.sql from a compact spec of the local
Drift tables (docs/DECISIONS.md D-045). Run: python3 tool/gen_supabase_sql.py"""
import pathlib

B = [("id", "uuid primary key"), ("created_at", "timestamptz not null"),
     ("updated_at", "timestamptz not null"), ("deleted_at", "timestamptz")]
A = [("id", "uuid primary key"), ("created_at", "timestamptz not null")]
T, I, BO, D = "text", "bigint", "boolean", "timestamptz"

def c(name, typ, nn=True, default=None, ref=None, check=None):
    s = f"{name} {typ}"
    if nn: s += " not null"
    if default is not None: s += f" default {default}"
    if ref: s += f" references {ref}(id)"
    if check: s += f" check ({check})"
    return s

mv = "'purchase','sale','return','supplier_return','damage','expiry_writeoff','count','adjust'"
lg = "'invoice','payment','return','adjust'"
# (name, kind, columns)   kind: base (mutable, soft delete) | append (insert-only)
tables = [
 ("roles", "base", [c("name",T)+" unique", c("is_system",BO,default="false")]),
 ("users", "base", [c("username",T)+" unique", c("display_name",T), c("role_id",T.replace("text","uuid"),ref="roles"), c("is_active",BO,default="true")]),
 ("suppliers", "base", [c("name",T), c("phone",T,False), c("notes",T,False)]),
 ("customers", "base", [c("name",T), c("phone",T,False), c("credit_limit",I,default="0"), c("notes",T,False)]),
 ("products", "base", [c("name",T), c("trade_name",T,False), c("active_ingredient",T,False), c("category",T,False),
    c("dosage_form",T,False), c("manufacturer",T,False), c("requires_prescription",BO,default="false"),
    c("is_controlled",BO,default="false"), c("min_stock",I,default="0"), c("is_active",BO,default="true"),
    c("search_key",T,default="''")]),
 ("product_barcodes", "base", [c("product_id","uuid",ref="products"), c("barcode",T)+" unique"]),
 ("product_units", "base", [c("product_id","uuid",ref="products"), c("name",T),
    c("factor_to_base",I,check="factor_to_base > 0"), c("is_base",BO,default="false"), c("sale_price",I,False)]),
 ("purchases", "base", [c("supplier_id","uuid",ref="suppliers"), c("invoice_number",T,False), c("purchase_date",D),
    c("total_cost",I,default="0"), c("paid_amount",I,default="0"), c("status",T,default="'received'"),
    c("notes",T,False), c("created_by","uuid",False,ref="users")]),
 ("batches", "base", [c("product_id","uuid",ref="products"), c("supplier_id","uuid",False,ref="suppliers"),
    c("purchase_id","uuid",False,ref="purchases"), c("batch_number",T), c("expiry_date",D), c("cost_total",I),
    c("qty_received_base",I,check="qty_received_base > 0")]),
 ("purchase_items", "base", [c("purchase_id","uuid",ref="purchases"), c("product_id","uuid",ref="products"),
    c("batch_id","uuid",ref="batches"), c("quantity_base",I,check="quantity_base > 0"), c("line_cost",I)]),
 ("stock_movements", "append", [c("batch_id","uuid",ref="batches"), c("product_id","uuid",ref="products"),
    c("type",T,check=f"type in ({mv})"), c("quantity_base",I,check="quantity_base <> 0"),
    c("cost_amount",I,default="0"), c("ref_type",T,False), c("ref_id",T,False), c("note",T,False),
    c("created_by","uuid",False,ref="users")]),
 ("stock_counts", "base", [c("status",T,default="'open'"), c("note",T,False), c("approved_at",D,False),
    c("approved_by","uuid",False,ref="users"), c("created_by","uuid",False,ref="users")]),
 ("stock_count_items", "base", [c("count_id","uuid",ref="stock_counts"), c("batch_id","uuid",ref="batches"),
    c("product_id","uuid",ref="products"), c("expected_qty",I), c("counted_qty",I,False)]),
 ("shifts", "base", [c("user_id","uuid",ref="users"), c("opened_at",D), c("closed_at",D,False),
    c("opening_cash",I,default="0"), c("expected_cash",I,False), c("counted_cash",I,False),
    c("difference",I,False), c("status",T,default="'open'"), c("notes",T,False)]),
 ("invoices", "base", [c("invoice_number",T)+" unique", c("shift_id","uuid",ref="shifts"),
    c("customer_id","uuid",False,ref="customers"),
    c("status",T,default="'completed'",check="status in ('held','completed','void')"),
    c("subtotal",I,default="0"), c("discount_total",I,default="0"), c("total",I,default="0"),
    c("paid_total",I,default="0"), c("due_amount",I,default="0"), c("issued_at",D,False), c("notes",T,False),
    c("created_by","uuid",False,ref="users"), c("held_payload",T,False)]),
 ("invoice_items", "base", [c("invoice_id","uuid",ref="invoices"), c("product_id","uuid",ref="products"),
    c("batch_id","uuid",ref="batches"), c("unit_name",T), c("unit_factor",I,check="unit_factor > 0"),
    c("quantity_units",I,check="quantity_units > 0"), c("quantity_base",I), c("unit_price",I),
    c("discount",I,default="0"), c("line_total",I), c("cost_amount",I,default="0")]),
 ("payments", "append", [c("invoice_id","uuid",False,ref="invoices"), c("customer_id","uuid",False,ref="customers"),
    c("shift_id","uuid",False,ref="shifts"), c("method",T,check="method in ('cash','bank')"),
    c("amount",I,check="amount <> 0"), c("note",T,False), c("created_by","uuid",False,ref="users")]),
 ("sales_returns", "append", [c("invoice_id","uuid",ref="invoices"), c("shift_id","uuid",False,ref="shifts"),
    c("reason",T,False), c("total_refund",I,default="0"), c("created_by","uuid",False,ref="users")]),
 ("sales_return_items", "append", [c("return_id","uuid",ref="sales_returns"),
    c("invoice_item_id","uuid",ref="invoice_items"), c("batch_id","uuid",ref="batches"),
    c("product_id","uuid",ref="products"), c("quantity_base",I,check="quantity_base > 0"),
    c("refund_amount",I), c("cost_amount",I,default="0")]),
 ("expenses", "base", [c("shift_id","uuid",False,ref="shifts"), c("category",T),
    c("amount",I,check="amount > 0"), c("note",T,False), c("created_by","uuid",False,ref="users")]),
 ("customer_ledger", "append", [c("customer_id","uuid",ref="customers"), c("type",T,check=f"type in ({lg})"),
    c("amount",I,check="amount <> 0"), c("ref_type",T,False), c("ref_id",T,False), c("note",T,False)]),
 ("supplier_ledger", "append", [c("supplier_id","uuid",ref="suppliers"), c("type",T,check=f"type in ({lg})"),
    c("amount",I,check="amount <> 0"), c("ref_type",T,False), c("ref_id",T,False), c("note",T,False)]),
 ("supplier_returns", "append", [c("supplier_id","uuid",ref="suppliers"), c("reason",T,False),
    c("total_amount",I,default="0"), c("created_by","uuid",False,ref="users")]),
 ("supplier_return_items", "append", [c("return_id","uuid",ref="supplier_returns"), c("batch_id","uuid",ref="batches"),
    c("product_id","uuid",ref="products"), c("quantity_base",I,check="quantity_base > 0"), c("amount",I)]),
 ("audit_log", "append", [c("user_id","uuid",False,ref="users"), c("action",T), c("entity_type",T,False),
    c("entity_id",T,False), c("details_json",T,False)]),
]
# fix id-typed columns declared as text above (role_id)
out = ["-- GENERATED by tool/gen_supabase_sql.py — do not edit by hand (D-045).",
       "-- Mirrors the local Drift schema. users.pin_hash/pin_salt are intentionally NOT synced.", "",
       "create table app_members (",
       "  user_id uuid primary key references auth.users(id) on delete cascade,",
       "  role text not null check (role in ('owner','device')),",
       "  label text", ");",
       "create or replace function is_member() returns boolean language sql stable security definer set search_path = public as $$",
       "  select exists (select 1 from app_members where user_id = auth.uid()) $$;",
       "create or replace function is_owner() returns boolean language sql stable security definer set search_path = public as $$",
       "  select exists (select 1 from app_members where user_id = auth.uid() and role = 'owner') $$;",
       "alter table app_members enable row level security;",
       "create policy members_self on app_members for select to authenticated using (user_id = auth.uid() or is_owner());", "",
       "-- Server clock decides pull order (devices' clocks cannot be trusted, D-042).",
       "create or replace function set_server_ts() returns trigger language plpgsql as $$",
       "begin new.server_updated_at := now(); return new; end $$;", ""]
for name, kind, cols in tables:
    base = B if kind == "base" else A
    allc = [f"{n} {t}" for n, t in base] + cols + ["server_updated_at timestamptz not null default now()"]
    out.append(f"create table {name} (\n  " + ",\n  ".join(allc) + "\n);")
    out.append(f"create index {name}_server_ts on {name} (server_updated_at);")
    out.append(f"create trigger trg_{name}_ts before insert or update on {name} for each row execute function set_server_ts();")
    out.append(f"alter table {name} enable row level security;")
    out.append(f"create policy {name}_read on {name} for select to authenticated using (is_member());")
    out.append(f"create policy {name}_insert on {name} for insert to authenticated with check (is_member() and not is_owner());")
    if kind == "base":
        out.append(f"create policy {name}_update on {name} for update to authenticated using (is_member() and not is_owner()) with check (is_member() and not is_owner());")
    else:
        out.append(f"-- {name}: append-only, no update/delete policy (D-004)")
        out.append(f"create or replace function trg_{name}_immutable() returns trigger language plpgsql as $$ begin raise exception '{name} is append-only'; end $$;")
        out.append(f"create trigger trg_{name}_no_upd before update or delete on {name} for each row execute function trg_{name}_immutable();")
    out.append("")
sql = "\n".join(out).replace("role_id uuid", "role_id uuid")
sql = sql.replace("role_id text not null references roles", "role_id uuid not null references roles")
sql += "\ngrant usage on schema public to authenticated;\ngrant select, insert, update on all tables in schema public to authenticated;\n"
pathlib.Path("supabase/migrations/0001_init.sql").write_text(sql + "\n")
print(len(tables), "tables")
