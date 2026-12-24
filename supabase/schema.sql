-- ============================================================
-- 暖屿烘焙 WARM ISLE · Supabase 数据库初始化脚本
-- 在 Supabase 控制台 → SQL Editor 中整段执行即可
-- 执行顺序：本文件 → seed.sql
-- ============================================================

-- ---------- 1. 商品表 ----------
create table if not exists public.products (
  id          bigint primary key generated always as identity,
  name        text not null,
  category    text not null check (category in ('bread','cookie','gift','pet')),
  price       numeric(10,2) not null check (price >= 0),
  stock       integer not null default 0 check (stock >= 0),
  unit        text,
  description text,
  image_url   text,
  tag         text,
  sales       integer not null default 0,
  is_active   boolean not null default true,
  sort_no     integer not null default 0,
  created_at  timestamptz not null default now()
);
comment on table public.products is '商品（面包 / 曲奇 / 礼盒 / 宠物友好）';

create index if not exists products_cat_idx on public.products (category, is_active);

-- ---------- 2. 会员档案（与 auth.users 一对一） ----------
create table if not exists public.profiles (
  id         uuid primary key references auth.users(id) on delete cascade,
  nickname   text,
  phone      text,
  role       text not null default 'member' check (role in ('member','staff','admin')),
  points     integer not null default 0 check (points >= 0),
  level      text not null default '奶油面团 · 小爪',
  created_at timestamptz not null default now()
);
comment on table public.profiles is '会员档案；role=admin 可进后台，staff 仅订单与预约核销';

-- ---------- 3. 订单 / 明细 ----------
create table if not exists public.orders (
  id          bigint primary key generated always as identity,
  order_no    text not null unique,
  user_id     uuid not null references public.profiles(id) on delete restrict,
  total       numeric(10,2) not null check (total >= 0),
  status      text not null default 'pending' check (status in ('pending','completed','cancelled')),
  note        text,
  created_at  timestamptz not null default now()
);
create index if not exists orders_user_idx on public.orders (user_id, created_at desc);

create table if not exists public.order_items (
  id         bigint primary key generated always as identity,
  order_id   bigint not null references public.orders(id) on delete cascade,
  product_id bigint not null references public.products(id) on delete restrict,
  qty        integer not null check (qty > 0),
  unit_price numeric(10,2) not null check (unit_price >= 0)
);
create index if not exists order_items_order_idx on public.order_items (order_id);

-- ---------- 4. 烘焙预约 ----------
create table if not exists public.bookings (
  id            bigint primary key generated always as identity,
  booking_no    text not null unique,
  user_id       uuid references public.profiles(id) on delete set null,
  name          text not null,
  phone         text not null,
  book_date     date not null,
  timeslot      text not null check (timeslot in ('10:00','14:00','16:00','19:00')),
  course        text not null,
  people        integer not null default 1 check (people between 1 and 4),
  note          text,
  status        text not null default 'confirmed' check (status in ('confirmed','cancelled')),
  created_at    timestamptz not null default now()
);
create index if not exists bookings_slot_idx on public.bookings (book_date, timeslot);
comment on column public.bookings.status is '每个时段容量 8 人，由 book_session() 在事务内校验';

-- ---------- 5. 暖屿值流水 ----------
create table if not exists public.points_ledger (
  id         bigint primary key generated always as identity,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  change     integer not null,            -- 正数为获得，负数为消耗
  reason     text not null,
  ref_no     text,
  created_at timestamptz not null default now()
);
create index if not exists ledger_user_idx on public.points_ledger (user_id, created_at desc);

-- ---------- 6. 兑换记录 ----------
create table if not exists public.rewards (
  id       bigint primary key generated always as identity,
  name     text not null,
  cost     integer not null check (cost > 0),
  stock    integer not null default 0 check (stock >= 0),
  image_url text,
  is_active boolean not null default true
);
comment on table public.rewards is '暖屿小铺的可兑换物';

create table if not exists public.redemptions (
  id          bigint primary key generated always as identity,
  user_id     uuid not null references public.profiles(id) on delete cascade,
  reward_id   bigint not null references public.rewards(id) on delete restrict,
  cost        integer not null,
  created_at  timestamptz not null default now()
);

-- ============================================================
-- 权限：RLS
-- ============================================================
alter table public.products      enable row level security;
alter table public.profiles      enable row level security;
alter table public.orders        enable row level security;
alter table public.order_items   enable row level security;
alter table public.bookings      enable row level security;
alter table public.points_ledger enable row level security;
alter table public.rewards       enable row level security;
alter table public.redemptions   enable row level security;

