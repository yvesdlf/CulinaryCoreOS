-- ---------------------------------------------------------------------------
-- 95. Who reads costs, supplier prices, orders and pay (0156–0159)
-- ---------------------------------------------------------------------------
-- Every default role, against the same rows, by querying the database
-- directly: what the screens show is not the control. The members are made
-- by inserting into organization_members, so the defaults are the seed
-- trigger's and not a fixture's.
--
--   owner      a…01 (fixture)       everything
--   admin      a…951                costs and prices; no pay
--   chef       a…952                costs and prices; no pay
--   cook       a…953 VIEWER         recipes; no costs, prices, orders or pay
--   staff      a…954 employee only  their own shifts and payslip
--   colleague  a…955 employee only
--   outsider   a…956 owner of another venue
-- ---------------------------------------------------------------------------

begin;
select id as demo from organizations where name = 'Demo Kitchen' \gset

insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                        email_confirmed_at, created_at, updated_at)
select u.id::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       u.email, 'x', now(), now(), now()
  from (values
    ('a0000000-0000-0000-0000-000000000951', 'admin95@test.local'),
    ('a0000000-0000-0000-0000-000000000952', 'chef95@test.local'),
    ('a0000000-0000-0000-0000-000000000953', 'cook95@test.local'),
    ('a0000000-0000-0000-0000-000000000954', 'staff95@test.local'),
    ('a0000000-0000-0000-0000-000000000955', 'colleague95@test.local'),
    ('a0000000-0000-0000-0000-000000000956', 'outsider95@test.local')) as u(id, email);

insert into organization_members (organization_id, user_id, role) values
  (:'demo', 'a0000000-0000-0000-0000-000000000951', 'ADMIN'),
  (:'demo', 'a0000000-0000-0000-0000-000000000952', 'CHEF'),
  (:'demo', 'a0000000-0000-0000-0000-000000000953', 'VIEWER');

insert into organizations (id, name, slug)
values ('b0000000-0000-4000-8000-000000950000', 'Other Kitchen 95', 'other-95');
insert into organization_members (organization_id, user_id, role)
values ('b0000000-0000-4000-8000-000000950000', 'a0000000-0000-0000-0000-000000000956', 'OWNER');

-- The catalogue, with a figure in every protected column.
insert into products (id, org_id, category, name, pack_unit, pack_qty, units_per_pack,
                      buying_price_per_pack, buying_price_per_unit,
                      nett_price_per_unit, gross_price_per_unit)
values ('b0000000-0000-4000-8000-000000950001', :'demo', 'Dry', 'Test flour 95', 'kg', 1, 1,
        900, 900, 1000, 950),
       ('b0000000-0000-4000-8000-000000950002', 'b0000000-0000-4000-8000-000000950000',
        'Dry', 'Elsewhere flour 95', 'kg', 1, 1, 400, 400, 500, 450);
insert into sub_recipes (id, org_id, name, total_cost, cost_per_unit)
values ('b0000000-0000-4000-8000-000000950010', :'demo', 'Test dough 95', 3000, 300);
insert into recipes (id, org_id, name, total_cost, total_cog, gross_profit, food_cost_percent, menu_price)
values ('b0000000-0000-4000-8000-000000950020', :'demo', 'Test bread 95', 100, 110, 390, 22, 500);
insert into recipe_lines (recipe_id, org_id, line_number, product_id, nett_qty, nett_unit,
                          cost_per_unit, line_cost)
values ('b0000000-0000-4000-8000-000000950020', :'demo', 1,
        'b0000000-0000-4000-8000-000000950001', 0.1, 'kg', 1000, 100);
insert into stock_movements (id, org_id, product_id, kind, quantity, unit, unit_cost, reason)
values ('b0000000-0000-4000-8000-000000950030', :'demo', 'b0000000-0000-4000-8000-000000950001',
        'WASTE', -1, 'kg', 950, 'test');
