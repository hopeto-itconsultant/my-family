-- ============================================================================
-- RLS initplan + foreign-key indexes.
--
-- auth.uid() in a policy is planned once per row unless it is wrapped in a
-- scalar subquery: (select auth.uid()). Same text, same authorization.
-- Policies that already used (select auth.uid()) (0017, 0019) are left as
-- they are. storage policies are outside this lint and were already wrapped
-- in 0019.
--
-- Multiple permissive policies (for example profiles_read together with
-- profiles_admin_write, or the two prayer UPDATE policies) are NOT merged.
-- Combining them changes which command each expression applies to, and the
-- WITH CHECK shapes are not the same. Leaving them is the safe choice.
-- No existing index is dropped, including indexes the planner is not using.
--
-- A foreign key is treated as indexed when some index starts with its
-- column(s). family_relations.to_member sits in the unique
-- (from_member, to_member, kind) index but not in the leading position, so
-- it gets its own index. Partial indexes that already lead with unit_id or
-- member_id are left in place.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- Profiles
-- ----------------------------------------------------------------------------
drop policy if exists profiles_admin_insert on public.profiles;
create policy profiles_admin_insert on public.profiles
  for insert to authenticated
  with check (public.jwt_role() = 'admin' and id = (select auth.uid()));

drop policy if exists profiles_update_self on public.profiles;
create policy profiles_update_self on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- ----------------------------------------------------------------------------
-- Prayers, achievements, history, photos, assets
-- ----------------------------------------------------------------------------
drop policy if exists prayer_read on public.prayer_requests;
create policy prayer_read on public.prayer_requests
  for select to authenticated
  using (is_private = false or member_id = (select auth.uid()));

drop policy if exists prayer_insert on public.prayer_requests;
create policy prayer_insert on public.prayer_requests
  for insert to authenticated
  with check (member_id = (select auth.uid()));

drop policy if exists prayer_update_owner on public.prayer_requests;
create policy prayer_update_owner on public.prayer_requests
  for update to authenticated
  using (member_id = (select auth.uid()))
  with check (
    member_id = (select auth.uid())
    and is_private = (select p.is_private from public.prayer_requests p where p.id = prayer_requests.id)
  );

drop policy if exists achievement_insert on public.achievements;
create policy achievement_insert on public.achievements
  for insert to authenticated
  with check (created_by = (select auth.uid()));

drop policy if exists achievement_delete on public.achievements;
create policy achievement_delete on public.achievements
  for delete to authenticated
  using (created_by = (select auth.uid()) or public.is_steward());

drop policy if exists history_insert on public.history_entries;
create policy history_insert on public.history_entries
  for insert to authenticated
  with check (created_by = (select auth.uid()));

drop policy if exists history_update on public.history_entries;
create policy history_update on public.history_entries
  for update to authenticated
  using (created_by = (select auth.uid()) or public.is_steward())
  with check (created_by = (select auth.uid()) or public.is_steward());

drop policy if exists photos_insert on public.photos;
create policy photos_insert on public.photos
  for insert to authenticated
  with check (
    uploaded_by = (select auth.uid())
    and storage_path like (select auth.uid())::text || '/%'
  );

drop policy if exists photos_delete on public.photos;
create policy photos_delete on public.photos
  for delete to authenticated
  using (uploaded_by = (select auth.uid()) or public.is_steward());

drop policy if exists assets_insert on public.family_assets;
create policy assets_insert on public.family_assets
  for insert to authenticated
  with check (created_by = (select auth.uid()));

-- ----------------------------------------------------------------------------
-- Events
-- ----------------------------------------------------------------------------
drop policy if exists events_insert_own_or_leader on public.events;
create policy events_insert_own_or_leader on public.events
  for insert to authenticated
  with check (
    public.is_steward()
    or ((select auth.uid()) = member_id and kind = 'birthday')
  );

drop policy if exists events_owner_or_leader_delete on public.events;
create policy events_owner_or_leader_delete on public.events
  for delete to authenticated
  using (public.is_steward() or (select auth.uid()) = member_id);

-- ----------------------------------------------------------------------------
-- Notifications. Original policies have no TO clause (all roles). Kept.
-- ----------------------------------------------------------------------------
drop policy if exists notifications_own_read on public.notifications;
create policy notifications_own_read on public.notifications
  for select
  using (user_id = (select auth.uid()));

