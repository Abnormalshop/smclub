-- ABNORMAL: initial Supabase schema, not yet applied to a live project.
-- Apply only to a development project first; validate RLS with two independent users.
begin;
create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated;
create table public.store_admins(user_id uuid primary key references auth.users(id) on delete cascade);
alter table public.store_admins enable row level security;
revoke all on public.store_admins from anon, authenticated;
create function private.is_store_admin() returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.store_admins where user_id=(select auth.uid()));
$$;
revoke all on function private.is_store_admin() from public;
grant execute on function private.is_store_admin() to authenticated;
create table public.profiles(user_id uuid primary key references auth.users(id) on delete cascade, display_name text not null default '', preferred_size text, created_at timestamptz not null default now());
create table public.addresses(id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users(id) on delete cascade,recipient text not null,postal_code text not null,address text not null,phone text,created_at timestamptz not null default now());
create table public.products(id text primary key,title_ja text not null,title_en text not null,description_ja text,description_en text,image_path text not null,category text not null,active boolean not null default false);
create table public.variants(id uuid primary key default gen_random_uuid(),product_id text not null references public.products(id),color text not null,size text not null,price_jpy integer not null check(price_jpy>0),stock integer not null default 0 check(stock>=0),active boolean not null default false,unique(product_id,color,size));
create table public.favorites(user_id uuid not null references auth.users(id) on delete cascade,product_id text not null references public.products(id) on delete cascade,primary key(user_id,product_id));
create table public.cart_items(user_id uuid not null references auth.users(id) on delete cascade,variant_id uuid not null references public.variants(id) on delete cascade,quantity integer not null check(quantity between 1 and 99),primary key(user_id,variant_id));
create table public.orders(id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users(id),status text not null default 'pending' check(status in ('pending','paid','packing','shipped','delivered','cancelled')),subtotal_jpy integer not null check(subtotal_jpy>=0),discount_jpy integer not null default 0 check(discount_jpy>=0),total_jpy integer not null check(total_jpy>=0),shipping_snapshot jsonb not null,tracking_number text,created_at timestamptz not null default now(),check(total_jpy=subtotal_jpy-discount_jpy));
create table public.order_items(id uuid primary key default gen_random_uuid(),order_id uuid not null references public.orders(id) on delete cascade,variant_id uuid references public.variants(id),title_snapshot text not null,quantity integer not null check(quantity>0),unit_price_jpy integer not null check(unit_price_jpy>0));
create table public.coupons(code text primary key,percent_off integer not null check(percent_off between 1 and 100),active boolean not null default false,starts_at timestamptz,ends_at timestamptz);
create table public.coupon_uses(user_id uuid not null references auth.users(id),code text not null references public.coupons(code),order_id uuid not null references public.orders(id),primary key(user_id,code));
create table public.points_ledger(id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users(id),order_id uuid references public.orders(id),delta integer not null,reason text not null,created_at timestamptz not null default now(),unique(order_id,reason));
create table public.reviews(id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users(id) on delete cascade,product_id text not null references public.products(id),rating smallint not null check(rating between 1 and 5),body text not null check(char_length(body)<=2000),approved boolean not null default false,created_at timestamptz not null default now(),unique(user_id,product_id));
do $$ declare n text; begin
 foreach n in array array['profiles','addresses','products','variants','favorites','cart_items','orders','order_items','coupons','coupon_uses','points_ledger','reviews'] loop
  execute format('alter table public.%I enable row level security',n);
  execute format('revoke all on public.%I from anon, authenticated',n);
 end loop;
end $$;
grant select,insert,update,delete on public.profiles,public.addresses,public.favorites,public.cart_items to authenticated;
grant select on public.products,public.variants,public.reviews to anon,authenticated;
grant insert,update,delete on public.products,public.variants,public.coupons to authenticated;
grant select on public.orders,public.order_items,public.coupons,public.coupon_uses,public.points_ledger to authenticated;
-- Admin may edit fulfillment fields, never client-supplied totals or payment status.
grant update(tracking_number) on public.orders to authenticated;
grant insert(user_id,product_id,rating,body) on public.reviews to authenticated;
grant update(approved) on public.reviews to authenticated;
do $$ declare n text; begin
 foreach n in array array['profiles','addresses','favorites','cart_items'] loop
  execute format('create policy own_rows on public.%I for all to authenticated using (user_id=(select auth.uid())) with check (user_id=(select auth.uid()))',n);
 end loop;
end $$;
create policy admin_profiles_read on public.profiles for select to authenticated using ((select private.is_store_admin()));
create policy public_products on public.products for select to anon,authenticated using (active);
create policy public_variants on public.variants for select to anon,authenticated using (active and exists(select 1 from public.products p where p.id=product_id and p.active));
do $$ declare n text; begin
 foreach n in array array['products','variants','coupons'] loop
  execute format('create policy admin_manage on public.%I for all to authenticated using ((select private.is_store_admin())) with check ((select private.is_store_admin()))',n);
 end loop;
end $$;
create policy own_orders on public.orders for select to authenticated using (user_id=(select auth.uid()) or (select private.is_store_admin()));
create policy admin_tracking on public.orders for update to authenticated using ((select private.is_store_admin())) with check ((select private.is_store_admin()));
create policy own_items on public.order_items for select to authenticated using (exists(select 1 from public.orders o where o.id=order_id));
create policy own_coupon_uses on public.coupon_uses for select to authenticated using (user_id=(select auth.uid()) or (select private.is_store_admin()));
create policy active_coupons on public.coupons for select to authenticated using (active and (starts_at is null or starts_at<=now()) and (ends_at is null or ends_at>now()));
create policy own_points on public.points_ledger for select to authenticated using (user_id=(select auth.uid()) or (select private.is_store_admin()));
create policy public_reviews on public.reviews for select to anon,authenticated using (approved);
create policy own_reviews on public.reviews for select to authenticated using (user_id=(select auth.uid()) or (select private.is_store_admin()));
create policy own_review_insert on public.reviews for insert to authenticated with check (user_id=(select auth.uid()) and not approved);
create policy admin_review_moderation on public.reviews for update to authenticated using ((select private.is_store_admin())) with check ((select private.is_store_admin()));
-- Order creation, stock reservations, payment confirmation, points credits and
-- coupon consumption are intentionally not writable by browsers.
-- Implement transaction-safe server endpoints before production checkout.
insert into public.products(id,title_ja,title_en,image_path,category,active) values
 ('black-floral','フローラルレース サイハイ・ブラック','Black floral thigh-highs','catalog-black-floral.webp','hosiery',false),
 ('rouge-ankle','シアーリブ アンクルソックス・ルージュ','Rouge sheer ankle socks','catalog-rouge-ankle.webp','hosiery',false),
 ('blush-knee','ダイヤ柄 ハイソックス・ローズ','Blush diamond knee-highs','catalog-blush-knee.webp','hosiery',false),
 ('ivory-dot','ドット柄 ハイソックス・アイボリー','Ivory dot knee-highs','catalog-ivory-dot.webp','hosiery',false),
 ('navy-diamond','ダイヤ柄 サイハイ・ネイビー','Navy diamond thigh-highs','catalog-navy-diamond.webp','hosiery',false),
 ('charcoal-floral','フローラル タイツ・チャコール','Charcoal floral tights','catalog-charcoal-floral.webp','hosiery',false);
commit;
