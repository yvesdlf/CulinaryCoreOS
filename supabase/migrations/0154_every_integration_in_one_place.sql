-- ---------------------------------------------------------------------------
-- Every integration in one place, and never a secret
-- ---------------------------------------------------------------------------
-- P7.5 of docs/IMPLEMENTATION_CHECKLIST.md.
--
-- Each integration kept its own state on its own screen: channels and their
-- deliveries under Settings → Messaging, the accounting export and its
-- mappings under Purchasing, till files under Revenue. Nobody could see at a
-- glance which ones were set up, which had last run, and which were failing.
--
-- integration_status(org) returns one row per integration:
--   state          NOT_CONFIGURED | CONFIGURED | FAILING | AWAITING_PROVIDER
--   last_activity  when it last did something
--   errors         how many failures are outstanding
--   last_error     the most recent one, in the provider's or rule's words
--   detail         what is set up: mappings, key stored or not
--
-- "Not configured" is a state, not an error: a venue that sends no WhatsApp
-- is not broken. AWAITING_PROVIDER is an integration the platform does not
-- have yet because the provider has not been chosen or has not given access.
--
-- Definer rights, for owners and admins only: the rows come from three
-- sections, and a partial view built from whatever the caller happens to
-- read would show a configured integration as "not configured". It returns
-- whether a provider key is stored, never the key, and never a channel's
-- config.
-- ---------------------------------------------------------------------------

create or replace function public.integration_status(p_org uuid)
returns table (integration text, area text, state text, last_activity timestamptz,
               errors bigint, last_error text, detail text)
language plpgsql stable security definer
set search_path = ''
as $$
#variable_conflict use_column
begin
  if not public.auth_is_admin(p_org) then
    raise exception 'only an owner or admin can see the integrations' using errcode = '42501';
  end if;

  return query
  -- Outbound message channels.
  select c.name, 'Messaging'::text,
         case when not c.enabled then 'NOT_CONFIGURED'
              when f.n > 0 then 'FAILING'
              else 'CONFIGURED' end,
         s.last_sent, coalesce(f.n, 0), f.last_error,
         case when c.enabled then 'Enabled' else 'Not enabled' end
           || case when c.kind = 'EMAIL' or c.kind = 'WHATSAPP'
                   then case when c.has_secret then '; provider key stored' else '; no provider key stored' end
                   else '' end
    from public.message_channels c
    left join lateral (
      select max(d.sent_at) as last_sent from public.message_deliveries d
       where d.org_id = c.org_id and d.kind = c.kind and d.status = 'SENT') s on true
    left join lateral (
      select count(*) as n,
             (array_agg(d.last_error order by d.updated_at desc))[1] as last_error
        from public.message_deliveries d
       where d.org_id = c.org_id and d.kind = c.kind and d.status = 'FAILED') f on true
   where c.org_id = p_org and c.kind <> 'IN_APP'

  union all
  -- Accounting export, as a file today.
  select 'Accounting export (file)', 'Purchasing',
         case when m.n = 0 then 'NOT_CONFIGURED'
              when x.failed > 0 then 'FAILING'
              else 'CONFIGURED' end,
         e.last_export, coalesce(x.failed, 0), x.last_error,
         m.n || ' account mappings; ' || coalesce(e.n, 0) || ' exports'
    from (select count(*) as n from public.account_mappings where org_id = p_org) m
    cross join (select max(created_at) as last_export, count(*) as n
                  from public.accounting_exports where org_id = p_org) e
    cross join (select count(*) filter (where posting_status = 'FAILED') as failed,
                       (array_agg(last_error order by updated_at desc)
                          filter (where posting_status = 'FAILED'))[1] as last_error
                  from public.accounting_export_items where org_id = p_org) x

  union all
  -- Till files.
  select 'Till file import', 'Revenue',
         case when b.n = 0 then 'NOT_CONFIGURED'
              when b.last_status = 'REFUSED' then 'FAILING'
              else 'CONFIGURED' end,
         b.last_at, b.refused_recent, b.last_refusal,
         b.n || ' files read'
    from (select count(*) as n, max(created_at) as last_at,
                 (array_agg(status order by created_at desc))[1] as last_status,
                 count(*) filter (where status = 'REFUSED' and created_at > now() - interval '30 days')
                   as refused_recent,
                 (array_agg(refusal order by created_at desc) filter (where status = 'REFUSED'))[1]
                   as last_refusal
            from public.pos_import_batches where org_id = p_org) b

  union all
  -- Not built: each waits on a provider the owner has to choose or obtain.
  select v.name, v.area, 'AWAITING_PROVIDER', null::timestamptz, 0::bigint, null::text, v.detail
    from (values
      ('Xero or QuickBooks', 'Purchasing', 'Waiting on the choice of provider (P1.5)'),
      ('POS live feed', 'Revenue', 'Waiting on the POS vendor (P2.5); till files work today'),
      ('SevenRooms', 'Reservations', 'Waiting on partner API access (P3)'),
      ('Property management system', 'Housekeeping', 'Waiting on the PMS (P4)'),
      ('Teamtailor', 'People', 'Waiting on partner access (P5.3)'),
      ('Invoice extraction', 'Purchasing', 'Waiting on the choice of service (P6.3)')
    ) as v(name, area, detail);
end $$;

revoke all on function public.integration_status(uuid) from public, anon;
grant execute on function public.integration_status(uuid) to authenticated;
