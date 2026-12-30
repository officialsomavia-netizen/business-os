-- Tenant-scoped inventory and basic financial ledger.
create table public.suppliers (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  name text not null check(length(trim(name)) between 1 and 160),
  phone text,email text,notes text,
  created_at timestamptz not null default now(),
  unique(tenant_id,id)
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  supplier_id uuid,
  sku text,
  name text not null check(length(trim(name)) between 1 and 160),
  unit text not null default 'unit' check(length(unit) between 1 and 24),
  cost_price numeric(12,2) not null default 0 check(cost_price>=0),
  sale_price numeric(12,2) not null default 0 check(sale_price>=0),
  stock_on_hand numeric(12,3) not null default 0 check(stock_on_hand>=0),
  low_stock_threshold numeric(12,3) not null default 0 check(low_stock_threshold>=0),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(tenant_id,id),
  unique(tenant_id,sku),
  foreign key(tenant_id,supplier_id) references public.suppliers(tenant_id,id)
);
create index products_low_stock_idx on public.products(tenant_id,stock_on_hand,low_stock_threshold) where is_active=true;

create table public.stock_movements (
  id bigint generated always as identity primary key,
  tenant_id uuid not null,
  product_id uuid not null,
  movement_type text not null check(movement_type in ('purchase','sale','usage','adjustment','return')),
  quantity_delta numeric(12,3) not null check(quantity_delta<>0),
  unit_cost numeric(12,2) check(unit_cost is null or unit_cost>=0),
  reason text,
  reference_type text,
  reference_id uuid,
  actor_user_id uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  foreign key(tenant_id,product_id) references public.products(tenant_id,id)
);
create index stock_movements_product_time_idx on public.stock_movements(tenant_id,product_id,created_at desc);

create table public.sales (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  customer_id uuid,
  sale_number text not null,
  status text not null default 'completed' check(status in ('draft','completed','void')),
  payment_method text not null check(payment_method in ('cash','card','bank_transfer','other')),
  payment_status text not null default 'paid' check(payment_status in ('unpaid','partial','paid','refunded')),
  subtotal numeric(12,2) not null check(subtotal>=0),
  discount_amount numeric(12,2) not null default 0 check(discount_amount>=0),
  total_amount numeric(12,2) not null check(total_amount>=0),
  notes text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  unique(tenant_id,id),
  unique(tenant_id,sale_number),
  foreign key(tenant_id,customer_id) references public.customers(tenant_id,id)
);
create index sales_tenant_created_idx on public.sales(tenant_id,created_at desc);

create table public.sale_items (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null,
  sale_id uuid not null,
  product_id uuid not null,
  quantity numeric(12,3) not null check(quantity>0),
  unit_price numeric(12,2) not null check(unit_price>=0),
  unit_cost numeric(12,2) not null check(unit_cost>=0),
  line_total numeric(12,2) not null check(line_total>=0),
  foreign key(tenant_id,sale_id) references public.sales(tenant_id,id) on delete cascade,
  foreign key(tenant_id,product_id) references public.products(tenant_id,id)
);
create index sale_items_sale_idx on public.sale_items(tenant_id,sale_id);

create table public.expenses (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  category text not null check(length(trim(category)) between 1 and 80),
  description text not null check(length(trim(description)) between 1 and 500),
  amount numeric(12,2) not null check(amount>0),
  payment_method text not null check(payment_method in ('cash','card','bank_transfer','other')),
  incurred_at timestamptz not null default now(),
  supplier_id uuid,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  unique(tenant_id,id),
  foreign key(tenant_id,supplier_id) references public.suppliers(tenant_id,id)
);
create index expenses_tenant_date_idx on public.expenses(tenant_id,incurred_at desc);

alter table public.suppliers enable row level security;
alter table public.products enable row level security;
alter table public.stock_movements enable row level security;
alter table public.sales enable row level security;
alter table public.sale_items enable row level security;
alter table public.expenses enable row level security;
alter table public.suppliers force row level security;
alter table public.products force row level security;
alter table public.stock_movements force row level security;
alter table public.sales force row level security;
alter table public.sale_items force row level security;
alter table public.expenses force row level security;

create policy suppliers_member_read on public.suppliers for select to authenticated using(public.has_tenant_access(tenant_id));
create policy suppliers_manager_write on public.suppliers for all to authenticated using(public.has_tenant_role(tenant_id,array['owner','manager'])) with check(public.has_tenant_role(tenant_id,array['owner','manager']));
create policy products_member_read on public.products for select to authenticated using(public.has_tenant_access(tenant_id));
create policy products_manager_write on public.products for all to authenticated using(public.has_tenant_role(tenant_id,array['owner','manager'])) with check(public.has_tenant_role(tenant_id,array['owner','manager']));
create policy stock_manager_read on public.stock_movements for select to authenticated using(public.has_tenant_role(tenant_id,array['owner','manager']));
create policy sales_manager_read on public.sales for select to authenticated using(public.has_tenant_role(tenant_id,array['owner','manager']));
create policy sale_items_manager_read on public.sale_items for select to authenticated using(public.has_tenant_role(tenant_id,array['owner','manager']));
create policy expenses_manager_read on public.expenses for select to authenticated using(public.has_tenant_role(tenant_id,array['owner','manager']));

