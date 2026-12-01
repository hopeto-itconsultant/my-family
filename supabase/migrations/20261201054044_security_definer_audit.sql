-- ============================================================================
-- Security audit of SECURITY DEFINER functions that `authenticated` can
-- execute, plus the impersonation_sessions RLS note.
--
-- Do not apply this file from CI. Apply it to the project database after
-- the matching app deploy (supabase db push or the SQL editor).
--
-- Functions `authenticated` can execute that are SECURITY DEFINER, after
-- 0009's lockdown and the later grants/revokes (0011 revokes the statement
-- RPCs and mark_contribution_sent):
--
--   approve_expense(uuid)                         role check, search_path set
--   declare_contribution(bigint, text, payment_method, text)
--                                                  role check, search_path set
--   pay_expense(uuid, text, text)                 role check, search_path set
--   record_contribution_as_treasurer(...)         role check, search_path set
--   reject_contribution(uuid, text)               role check, search_path set
--   reject_expense(uuid, text)                    role check, search_path set
--   reverse_contribution(uuid, text)              role check, search_path set
--   reverse_expense(uuid, text)                   role check, search_path set
--   verify_contribution(uuid, text)               role check, search_path set
--   can_grant_role_in_unit(uuid, uuid, membership_role)
--                                                  GAP: checked p_actor, not the caller
--   is_active_unit_member(uuid)                   checks auth.uid(), search_path set
--   reject_view_as_write()                        trigger; should not be an RPC
--
-- The nine fund functions already call can_write_fund() (profiles.role of
-- auth.uid() is treasurer or admin) and set search_path = public. Their
-- bodies are unchanged. is_active_unit_member already restricts itself to
-- the signed-in member. Statement RPCs stay revoked (0011).
-- ============================================================================

-- ----------------------------------------------------------------------------
-- impersonation_sessions: RLS is on and there are no policies on purpose.
-- anon/authenticated have no table grants (0019). service_role bypasses RLS.
-- The access-token hook reads the table as its owner. No client policy.
-- ----------------------------------------------------------------------------
comment on table public.impersonation_sessions is
  'Admin view-as previews. session_id is the GoTrue session. Tokens are not stored. Rows are ended, never deleted, so the access-token hook can keep that session read-only. RLS is enabled and there are intentionally no policies: anon and authenticated have no privileges on this table. Only the service role (bypasses RLS) and SECURITY DEFINER code owned by the table owner may read or write it.';

-- ----------------------------------------------------------------------------
-- reject_view_as_write is a BEFORE trigger function. Postgres runs it as the
-- function owner when the trigger fires; the session role does not need
-- EXECUTE, and granting it exposes the function through the Data API.
-- ----------------------------------------------------------------------------
revoke all on function public.reject_view_as_write() from public, anon, authenticated;

comment on function public.reject_view_as_write() is
  'BEFORE INSERT/UPDATE/DELETE trigger. Raises when the JWT is an admin view-as session. Not an RPC: EXECUTE is revoked from public, anon, and authenticated. The trigger still fires as the function owner.';

-- ----------------------------------------------------------------------------
-- can_grant_role_in_unit bypasses RLS (it is SECURITY DEFINER so policies
-- can call it without recursing). A signed-in caller must only ask about
-- themselves. SQL and service-role sessions have no auth.uid(); they may
-- pass an explicit actor, which is how the membership trigger and the
-- access-control tests call it. Policies already pass auth.uid().
-- ----------------------------------------------------------------------------
create or replace function public.can_grant_role_in_unit(
  p_actor uuid, p_unit uuid, p_new_role public.membership_role
) returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select case
    when (select auth.uid()) is not null
         and p_actor is distinct from (select auth.uid()) then false
    when p_actor is null then false
    when exists (
      select 1 from public.profiles pr
       where pr.id = p_actor and pr.role = 'admin'
    ) then true
    else coalesce((
      select public.membership_role_level(um.member_role) >=
             public.membership_role_level(p_new_role)
        from public.unit_memberships um
       where um.unit_id = p_unit
         and um.member_id = p_actor
         and um.status = 'active'
    ), false)
  end;
$$;

comment on function public.can_grant_role_in_unit(uuid, uuid, public.membership_role) is
  'Whether p_actor may grant p_new_role in p_unit. When a JWT is present, p_actor must be auth.uid(), so a signed-in caller cannot probe another member. Sessions with no auth.uid() (service role, SQL) may pass an explicit actor.';

revoke all on function public.can_grant_role_in_unit(uuid, uuid, public.membership_role) from public, anon;
grant execute on function public.can_grant_role_in_unit(uuid, uuid, public.membership_role) to authenticated;
