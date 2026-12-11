-- Development migration 002. Not applied or audited.
begin;
alter table public.profiles add column if not exists name_reading text, add column if not exists birthday date, add column if not exists phone text, add column if not exists size_preferences jsonb not null default '{}'::jsonb;
alter table public.addresses add column if not exists prefecture text, add column if not exists city text, add column if not exists building text, add column if not exists is_default boolean not null default false;
create unique index if not exists one_default_address on public.addresses(user_id) where is_default;
create table public.product_images(id uuid primary key default gen_random_uuid(),product_id text not null references public.products(id) on delete cascade,image_path text not null,sort_order int not null default 0);
create table public.member_notes(user_id uuid primary key references auth.users(id) on delete cascade,note text not null default '',updated_at timestamptz not null default now());
create table public.member_notifications(id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users(id) on delete cascade,title text not null,body text not null default '',kind text not null default 'message',payload jsonb not null default '{}'::jsonb,read_at timestamptz,created_at timestamptz not null default now());
create table public.member_rewards(id uuid primary key default gen_random_uuid(),user_id uuid not null references auth.users(id) on delete cascade,kind text not null check(kind in ('discount','free_product')),product_id text references public.products(id),percent_off int check(percent_off between 1 and 100),issued_units int not null check(issued_units>0),remaining_units int not null check(remaining_units>=0 and remaining_units<=issued_units),expires_at timestamptz,created_at timestamptz not null default now(),check((kind='free_product' and product_id is not null and percent_off is null) or (kind='discount' and product_id is null and percent_off is not null)));
create table public.reward_redemptions(id uuid primary key default gen_random_uuid(),reward_id uuid not null references public.member_rewards(id),order_id uuid not null references public.orders(id),units int not null check(units>0),discount_jpy int not null check(discount_jpy>=0),unique(reward_id,order_id));
do $$ declare n text; begin foreach n in array array['product_images','member_notes','member_notifications','member_rewards','reward_redemptions'] loop execute format('alter table public.%I enable row level security',n);execute format('revoke all on public.%I from anon,authenticated',n);end loop;end $$;
grant select on public.product_images to anon,authenticated;
grant insert,update,delete on public.product_images to authenticated;
create policy visible_images on public.product_images for select using (exists(select 1 from public.products p where p.id=product_id and p.active));
create policy admin_images on public.product_images for all to authenticated using ((select private.is_store_admin())) with check ((select private.is_store_admin()));
grant select,insert,update,delete on public.member_notes to authenticated;
create policy admin_notes on public.member_notes for all to authenticated using ((select private.is_store_admin())) with check ((select private.is_store_admin()));
grant select on public.member_notifications,public.member_rewards,public.reward_redemptions to authenticated;
grant update(read_at) on public.member_notifications to authenticated;
create policy own_notifications on public.member_notifications for select to authenticated using (user_id=(select auth.uid()) or (select private.is_store_admin()));
create policy mark_own_read on public.member_notifications for update to authenticated using (user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
create policy own_rewards on public.member_rewards for select to authenticated using (user_id=(select auth.uid()) or (select private.is_store_admin()));
create policy own_redemptions on public.reward_redemptions for select to authenticated using(exists(select 1 from public.member_rewards r where r.id=reward_id));
-- Reward issuance and consumption, notification broadcast, inventory and checkout
-- transactions must be authorized and performed by server-side endpoints; no direct
-- browser writes to reward balances, payment, or point ledger.
commit;