grant select,insert,update,delete on public.suppliers,public.products to authenticated;
grant select on public.stock_movements,public.sales,public.sale_items,public.expenses to authenticated;

create or replace function public.record_stock_movement(
 p_tenant_id uuid,p_product_id uuid,p_movement_type text,p_quantity_delta numeric,
 p_reason text default null,p_unit_cost numeric default null
)
returns bigint
language plpgsql
security definer
set search_path=public,auth,pg_temp
as $$
declare actor uuid:=auth.uid(); product public.products%rowtype; movement_id bigint;
begin
 if actor is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='42501'; end if;
 if not public.has_tenant_role(p_tenant_id,array['owner','manager']) then raise exception 'MANAGER_REQUIRED' using errcode='42501'; end if;
 if p_movement_type not in ('purchase','sale','usage','adjustment','return') or p_quantity_delta=0 then raise exception 'INVALID_STOCK_MOVEMENT' using errcode='22023'; end if;
 if p_movement_type in ('purchase','return') and p_quantity_delta<0 then raise exception 'MOVEMENT_DIRECTION_INVALID' using errcode='22023'; end if;
 if p_movement_type in ('sale','usage') and p_quantity_delta>0 then raise exception 'MOVEMENT_DIRECTION_INVALID' using errcode='22023'; end if;
 select * into product from public.products where tenant_id=p_tenant_id and id=p_product_id for update;
 if not found then raise exception 'PRODUCT_NOT_FOUND' using errcode='P0001'; end if;
 if product.stock_on_hand+p_quantity_delta<0 then raise exception 'INSUFFICIENT_STOCK' using errcode='P0001'; end if;
 update public.products set stock_on_hand=stock_on_hand+p_quantity_delta,updated_at=now()
 where tenant_id=p_tenant_id and id=p_product_id;
 insert into public.stock_movements(tenant_id,product_id,movement_type,quantity_delta,unit_cost,reason,actor_user_id)
 values(p_tenant_id,p_product_id,p_movement_type,p_quantity_delta,p_unit_cost,nullif(trim(p_reason),''),actor)
 returning id into movement_id;
 insert into public.audit_events(tenant_id,actor_user_id,action,entity_type,entity_id,metadata)
 values(p_tenant_id,actor,'inventory.stock_moved','product',p_product_id,
  jsonb_build_object('movement_id',movement_id,'type',p_movement_type,'quantity_delta',p_quantity_delta));
 return movement_id;
end;
$$;

create or replace function public.create_product_sale(
 p_tenant_id uuid,p_customer_id uuid,p_items jsonb,p_payment_method text,p_notes text default null
)
returns uuid
language plpgsql
security definer
set search_path=public,auth,pg_temp
as $$
declare actor uuid:=auth.uid(); sale_id uuid; sale_no text; item jsonb; product public.products%rowtype;
 qty numeric(12,3); subtotal numeric(12,2):=0; line_total numeric(12,2); line_cost numeric(12,2);
