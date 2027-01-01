-- DELETE MY ACCOUNT, for the Pickd app
--
-- What it does
--   Adds one function, public.delete_my_account(). The app calls it for the
--   signed-in person. It deletes that person's own row in auth.users and
--   nobody else's: it takes no argument, so no other account can be named.
--   Their rows in profiles, swipe_history and watchlists go with it, through
--   ON DELETE CASCADE. Guests (anonymous users) can call it too.
--
-- How to run it (Supabase dashboard, SQL Editor)
--   1. Run ONLY the check below (step A) and read the result. The editor shows
--      only the last result, so run it by itself.
--      public.profiles, public.swipe_history and public.watchlists must all be
--      listed with deletes_with_user = true. If one is missing or false, STOP.
--      Any other table outside the auth schema that is listed with false would
--      block the deletion, so stop for that too.
--   2. Then run step B.
--   Try it on a throwaway account first.
--
-- How to undo it
--   drop function public.delete_my_account();
--   This removes the function only. Accounts already deleted cannot be restored.

-- STEP A (reads only): what refers to auth.users in the live database.
select conrelid::regclass as table_name,
       confdeltype = 'c' as deletes_with_user,
       pg_get_constraintdef(oid) as definition
from pg_constraint
where contype = 'f' and confrelid = 'auth.users'::regclass
order by 1;

-- STEP B: the function.
begin;

create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller uuid := auth.uid();
begin
  if caller is null then
    raise exception 'Not signed in: there is no account to delete';
  end if;
  -- No error when the row is already gone, so the app can ask again.
  delete from auth.users where id = caller;
end;
$$;

revoke all on function public.delete_my_account() from public, anon, service_role;
grant execute on function public.delete_my_account() to authenticated;

commit;