insert into suppliers (id, org_id, name)
values ('b0000000-0000-4000-8000-000000950040', :'demo', 'Test mill 95');
insert into product_suppliers (id, org_id, product_id, supplier_id, pack_price, price_per_unit)
values ('b0000000-0000-4000-8000-000000950041', :'demo', 'b0000000-0000-4000-8000-000000950001',
        'b0000000-0000-4000-8000-000000950040', 900, 900);
insert into supplier_prices (org_id, product_supplier_id, pack_price)
values (:'demo', 'b0000000-0000-4000-8000-000000950041', 900);
insert into purchase_orders (id, org_id, reference, supplier_id)
values ('b0000000-0000-4000-8000-000000950042', :'demo', 'PO-95', 'b0000000-0000-4000-8000-000000950040');

-- Two employees, one run with a line each, approved.
insert into employees (id, org_id, employee_number, first_name, last_name, user_id) values
  ('b0000000-0000-4000-8000-000000950051', :'demo', 'T-951', 'Sam', 'Staff', 'a0000000-0000-0000-0000-000000000954'),
  ('b0000000-0000-4000-8000-000000950052', :'demo', 'T-952', 'Cal', 'Colleague', 'a0000000-0000-0000-0000-000000000955');
insert into pay_rates (org_id, employee_id, basis, amount, effective_from, set_by_email) values
  (:'demo', 'b0000000-0000-4000-8000-000000950051', 'HOURLY', 11, current_date - 400, 'owner@test.local'),
  (:'demo', 'b0000000-0000-4000-8000-000000950052', 'HOURLY', 22, current_date - 400, 'owner@test.local');
insert into payroll_runs (id, org_id, period_from, period_to, status, approved_at, exported_at)
values ('b0000000-0000-4000-8000-000000950060', :'demo', current_date - 380, current_date - 374,
        'EXPORTED', now(), now());
insert into payroll_lines (org_id, run_id, employee_id, employee_number, employee_name, hours, rate, gross) values
  (:'demo', 'b0000000-0000-4000-8000-000000950060', 'b0000000-0000-4000-8000-000000950051', 'T-951', 'Sam Staff', 10, 11, 110),
  (:'demo', 'b0000000-0000-4000-8000-000000950060', 'b0000000-0000-4000-8000-000000950052', 'T-952', 'Cal Colleague', 10, 22, 220);
insert into shifts (org_id, employee_id, starts_at, ends_at, status) values
  (:'demo', 'b0000000-0000-4000-8000-000000950051', now() + interval '1 day', now() + interval '1 day 8 hours', 'PUBLISHED'),
  (:'demo', 'b0000000-0000-4000-8000-000000950052', now() + interval '2 day', now() + interval '2 day 8 hours', 'PUBLISHED');

set local role authenticated;

select '── the defaults the seed gave' as "──";

select t.act_as('a0000000-0000-0000-0000-000000000001', 'owner@test.local');
select t.expect_value($$
  select string_agg(user_id::text || '=' || section_code || ':' || level, ', '
                    order by user_id, section_code)
    from member_access
   where user_id::text like 'a0000000-0000-0000-0000-00000000095%'
     and section_code in ('COSTS', 'SUPPLIER_PRICES', 'PAY', 'PAY_APPROVE', 'PURCHASING')$$,
  'admin and chef get costs, prices and orders; the cook none of them; nobody gets pay',
  'a0000000-0000-0000-0000-000000000951=COSTS:WRITE, a0000000-0000-0000-0000-000000000951=PURCHASING:WRITE, '
  || 'a0000000-0000-0000-0000-000000000951=SUPPLIER_PRICES:WRITE, '
  || 'a0000000-0000-0000-0000-000000000952=COSTS:WRITE, a0000000-0000-0000-0000-000000000952=PURCHASING:WRITE, '
  || 'a0000000-0000-0000-0000-000000000952=SUPPLIER_PRICES:WRITE');

select '── the columns themselves' as "──";

select t.expect_value($$
  select coalesce(string_agg(p.table_name || '.' || p.column_name, ', '), '')
    from protected_columns p
   where has_column_privilege('authenticated', format('public.%I', p.table_name), p.column_name, 'SELECT')$$,
  'no signed-in user can select a protected column', '');
