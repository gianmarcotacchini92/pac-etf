begin;
create function pac_etf.save_allocation(p_request_id uuid,p_changes jsonb,p_amount text,p_settings_expected integer,p_settings_op uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=pac_etf.require_owner(); ch jsonb; h pac_etf.holdings%rowtype; prior jsonb; ops jsonb:='[]'; t text; v numeric; seen uuid[]:='{}'; hid uuid;
begin
 if p_request_id is null or p_settings_op is null or p_settings_expected is null or p_settings_expected<1 or jsonb_typeof(p_changes) is distinct from 'array' or jsonb_array_length(p_changes)>500 then raise exception 'PAC_INVALID_ALLOCATION';end if;
 if p_amount is null or (p_amount<>'' and p_amount !~ '^[0-9]{1,12}([.][0-9]{1,2})?$') then raise exception 'PAC_INVALID_AMOUNT';end if;
 perform pg_advisory_xact_lock(hashtextextended('pac_etf:'||u::text,0));
 for ch in select value from jsonb_array_elements(p_changes) loop
   if jsonb_typeof(ch) is distinct from 'object' or ch-'holding_id'-'expected_revision'-'operation_id'-'target'<>'{}'::jsonb or jsonb_typeof(ch->'expected_revision') is distinct from 'number' or (ch->>'expected_revision') !~ '^[1-9][0-9]*$' or jsonb_typeof(ch->'target') is distinct from 'string' then raise exception 'PAC_INVALID_ALLOCATION';end if;
   hid:=(ch->>'holding_id')::uuid;
   if hid is null or hid=any(seen) or (ch->>'operation_id') is null then raise exception 'PAC_INVALID_ALLOCATION';end if;
   seen:=array_append(seen,hid);
   t:=ch->>'target';
   if t<>'' then
     if t !~ '^[0-9]{1,3}([.][0-9]{1,4})?$' then raise exception 'PAC_INVALID_TARGET';end if;
     v:=t::numeric;if v>100 then raise exception 'PAC_INVALID_TARGET';end if;
   end if;
   select * into h from pac_etf.holdings where owner_id=u and holding_id=hid and revision=(ch->>'expected_revision')::integer and not archived;
   if not found then raise exception 'PAC_STALE_REVISION' using errcode='40001';end if;
   ops:=ops||jsonb_build_array(jsonb_build_object('type','holding','holding_id',hid,'expected_revision',h.revision,'operation_id',ch->>'operation_id','isin',h.isin,'quantity',h.quantity,'average_price',h.average_price,'payload',h.payload||jsonb_build_object('target',case when t='' then to_jsonb(''::text) else to_jsonb(v) end)));
 end loop;
 select payload into prior from pac_etf.rule_revisions where owner_id=u and rule_type='settings' and revision=p_settings_expected;
 if not found then raise exception 'PAC_STALE_REVISION' using errcode='40001';end if;
 ops:=ops||jsonb_build_array(jsonb_build_object('type','rule','rule_type','settings','expected_revision',p_settings_expected,'operation_id',p_settings_op,'payload',prior||jsonb_build_object('allocAmount',p_amount)));
 return pac_etf.write_batch(p_request_id,ops);
end $$;
revoke all on function pac_etf.save_allocation(uuid,jsonb,text,integer,uuid) from public,anon,authenticated;
grant execute on function pac_etf.save_allocation(uuid,jsonb,text,integer,uuid) to authenticated;
create function public.pac_v2_save_allocation(p_request_id uuid,p_changes jsonb,p_amount text,p_settings_expected integer,p_settings_op uuid) returns jsonb
language sql security invoker set search_path='' as $$select pac_etf.save_allocation(p_request_id,p_changes,p_amount,p_settings_expected,p_settings_op)$$;
revoke all on function public.pac_v2_save_allocation(uuid,jsonb,text,integer,uuid) from public,anon,authenticated;
grant execute on function public.pac_v2_save_allocation(uuid,jsonb,text,integer,uuid) to authenticated;
commit;
