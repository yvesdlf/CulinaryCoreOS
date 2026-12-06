-- ---------------------------------------------------------------------------
-- What each person sees first: role defaults and personal layouts (0143)
-- ---------------------------------------------------------------------------
-- owner@ (OWNER) curates; chef@ and staff@ are both CHEF, but only chef@ may
-- write the ADMIN section. So: a role default is set by somebody who may
-- write ADMIN and refused for somebody who may not; a person's own layout
-- wins over their role's; nobody reads anybody else's; and a layout cannot
-- be written into another venue.
-- ---------------------------------------------------------------------------

begin;

select id as demo from organizations where name = 'Demo Kitchen' \gset
select id as elsewhere from organizations where name <> 'Demo Kitchen' limit 1 \gset

set local role authenticated;

select '── nothing set: no row, the app''s own order ───────────────────';

select t.act_as('a0000000-0000-0000-0000-000000000004', 'staff@test.local');
select t.expect_value($$
  select count(*)::text from public.my_screen_layout('DASHBOARD')$$,
  'with nothing saved there is no layout to apply', '0');

select '── a role default: set by an ADMIN writer, refused otherwise ─────';

select t.expect_refused($$
  select public.save_role_screen_layout('DASHBOARD', 'CHEF', array['money']) $$,
  'somebody who may not write ADMIN cannot set a role''s default',
  'row-level security');

select t.act_as('a0000000-0000-0000-0000-000000000001', 'owner@test.local');
select public.save_role_screen_layout('DASHBOARD', 'CHEF', array['pace', 'money', 'units']);

select t.act_as('a0000000-0000-0000-0000-000000000004', 'staff@test.local');
select t.expect_value($$
  select array_to_string(items, ',') || ' / ' || source
    from public.my_screen_layout('DASHBOARD')$$,
  'a chef with nothing of their own gets the chef default, and is told so',
  'pace,money,units / ROLE');

select '── a person''s own layout wins, and stays theirs ──────────────────';

select public.save_my_screen_layout('DASHBOARD', array['units']);
select t.expect_value($$
  select array_to_string(items, ',') || ' / ' || source
    from public.my_screen_layout('DASHBOARD')$$,
  'their own layout over the role''s', 'units / PERSON');

select public.save_my_screen_layout('DASHBOARD', array['money', 'units']);
select t.expect_value($$
  select array_to_string(items, ',') from public.my_screen_layout('DASHBOARD')$$,
  'saving again replaces it, not a second row', 'money,units');

select t.act_as('a0000000-0000-0000-0000-000000000002', 'chef@test.local');
select t.expect_value($$
  select array_to_string(items, ',') || ' / ' || source
    from public.my_screen_layout('DASHBOARD')$$,
  'another chef still gets the default, not the colleague''s',
  'pace,money,units / ROLE');

select t.expect_value($$
  select count(*)::text from public.screen_layouts
   where user_id = 'a0000000-0000-0000-0000-000000000004'$$,
  'nobody reads another person''s layout', '0');

select t.expect_value($$
  with d as (
    delete from public.screen_layouts
     where user_id = 'a0000000-0000-0000-0000-000000000004' returning 1)
  select count(*)::text from d$$,
  'nor deletes it', '0');

select '── the shape of a layout ────────────────────────────────────────';

select t.expect_refused($$
  select public.save_my_screen_layout('DASHBOARD', array['Money; drop table x']) $$,
  'a key that is not a registry key is refused', 'screen_layouts_items_shape');

select t.expect_refused($$
  insert into public.screen_layouts (org_id, surface, role, user_id, items)
  values (public.auth_default_org_id(), 'REPORTS', 'CHEF',
          'a0000000-0000-0000-0000-000000000002', '{}') $$,
  'a layout is a role''s or a person''s, never both', 'screen_layouts_one_owner');

select t.expect_refused($$
  select * from public.my_screen_layout('ELSEWHERE') $$,
  'only the two surfaces', 'DASHBOARD or REPORTS');

select '── venues and signed-out callers ────────────────────────────────';

select t.act_as('a0000000-0000-0000-0000-000000000001', 'owner@test.local');
select t.expect_refused(format($$
  insert into public.screen_layouts (org_id, surface, role, items)
  values (%L, 'DASHBOARD', 'OWNER', array['money']) $$, :'elsewhere'),
  'not even an owner writes a layout into a venue they are not in',
  'row-level security');

select t.expect_value($$
  select (has_function_privilege('anon', 'public.my_screen_layout(text)', 'execute')
       or has_function_privilege('anon', 'public.save_my_screen_layout(text,text[])', 'execute')
       or has_table_privilege('anon', 'public.screen_layouts', 'select'))::text$$,
  'a signed-out caller is granted none of it', 'false');

rollback;