select t.expect_value($$
  select coalesce(string_agg(c.table_name || '.' || c.column_name, ', '), '')
    from information_schema.columns c
   where c.table_schema = 'public'
     and c.table_name in (select table_name from protected_columns)
     and not exists (select 1 from protected_columns p
                      where p.table_name = c.table_name and p.column_name = c.column_name)
     and not has_column_privilege('authenticated', format('public.%I', c.table_name), c.column_name, 'SELECT')$$,
  'and every other column of those tables is still selectable — a new one must be granted', '');

select '── the owner' as "──";

select t.expect_value($$select total_cost::text from recipe_costs
   where id = 'b0000000-0000-4000-8000-000000950020'$$, 'reads a recipe cost', '100.00000');
select t.expect_value($$select line_cost::text from recipe_line_costs
   where recipe_id = 'b0000000-0000-4000-8000-000000950020'$$, 'and a line cost', '100.00000');
select t.expect_value($$select buying_price_per_pack::text from product_buying_prices
   where id = 'b0000000-0000-4000-8000-000000950001'$$, 'and a buying price', '900.00000');
select t.expect_value($$select count(*)::text from payroll_lines_for('b0000000-0000-4000-8000-000000950060')$$,
  'and every payroll line', '2');
select t.expect_value($$select count(*)::text from payroll_read_log
   where run_id = 'b0000000-0000-4000-8000-000000950060' and what = 'PAYROLL_LINES'
     and reader_email = 'owner@test.local' and rows_read = 2$$,
  'and that read is in the log, with who and how many', '1');
select t.expect_refused($$select total_cost from recipes$$,
  'even the owner reads a cost through its gate, not the table', 'permission denied');

select '── the cook' as "──";

select t.act_as('a0000000-0000-0000-0000-000000000953', 'cook95@test.local');
select t.expect_value($$select name from recipes where id = 'b0000000-0000-4000-8000-000000950020'$$,
  'reads the recipe', 'Test bread 95');
select t.expect_value($$select nett_qty::text || ' ' || nett_unit from recipe_lines
   where recipe_id = 'b0000000-0000-4000-8000-000000950020'$$,
  'and what goes into it', '0.1 kg');
select t.expect_value($$select name from sub_recipes where id = 'b0000000-0000-4000-8000-000000950010'$$,
  'and the sub-recipe', 'Test dough 95');
select t.expect_refused($$select total_cost from recipes$$, 'but not the recipe cost column', 'permission denied');
select t.expect_refused($$select line_cost from recipe_lines$$, 'nor a line cost', 'permission denied');
select t.expect_refused($$select cost_per_unit from sub_recipes$$, 'nor a sub-recipe cost', 'permission denied');
select t.expect_refused($$select nett_price_per_unit from products$$, 'nor an ingredient cost', 'permission denied');
select t.expect_refused($$select buying_price_per_pack from products$$, 'nor a buying price', 'permission denied');
select t.expect_refused($$select unit_cost from stock_movements$$, 'nor the cost of a movement', 'permission denied');
select t.expect_refused($$select * from recipes$$, 'and "select *" is refused, not quietly trimmed', 'permission denied');
select t.expect_value($$select (select count(*) from recipe_costs) + (select count(*) from recipe_line_costs)
   + (select count(*) from sub_recipe_costs) + (select count(*) from sub_recipe_line_costs)
   + (select count(*) from product_costs) + (select count(*) from product_buying_prices)
   + (select count(*) from stock_movement_costs)$$::text,
  'every cost gate returns nothing to the cook', '0');
select t.expect_value($$select count(*)::text from product_suppliers$$, 'no supplier links', '0');
select t.expect_value($$select count(*)::text from supplier_prices$$, 'no supplier price lists', '0');
select t.expect_value($$select count(*)::text from purchase_orders$$, 'no orders', '0');
select t.expect_value($$select coalesce(string_agg(coalesce(recipe_cost::text, 'null'), ','), 'none')
   from menu_item_pricing where recipe_id = 'b0000000-0000-4000-8000-000000950020'$$,
  'a menu price list carries no cost', 'none');
