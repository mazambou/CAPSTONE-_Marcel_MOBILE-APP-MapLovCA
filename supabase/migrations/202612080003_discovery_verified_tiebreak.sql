-- Strict tie-break only: retain every filter, priority and existing public wrapper.
begin;
do $$
declare target regprocedure; original text; patched text;
begin
 target:=coalesce(to_regprocedure('private.discover_profiles_page(text,jsonb,jsonb,integer)'),
   to_regprocedure('public.discover_profiles_page(text,jsonb,jsonb,integer)'));
 if target is null then raise exception 'Discovery engine missing'; end if;
 original:=pg_get_functiondef(target); patched:=original;
 if position('sort_verified' in original)>0 then raise exception 'Verified tie-break already exists; review migration history'; end if;
 patched:=replace(patched,'declare', 'declare'||chr(10)||'  verified_order boolean;');
 patched:=replace(patched,
   'if cursor_value is not null and not (cursor_value ? ''tier'') then cursor_value := null; end if;',
   'if cursor_value is not null and not (cursor_value ? ''tier'') then cursor_value := null; end if;'||chr(10)||
   '  verified_order := cursor_value is null or (cursor_value ? ''verified'');');
 -- Legacy cursor chains keep their original order and do not emit the new key.
 patched:=replace(patched,'extract(epoch from created_at)::bigint as sort_created',
   'case when verified_order and is_verified then 1 else 0 end::integer as sort_verified,'||chr(10)||
   '      extract(epoch from created_at)::bigint as sort_created');
 patched:=replace(patched,'cached_compatibility, sort_created, id','cached_compatibility, sort_created, sort_verified, id');
 patched:=replace(patched,'(cursor_value->>''created'')::bigint,',
   '(cursor_value->>''created'')::bigint,'||chr(10)||'      coalesce((cursor_value->>''verified'')::integer,0),');
 patched:=replace(patched,'cached_compatibility desc, sort_created desc, id desc',
   'cached_compatibility desc, sort_created desc, sort_verified desc, id desc');
 patched:=replace(patched,'value.sort_created desc, value.id desc',
   'value.sort_created desc, value.sort_verified desc, value.id desc');
 patched:=replace(patched,'''id'', value.id'||chr(10)||'    ),'||chr(10)||'    (select count(*) > page_size from after_cursor)',
   '''id'', value.id'||chr(10)||'    ) || case when verified_order then jsonb_build_object(''verified'',value.sort_verified) else ''{}''::jsonb end,'||chr(10)||
   '    (select count(*) > page_size from after_cursor)');
 if position('verified_order :=' in patched)=0
   or position('as sort_verified' in patched)=0
   or position('sort_created, sort_verified, id' in patched)=0
   or position('value.sort_verified desc' in patched)=0
   or position('jsonb_build_object(''verified'',value.sort_verified)' in patched)=0
   or position('sort_created desc, sort_verified desc, id desc' in patched)=0 then
   raise exception 'Unrecognized Discovery layout; no partial change allowed';
 end if;
 execute patched;
end $$;
commit;