begin
 if actor is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='42501'; end if;
 if not public.has_tenant_role(p_tenant_id,array['owner','manager']) then raise exception 'MANAGER_REQUIRED' using errcode='42501'; end if;
 if p_payment_method not in ('cash','card','bank_transfer','other') then raise exception 'INVALID_PAYMENT_METHOD' using errcode='22023'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items) not between 1 and 50 then raise exception 'INVALID_SALE_ITEMS' using errcode='22023'; end if;
 if p_customer_id is not null and not exists(select 1 from public.customers where tenant_id=p_tenant_id and id=p_customer_id) then raise exception 'CUSTOMER_NOT_FOUND' using errcode='P0001'; end if;
 sale_no:='SALE-'||to_char(now(),'YYYYMMDD')||'-'||upper(substr(replace(gen_random_uuid()::text,'-',''),1,6));
 insert into public.sales(tenant_id,customer_id,sale_number,payment_method,subtotal,total_amount,notes,created_by)
 values(p_tenant_id,p_customer_id,sale_no,p_payment_method,0,0,p_notes,actor) returning id into sale_id;

 for item in select value from jsonb_array_elements(p_items) loop
   if not (item ? 'productId') or not (item ? 'quantity') then raise exception 'INVALID_SALE_ITEM' using errcode='22023'; end if;
   qty:=(item->>'quantity')::numeric;
   if qty<=0 or qty>10000 then raise exception 'INVALID_SALE_QUANTITY' using errcode='22023'; end if;
   select * into product from public.products where tenant_id=p_tenant_id and id=(item->>'productId')::uuid and is_active for update;
   if not found then raise exception 'PRODUCT_NOT_AVAILABLE' using errcode='P0001'; end if;
   if product.stock_on_hand<qty then raise exception 'INSUFFICIENT_STOCK' using errcode='P0001'; end if;
   line_total:=round(product.sale_price*qty,2); line_cost:=round(product.cost_price*qty,2);
   subtotal:=subtotal+line_total;
   insert into public.sale_items(tenant_id,sale_id,product_id,quantity,unit_price,unit_cost,line_total)
   values(p_tenant_id,sale_id,product.id,qty,product.sale_price,product.cost_price,line_total);
   update public.products set stock_on_hand=stock_on_hand-qty,updated_at=now()
   where tenant_id=p_tenant_id and id=product.id;
   insert into public.stock_movements(tenant_id,product_id,movement_type,quantity_delta,unit_cost,reference_type,reference_id,actor_user_id)
   values(p_tenant_id,product.id,'sale',-qty,product.cost_price,'sale',sale_id,actor);
 end loop;
 update public.sales set subtotal=subtotal,total_amount=subtotal where id=sale_id and tenant_id=p_tenant_id;
 insert into public.audit_events(tenant_id,actor_user_id,action,entity_type,entity_id,metadata)
 values(p_tenant_id,actor,'sales.sale_created','sale',sale_id,jsonb_build_object('sale_number',sale_no,'total_amount',subtotal));
 return sale_id;
end;
$$;

create or replace function public.record_expense(
 p_tenant_id uuid,p_category text,p_description text,p_amount numeric,p_payment_method text,p_incurred_at timestamptz default now(),p_supplier_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path=public,auth,pg_temp
as $$
declare actor uuid:=auth.uid(); expense_id uuid;
begin
 if actor is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='42501'; end if;
 if not public.has_tenant_role(p_tenant_id,array['owner','manager']) then raise exception 'MANAGER_REQUIRED' using errcode='42501'; end if;
 if p_amount<=0 or length(trim(coalesce(p_category,'')))=0 or length(trim(coalesce(p_description,'')))=0 then raise exception 'INVALID_EXPENSE' using errcode='22023'; end if;
 insert into public.expenses(tenant_id,category,description,amount,payment_method,incurred_at,supplier_id,created_by)
 values(p_tenant_id,trim(p_category),trim(p_description),p_amount,p_payment_method,p_incurred_at,p_supplier_id,actor)
 returning id into expense_id;
 insert into public.audit_events(tenant_id,actor_user_id,action,entity_type,entity_id,metadata)
 values(p_tenant_id,actor,'finance.expense_recorded','expense',expense_id,jsonb_build_object('amount',p_amount,'category',p_category));
 return expense_id;
end;
$$;

revoke all on function public.record_stock_movement(uuid,uuid,text,numeric,text,numeric) from public;
revoke all on function public.create_product_sale(uuid,uuid,jsonb,text,text) from public;
revoke all on function public.record_expense(uuid,text,text,numeric,text,timestamptz,uuid) from public;
grant execute on function public.record_stock_movement(uuid,uuid,text,numeric,text,numeric) to authenticated;
grant execute on function public.create_product_sale(uuid,uuid,jsonb,text,text) to authenticated;
grant execute on function public.record_expense(uuid,text,text,numeric,text,timestamptz,uuid) to authenticated;

-- Stock balances are mutated only by trusted transactional stock/sale functions.
create or replace function public.guard_product_stock_balance()
returns trigger
language plpgsql
set search_path=public,pg_temp
as $$
begin
  if tg_op='INSERT' and new.stock_on_hand<>0 and current_user not in ('postgres','service_role') then
    raise exception 'INITIAL_STOCK_REQUIRES_MOVEMENT' using errcode='42501';
  end if;
  if tg_op='UPDATE' and new.stock_on_hand is distinct from old.stock_on_hand
     and current_user not in ('postgres','service_role') then
    raise exception 'STOCK_BALANCE_REQUIRES_MOVEMENT' using errcode='42501';
  end if;
  return new;
end;
$$;
create trigger products_guard_stock_balance
before insert or update of stock_on_hand on public.products
for each row execute function public.guard_product_stock_balance();

create or replace function public.prevent_stock_movement_mutation()
returns trigger
language plpgsql
set search_path=public,pg_temp
as $$
begin
  raise exception 'STOCK_MOVEMENTS_ARE_APPEND_ONLY' using errcode='P0001';
end;
$$;
create trigger stock_movements_immutable
before update or delete on public.stock_movements
for each row execute function public.prevent_stock_movement_mutation();