select t.expect_value($$select coalesce(max(total_cost), 0)::text from cost_of_goods_daily$$,
  'and the cost of goods is nothing to them', '0.00000');
select t.expect_value($$select count(*)::text from contract_price_for(
     'b0000000-0000-4000-8000-000000950001', 'b0000000-0000-4000-8000-000000950040') p
   where p is not null$$, 'nor does a contract price answer', '0');
select t.expect_value($$select count(*)::text from payroll_runs$$, 'no payroll runs', '0');
select t.expect_refused($$select gross from payroll_lines$$, 'no payroll lines from the table', 'permission denied');
select t.expect_refused($$select * from payroll_lines_for('b0000000-0000-4000-8000-000000950060')$$,
  'nor through the function', 'no such payroll run');
select t.expect_value($$select count(*)::text from pay_rates_list((select id from organizations where name = 'Demo Kitchen'))$$,
  'no pay rates', '0');
select t.expect_value($$with u as (update recipes set name = 'renamed'
     where id = 'b0000000-0000-4000-8000-000000950020' returning 1)
   select count(*)::text from u$$, 'and a viewer saves nothing', '0');

select '── the chef' as "──";

select t.act_as('a0000000-0000-0000-0000-000000000952', 'chef95@test.local');
select t.expect_value($$select total_cost::text from recipe_costs
   where id = 'b0000000-0000-4000-8000-000000950020'$$, 'reads the recipe cost', '100.00000');
select t.expect_value($$select gross_price_per_unit::text from product_costs
   where id = 'b0000000-0000-4000-8000-000000950001'$$, 'and the ingredient cost', '950.00000');
select t.expect_value($$select count(*)::text from product_suppliers
   where id = 'b0000000-0000-4000-8000-000000950041'$$, 'and the supplier link', '1');
select t.expect_value($$select count(*)::text from purchase_orders
   where id = 'b0000000-0000-4000-8000-000000950042'$$, 'and the order', '1');
select t.expect_value($$select count(*)::text from payroll_runs$$, 'but no payroll runs', '0');
select t.expect_refused($$select * from payroll_lines_for('b0000000-0000-4000-8000-000000950060')$$,
  'no payroll lines', 'no such payroll run');
select t.expect_value($$select count(*)::text from pay_rates_list((select id from organizations where name = 'Demo Kitchen'))$$,
  'no pay rates', '0');
select t.expect_value($$select count(*)::text from labour_cost_daily$$, 'and no labour cost by person', '0');
select t.expect_value($$select count(*)::text from my_payslips()$$, 'and, not being an employee, no payslip', '0');

select '── the admin' as "──";

select t.act_as('a0000000-0000-0000-0000-000000000951', 'admin95@test.local');
select t.expect_value($$select count(*)::text from recipe_costs
   where id = 'b0000000-0000-4000-8000-000000950020'$$, 'reads costs', '1');
select t.expect_value($$select count(*)::text from payroll_runs$$, 'but not pay, until an owner grants it', '0');

select '── the staff member' as "──";

select t.act_as('a0000000-0000-0000-0000-000000000954', 'staff95@test.local');
select t.expect_value($$select gross::text from my_payslips()$$, 'reads their own payslip', '110.00000');
select t.expect_value($$select count(*)::text from my_payslips()$$, 'and only their own', '1');
select t.expect_refused($$select gross from payroll_lines$$, 'not the table', 'permission denied');
select t.expect_value($$select count(*)::text from pay_rates_list((select id from organizations where name = 'Demo Kitchen'))$$,
  'no rates, theirs or anybody''s', '0');
select t.expect_value($$select count(*)::text from shifts$$,
  'their own shift, and not the colleague''s', '1');
select t.expect_value($$select count(*)::text from recipes$$, 'and, not a member, no recipes', '0');
select t.expect_value($$select count(*)::text from payroll_read_log$$,
  'nor the log of who read pay', '0');

select '── another venue' as "──";