drop policy if exists notifications_own_update on public.notifications;
create policy notifications_own_update on public.notifications
  for update
  using (user_id = (select auth.uid()))
  with check (
    user_id = (select auth.uid())
    and read_at is not null
    and title = (select n.title from public.notifications n where n.id = notifications.id)
  );

-- ----------------------------------------------------------------------------
-- Units. is_active_unit_member is called from the select policy; wrap the
-- auth.uid() inside it too so a per-call lookup is an initplan.
-- ----------------------------------------------------------------------------
create or replace function public.is_active_unit_member(p_unit uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.unit_memberships
     where unit_id = p_unit
       and member_id = (select auth.uid())
       and status = 'active'
  );
$$;

drop policy if exists unit_memberships_select on public.unit_memberships;
create policy unit_memberships_select on public.unit_memberships
  for select to authenticated
  using (
    public.jwt_role() = 'admin'
    or member_id = (select auth.uid())
    or public.is_active_unit_member(unit_id)
  );

drop policy if exists unit_memberships_insert on public.unit_memberships;
create policy unit_memberships_insert on public.unit_memberships
  for insert to authenticated
  with check (
    granted_by = (select auth.uid())
    and public.can_grant_role_in_unit((select auth.uid()), unit_id, member_role)
  );

drop policy if exists unit_memberships_update on public.unit_memberships;
create policy unit_memberships_update on public.unit_memberships
  for update to authenticated
  using (public.can_grant_role_in_unit((select auth.uid()), unit_id, 'coordinator'))
  with check (public.can_grant_role_in_unit((select auth.uid()), unit_id, member_role));

drop policy if exists unit_memberships_delete on public.unit_memberships;
create policy unit_memberships_delete on public.unit_memberships
  for delete to authenticated
  using (public.can_grant_role_in_unit((select auth.uid()), unit_id, 'coordinator'));

create or replace view public.my_units
  with (security_invoker = true) as
  select u.*, um.member_role, um.status as membership_status
    from public.unit_memberships um
    join public.org_units u on u.id = um.unit_id
   where um.member_id = (select auth.uid())
     and um.status = 'active'
     and u.status = 'active';

-- ----------------------------------------------------------------------------
-- Foreign keys with no index that starts with the referencing column.
-- ----------------------------------------------------------------------------
create index if not exists profiles_branch_id_idx
  on public.profiles (branch_id);

create index if not exists audit_log_actor_id_idx
  on public.audit_log (actor_id);

create index if not exists family_relations_to_member_idx
  on public.family_relations (to_member);

create index if not exists family_relations_created_by_idx
  on public.family_relations (created_by);

create index if not exists events_member_id_idx
  on public.events (member_id);

create index if not exists events_branch_id_idx
  on public.events (branch_id);

create index if not exists events_created_by_idx
  on public.events (created_by);

create index if not exists prayer_requests_member_id_idx
  on public.prayer_requests (member_id);

create index if not exists prayer_requests_branch_id_idx
  on public.prayer_requests (branch_id);

create index if not exists achievements_member_id_idx
  on public.achievements (member_id);

create index if not exists achievements_branch_id_idx
  on public.achievements (branch_id);

create index if not exists achievements_created_by_idx
  on public.achievements (created_by);

create index if not exists history_entries_created_by_idx
  on public.history_entries (created_by);

create index if not exists photos_uploaded_by_idx
  on public.photos (uploaded_by);

create index if not exists family_assets_owner_member_id_idx
  on public.family_assets (owner_member_id);

create index if not exists family_assets_owner_branch_id_idx
  on public.family_assets (owner_branch_id);

create index if not exists family_assets_created_by_idx
  on public.family_assets (created_by);

create index if not exists contributions_verified_by_idx
  on public.contributions (verified_by);

create index if not exists contributions_reversed_by_idx
  on public.contributions (reversed_by);

create index if not exists expenses_requested_by_idx
  on public.expenses (requested_by);

create index if not exists expenses_approved_by_idx
  on public.expenses (approved_by);

create index if not exists expenses_reversed_by_idx
  on public.expenses (reversed_by);

create index if not exists statement_batches_imported_by_idx
  on public.statement_batches (imported_by);

create index if not exists bank_statement_rows_matched_by_idx
  on public.bank_statement_rows (matched_by);

create index if not exists org_units_created_by_idx
  on public.org_units (created_by);

create index if not exists unit_memberships_granted_by_idx
  on public.unit_memberships (granted_by);