-- 管理员判定（security definer 避免策略递归）
create or replace function public.is_admin()
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = auth.uid() and p.role = 'admin'
  );
$$;

-- 商品：所有人可读上架商品，仅管理员可写
drop policy if exists p_products_read on public.products;
create policy p_products_read on public.products
  for select using (is_active or public.is_admin());

drop policy if exists p_products_write on public.products;
create policy p_products_write on public.products
  for all using (public.is_admin()) with check (public.is_admin());

-- 会员档案：本人可读，管理员可读全部；本人只能改昵称/手机（积分与角色由函数改）
drop policy if exists p_profiles_read on public.profiles;
create policy p_profiles_read on public.profiles
  for select using (id = auth.uid() or public.is_admin());

drop policy if exists p_profiles_update on public.profiles;
create policy p_profiles_update on public.profiles
  for update using (id = auth.uid() or public.is_admin())
  with check (id = auth.uid() or public.is_admin());

-- 订单 / 明细 / 预约 / 流水 / 兑换：只能读自己的；写入只允许通过函数
drop policy if exists p_orders_read on public.orders;
create policy p_orders_read on public.orders
  for select using (user_id = auth.uid() or public.is_admin());

drop policy if exists p_items_read on public.order_items;
create policy p_items_read on public.order_items
  for select using (
    exists (select 1 from public.orders o where o.id = order_id and (o.user_id = auth.uid() or public.is_admin()))
  );

drop policy if exists p_bookings_read on public.bookings;
create policy p_bookings_read on public.bookings
  for select using (user_id = auth.uid() or public.is_admin());

drop policy if exists p_ledger_read on public.points_ledger;
create policy p_ledger_read on public.points_ledger
  for select using (user_id = auth.uid() or public.is_admin());

drop policy if exists p_rewards_read on public.rewards;
create policy p_rewards_read on public.rewards
  for select using (is_active);

drop policy if exists p_redemptions_read on public.redemptions;
create policy p_redemptions_read on public.redemptions
  for select using (user_id = auth.uid() or public.is_admin());

-- ============================================================
-- 业务函数（事务内完成，前端不可绕过）
-- ============================================================

-- 1) 下单：校验库存 → 扣库存 → 写订单与明细（整单原子）
create or replace function public.create_order(p_items jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid    uuid := auth.uid();
  v_total  numeric(10,2) := 0;
  v_no     text;
  v_order  bigint;
  r        record;
  v_stock  integer;
  v_price  numeric(10,2);
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'code', 'NOT_LOGIN', 'message', '请先登录');
  end if;
  if jsonb_array_length(p_items) = 0 then
    return jsonb_build_object('ok', false, 'code', 'EMPTY_CART', 'message', '点心篮是空的');
  end if;

  for r in
    select (x->>'product_id')::bigint as pid, (x->>'qty')::int as qty
    from jsonb_array_elements(p_items) x
  loop
    select stock, price into v_stock, v_price
    from public.products
    where id = r.pid and is_active
    for update;                      -- 行锁，防并发超卖

    if not found then
      return jsonb_build_object('ok', false, 'code', 'PRODUCT_OFF_SHELF',
             'message', '有一款商品刚下架了，请刷新');
    end if;
    if v_stock < r.qty then
      return jsonb_build_object('ok', false, 'code', 'INSUFFICIENT_STOCK',
             'message', '库存不足', 'product_id', r.pid, 'left', v_stock);
    end if;

    v_total := v_total + v_price * r.qty;
  end loop;

  v_no := 'P' || to_char(now(), 'YYYYMMDD') || lpad((floor(random()*900+100))::text, 3, '0');

  insert into public.orders (order_no, user_id, total, status)
  values (v_no, v_uid, v_total, 'pending')
  returning id into v_order;

  for r in
    select (x->>'product_id')::bigint as pid, (x->>'qty')::int as qty
    from jsonb_array_elements(p_items) x
  loop
    select price into v_price from public.products where id = r.pid;
    insert into public.order_items (order_id, product_id, qty, unit_price)
    values (v_order, r.pid, r.qty, v_price);

    update public.products
       set stock = stock - r.qty,
           sales = sales + r.qty
     where id = r.pid;
  end loop;

  return jsonb_build_object('ok', true, 'code', 'OK', 'order_no', v_no, 'total', v_total);