select t.act_as('a0000000-0000-0000-0000-000000000956', 'outsider95@test.local');
select t.expect_value($$select count(*)::text from recipes where org_id = (select id from organizations where name = 'Demo Kitchen')$$,
  'an owner elsewhere reads none of this venue''s recipes', '0');
select t.expect_value($$select count(*)::text from product_costs$$,
  'and only their own costs', '1');
select t.expect_value($$select (select count(*) from recipe_costs) + (select count(*) from product_buying_prices
   where org_id = (select id from organizations where name = 'Demo Kitchen'))$$::text,
  'none of this venue''s', '0');
select t.expect_value($$select count(*)::text from payroll_runs$$, 'none of its payroll runs', '0');
select t.expect_refused($$select * from payroll_lines_for('b0000000-0000-4000-8000-000000950060')$$,
  'nor its lines', 'no such payroll run');
select t.expect_value($$select count(*)::text from pay_rates_list((select id from organizations where name = 'Demo Kitchen'))$$,
  'nor its rates', '0');
select t.expect_value($$select count(*)::text from purchase_orders where org_id = (select id from organizations where name = 'Demo Kitchen')$$,
  'nor its orders', '0');

select '── a write without costs does not change a cost' as "──";

reset role;
select t.act_as_nobody();
update member_access set level = 'NONE'
 where org_id = :'demo' and user_id = 'a0000000-0000-0000-0000-000000000951'
   and section_code = 'COSTS' and business_unit_id is null;
set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-000000000951', 'admin95@test.local');
select t.expect_ok($$update recipes set total_cost = 1, name = 'Test bread 95b'
   where id = 'b0000000-0000-4000-8000-000000950020'$$, 'an admin without costs edits the recipe');
select t.expect_ok($$insert into stock_movements (id, org_id, product_id, kind, quantity, unit, unit_cost, reason)
   values ('b0000000-0000-4000-8000-000000950031', (select id from organizations where name = 'Demo Kitchen'),
           'b0000000-0000-4000-8000-000000950001', 'WASTE', -1, 'kg', 1, 'test')$$,
  'and records waste with a cost of their own choosing');
select t.act_as('a0000000-0000-0000-0000-000000000001', 'owner@test.local');
select t.expect_value($$select r.name || ' ' || c.total_cost::text from recipes r
   join recipe_costs c on c.id = r.id where r.id = 'b0000000-0000-4000-8000-000000950020'$$,
  'the name changed and the cost did not', 'Test bread 95b 100.00000');
select t.expect_value($$select unit_cost::text from stock_movement_costs
   where id = 'b0000000-0000-4000-8000-000000950031'$$,
  'the waste is costed at the catalogue price, not theirs', '950.00000');

select '── approving pay' as "──";

reset role;
select t.act_as_nobody();
insert into payroll_runs (id, org_id, period_from, period_to, built_by_id, built_by_email) values
  ('b0000000-0000-4000-8000-000000950061', :'demo', current_date - 360, current_date - 354,
   'a0000000-0000-0000-0000-000000000001', 'owner@test.local');
set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-000000000952', 'chef95@test.local');
select t.expect_refused($$select approve_payroll_run('b0000000-0000-4000-8000-000000950061')$$,
  'a chef cannot approve payroll', 'cannot approve payroll');
select t.act_as('a0000000-0000-0000-0000-000000000001', 'owner@test.local');
select t.expect_refused($$select export_payroll_run('b0000000-0000-4000-8000-000000950061')$$,
  'an unapproved run is not exported', 'not approved');

reset role;
select t.act_as_nobody();
insert into member_access (org_id, user_id, section_code, level)
values (:'demo', 'a0000000-0000-0000-0000-000000000951', 'PAY_APPROVE', 'WRITE');
set local role authenticated;
select t.act_as('a0000000-0000-0000-0000-000000000001', 'owner@test.local');
select t.expect_refused($$select approve_payroll_run('b0000000-0000-4000-8000-000000950061')$$,
  'the builder does not approve their own run while someone else could',
  'someone else approves it');