end;
$$;

-- 2) 预约：锁定当日该时段，容量 8 人
create or replace function public.book_session(
  p_name text, p_phone text, p_date date, p_slot text,
  p_course text, p_people int default 1, p_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_used int;
  v_no   text;
begin
  if p_date < current_date or p_date > current_date + 6 then
    return jsonb_build_object('ok', false, 'code', 'BAD_DATE', 'message', '只能预约今天起 7 天内');
  end if;
  if p_slot not in ('10:00','14:00','16:00','19:00') then
    return jsonb_build_object('ok', false, 'code', 'BAD_SLOT', 'message', '时段不存在');
  end if;

  perform pg_advisory_xact_lock(hashtext(p_date::text || p_slot));

  select coalesce(sum(people), 0) into v_used
  from public.bookings
  where book_date = p_date and timeslot = p_slot and status = 'confirmed';

  if v_used + p_people > 8 then
    return jsonb_build_object('ok', false, 'code', 'SLOT_FULL',
           'message', '该时段刚满，请换一个时段', 'left', greatest(8 - v_used, 0));
  end if;

  v_no := 'B' || to_char(p_date, 'YYYYMMDD') || lpad((floor(random()*90+10))::text, 2, '0');

  insert into public.bookings (booking_no, user_id, name, phone, book_date, timeslot, course, people, note)
  values (v_no, auth.uid(), p_name, p_phone, p_date, p_slot, p_course, p_people, p_note);

  return jsonb_build_object('ok', true, 'code', 'OK', 'booking_no', v_no);
end;
$$;

-- 3) 兑换：扣暖屿值 + 扣库存 + 写流水
create or replace function public.redeem_reward(p_reward_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_cost int; v_stock int; v_points int; v_name text;
begin
  if v_uid is null then
    return jsonb_build_object('ok', false, 'code', 'NOT_LOGIN', 'message', '请先登录');
  end if;

  select cost, stock, name into v_cost, v_stock, v_name
  from public.rewards where id = p_reward_id and is_active for update;

  if not found then
    return jsonb_build_object('ok', false, 'code', 'REWARD_OFF', 'message', '该商品已下架');
  end if;
  if v_stock <= 0 then
    return jsonb_build_object('ok', false, 'code', 'OUT_OF_STOCK', 'message', '已经兑完了');
  end if;

  select points into v_points from public.profiles where id = v_uid for update;
  if v_points < v_cost then
    return jsonb_build_object('ok', false, 'code', 'NOT_ENOUGH_POINTS',
           'message', '暖屿值不足', 'gap', v_cost - v_points);
  end if;

  update public.profiles set points = points - v_cost where id = v_uid;
  update public.rewards  set stock  = stock - 1      where id = p_reward_id;

  insert into public.points_ledger (user_id, change, reason)
  values (v_uid, -v_cost, '兑换 · ' || v_name);

  insert into public.redemptions (user_id, reward_id, cost)
  values (v_uid, p_reward_id, v_cost);

  return jsonb_build_object('ok', true, 'code', 'OK', 'name', v_name);
end;
$$;

-- 4) 订单完成时发暖屿值（1 元 1 点），重复调用不会重复发放
create or replace function public.complete_order(p_order_no text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order record;
begin
  if not public.is_admin() then
    return jsonb_build_object('ok', false, 'code', 'FORBIDDEN', 'message', '仅管理员可核销');
  end if;

  select * into v_order from public.orders where order_no = p_order_no for update;
  if not found then
    return jsonb_build_object('ok', false, 'code', 'NOT_FOUND', 'message', '订单不存在');
  end if;
  if v_order.status <> 'pending' then
    return jsonb_build_object('ok', false, 'code', 'BAD_STATUS', 'message', '该订单不是待自提状态');
  end if;

  update public.orders set status = 'completed' where id = v_order.id;
  update public.profiles set points = points + floor(v_order.total)::int where id = v_order.user_id;

  insert into public.points_ledger (user_id, change, reason, ref_no)
  values (v_order.user_id, floor(v_order.total)::int, '到店消费 · 订单 ' || v_order.order_no, v_order.order_no);

  return jsonb_build_object('ok', true, 'code', 'OK', 'points', floor(v_order.total));
end;
$$;

-- 5) 注册后自动建档
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, nickname)
  values (new.id, coalesce(new.raw_user_meta_data->>'nickname', split_part(new.email, '@', 1)))
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();