select t.act_as('a0000000-0000-0000-0000-000000000951', 'admin95@test.local');
select t.expect_ok($$select approve_payroll_run('b0000000-0000-4000-8000-000000950061')$$,
  'a second person with the grant approves it');
select t.act_as('a0000000-0000-0000-0000-000000000001', 'owner@test.local');
select t.expect_value($$select approved_by_email || ' ' || approved_without_second_person::text
   from payroll_runs where id = 'b0000000-0000-4000-8000-000000950061'$$,
  'and the run says who', 'admin95@test.local false');

select '── membership goes through the server' as "──";

select t.act_as('a0000000-0000-0000-0000-000000000001', 'owner@test.local');
select t.expect_refused($$insert into organization_members (organization_id, user_id, role)
   values ((select id from organizations where name = 'Demo Kitchen'), 'a0000000-0000-0000-0000-000000000954', 'CHEF')$$,
  'not even an owner writes the member list directly', 'permission denied');
select t.expect_refused($$update organization_members set role = 'ADMIN'
   where user_id = 'a0000000-0000-0000-0000-000000000953'$$,
  'nor changes a role on the table', 'permission denied');
select t.expect_refused($$insert into organization_invitations (organization_id, email, role)
   values ((select id from organizations where name = 'Demo Kitchen'), 'x95@test.local', 'CHEF')$$,
  'nor writes an invitation', 'permission denied');
select t.expect_ok($$select invite_member((select id from organizations where name = 'Demo Kitchen'), ' New95@Test.local ', 'VIEWER')$$,
  'an owner invites through the server');
select t.expect_value($$select email || ' ' || role::text from organization_invitations
   where email = 'new95@test.local'$$, 'the address tidied, the role kept', 'new95@test.local VIEWER');
select t.expect_refused($$select invite_member((select id from organizations where name = 'Demo Kitchen'), 'new95@test.local', 'CHEF')$$,
  'a second open invitation for the same person is refused', 'open invitation');
select t.expect_ok($$select set_member_role((select id from organizations where name = 'Demo Kitchen'),
   'a0000000-0000-0000-0000-000000000953', 'CHEF')$$, 'the cook is made a chef');
select t.expect_value($$select level::text from member_access
   where user_id = 'a0000000-0000-0000-0000-000000000953' and section_code = 'COSTS'$$,
  'and gets a chef''s costs', 'WRITE');
select t.expect_ok($$select set_member_role((select id from organizations where name = 'Demo Kitchen'),
   'a0000000-0000-0000-0000-000000000952', 'VIEWER')$$, 'the chef is made a viewer');
select t.expect_value($$select count(*)::text from member_access
   where user_id = 'a0000000-0000-0000-0000-000000000952' and section_code in ('COSTS', 'SUPPLIER_PRICES', 'PURCHASING')$$,
  'and keeps none of a chef''s costs, prices or orders', '0');
select t.act_as('a0000000-0000-0000-0000-000000000951', 'admin95@test.local');
select t.expect_refused($$select set_member_role((select id from organizations where name = 'Demo Kitchen'),
   'a0000000-0000-0000-0000-000000000953', 'OWNER')$$,
  'an admin cannot make an owner', 'only an owner');
select t.expect_refused($$select remove_member((select id from organizations where name = 'Demo Kitchen'),
   'a0000000-0000-0000-0000-000000000951')$$,
  'nor remove themself', 'your own membership');
select t.expect_ok($$select remove_member((select id from organizations where name = 'Demo Kitchen'),
   'a0000000-0000-0000-0000-000000000953')$$, 'an admin removes a member');
select t.expect_value($$select count(*)::text from member_access
   where user_id = 'a0000000-0000-0000-0000-000000000953'$$, 'and their access goes with them', '0');
select t.act_as('a0000000-0000-0000-0000-000000000952', 'chef95@test.local');
select t.expect_refused($$select invite_member((select id from organizations where name = 'Demo Kitchen'), 'y95@test.local', 'CHEF')$$,
  'a viewer invites nobody', 'only owners and administrators');

reset role;
rollback;
