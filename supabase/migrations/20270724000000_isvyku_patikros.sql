-- Išvykų patikros ir eismo įvykio ataskaita pagal LEMT SOP formas: automobilio patikra (ANNEX87), vietos vertinimas (ANNEX74), eismo įvykis (ANNEX40).
-- * Prieš išvykstant automobiliu patikra būtina (taisyklėse galima išjungti). Ji galioja parą ir tik tam pačiam automobiliui.
-- * Radus trūkumų reikia parašyti, kodėl vis tiek vykstama, o išvykimą pažymi budintis arba misijos vadovas, ne pati grupė.
-- * Vietos suteiktam automobiliui papildomai tikrinama tai, ką SOP prašo tikrinti prieš nuomą.
-- * Patikros ir vertinimai – outing_events įrašai ('car', 'site'), todėl nekeičiami; pakartojus galioja naujausias.
-- * Vairuotojo pažymėjimo numeris nesaugomas: formoje jam palikta vieta įrašyti ranka.

alter table public.outing_rules add column car_check boolean not null default true;
alter table public.mission_incidents add column crash jsonb check (kind = 'traffic' or crash is null);

create function private.car_items(p_way text) returns text[] language sql immutable set search_path = '' as $$
  select array['fuel', 'comms', 'route', 'contacts', 'medkit', 'water', 'lights', 'papers', 'people', 'time', 'tamper'] || case when p_way = 'local' then array['body', 'brakes', 'spare', 'fluids', 'belts', 'tools'] else '{}' end
$$;
-- Naujausia dar galiojanti patikra; jau išvykus – ta, su kuria išvyko
create function private.outing_car(o public.outings) returns jsonb language sql stable security definer set search_path = '' as $$
  select e.detail || jsonb_build_object('at', e.at, 'by', e.by_name) from public.outing_events e
  where e.outing_id = o.id and e.what = 'car' and e.detail ->> 'way' = o.way and e.detail ->> 'vehicle' = o.vehicle and (o.state not in ('asked', 'allowed') or e.at > now() - interval '24 hours') order by e.id desc limit 1
$$;
create function private.outing_site(o public.outings) returns jsonb language sql stable security definer set search_path = '' as $$
  select e.detail || jsonb_build_object('at', e.at, 'by', e.by_name) from public.outing_events e where e.outing_id = o.id and e.what = 'site' and e.detail ->> 'place' = o.place order by e.id desc limit 1
$$;
-- Eismo įvykio duomenys: tik žinomi laukai, ribotas ilgis
create function private.crash_data(p jsonb) returns jsonb language plpgsql immutable set search_path = '' as $$
declare k text; d jsonb := '{}';
begin
  foreach k in array array['vehicle', 'driver', 'staff', 'gps', 'others', 'medical_by', 'police_by', 'measures'] loop
    perform private.need(length(private.trip_text(p, k)) <= 1000, 'too_long'); d := d || jsonb_build_object(k, private.trip_text(p, k));
  end loop;
  foreach k in array array['medical', 'police', 'report', 'photos'] loop
    perform private.need(coalesce(p ->> k, '') in ('', 'yes', 'no'), 'bad_request'); d := d || jsonb_build_object(k, coalesce(p ->> k, ''));
  end loop;
  perform private.need(coalesce(p ->> 'type', '') in ('', 'car', 'object', 'rollover', 'pedestrian', 'failure', 'other') and coalesce(p ->> 'weather', '') in ('', 'clear', 'rain', 'fog', 'snow', 'muddy', 'other') and coalesce(p ->> 'road', '') in ('', 'good', 'moderate', 'poor'), 'bad_request');
  return d || jsonb_build_object('type', coalesce(p ->> 'type', ''), 'weather', coalesce(p ->> 'weather', ''), 'road', coalesce(p ->> 'road', ''));
end $$;

create or replace function pg_temp.patch(f regprocedure, old text, new text) returns void language plpgsql as $$
declare d text := pg_get_functiondef(f);
begin
  if (length(d) - length(replace(d, old, ''))) / length(old) <> 1 then raise exception '% : vieta nerasta: %', f, old; end if;
  execute replace(d, old, new);
end $$;
do $do$ declare a regprocedure := 'public.outing_act(text,text,jsonb)'; r regprocedure := 'public.outing_save_rules(text,integer,jsonb)'; f regprocedure := 'public.incident_form(text,integer,jsonb)'; begin
  perform pg_temp.patch('private.outing_rule(text)', $a$'Pirmosios pagalbos rinkinys'])$a$, $a$'Pirmosios pagalbos rinkinys'], true)$a$);
  perform pg_temp.patch(r, $a$new_place, kit) values$a$, $a$new_place, car_check, kit) values$a$);
  perform pg_temp.patch(r, $a$(p ->> 'new_place')::boolean, k)$a$, $a$(p ->> 'new_place')::boolean, coalesce((p ->> 'car_check')::boolean, r.car_check), k)$a$);
  perform pg_temp.patch(r, $a$new_place = excluded.new_place,$a$, $a$new_place = excluded.new_place, car_check = excluded.car_check,$a$);
  perform pg_temp.patch('private.outing_note(public.outings,text,jsonb)', $a$'kit', 'edited'$a$, $a$'kit', 'edited', 'car', 'site'$a$);
  perform pg_temp.patch('public.outing_state(text)', $a$'leader', l.name,$a$, $a$'leader', l.name, 'car', private.outing_car(o), 'site', private.outing_site(o),$a$);

  perform pg_temp.patch(a, $a$miss text[]; d jsonb$a$, $a$miss text[]; car jsonb; d jsonb$a$);
  perform pg_temp.patch(a, $a$  elsif p_what = 'left' then
$a$, $a$  elsif p_what = 'car' then
    -- Automobilis siunčiamas atgal, kad patikra nebūtų priskirta tuo metu pakeistam
    perform private.need(o.state in ('asked', 'allowed') and o.way in ('car', 'local') and p ->> 'way' = o.way and p ->> 'vehicle' = o.vehicle, 'conflict');
    select coalesce(array_agg(distinct x), '{}') into miss from jsonb_array_elements_text(coalesce(p -> 'bad', '[]')) x;
    perform private.need(miss <@ private.car_items(o.way), 'conflict');
    perform private.need(cardinality(miss) = 0 or note <> '', 'need_reason');
    d := d || jsonb_build_object('way', o.way, 'vehicle', o.vehicle, 'bad', to_jsonb(miss));
  elsif p_what = 'site' then
    perform private.need(o.state in ('plan', 'asked', 'allowed', 'out') and p ->> 'place' = o.place, 'conflict');
    perform private.need((select count(*) from unnest(array['safe', 'access', 'space', 'crowd', 'comms', 'evac', 'ipc', 'weather', 'local']) k where p #>> array['answers', k, 'v'] in ('yes', 'no')) = 9, 'site_open');
    perform private.need(not exists (select 1 from jsonb_each(p -> 'answers') x where length(coalesce(x.value ->> 'note', '')) > 300), 'too_long');
    d := d || jsonb_build_object('place', o.place, 'answers', (select jsonb_object_agg(k, jsonb_build_object('v', p #>> array['answers', k, 'v'], 'note', trim(coalesce(p #>> array['answers', k, 'note'], '')))) from unnest(array['safe', 'access', 'space', 'crowd', 'comms', 'evac', 'ipc', 'weather', 'local']) k));
  elsif p_what = 'left' then
$a$);
  perform pg_temp.patch(a, $a$and kit_at is null), 'kit_open');
$a$, $a$and kit_at is null), 'kit_open');
    if o.way in ('car', 'local') then
      car := private.outing_car(o);
      perform private.need(car is not null or not (private.outing_rule(o.mission_id)).car_check, 'car_open');
      perform private.need(desk or coalesce(jsonb_array_length(car -> 'bad'), 0) = 0, 'car_fault');
    end if;
$a$);

  perform pg_temp.patch(f, $a$  if d = jsonb_build_object('hurt', i.hurt, 'damage', i.damage, 'witnesses', i.witnesses) then return; end if;$a$, $a$  if i.kind = 'traffic' then d := d || jsonb_build_object('crash', case when p ? 'crash' then private.crash_data(p -> 'crash') else i.crash end); end if;
  if d = jsonb_build_object('hurt', i.hurt, 'damage', i.damage, 'witnesses', i.witnesses) || (case when i.kind = 'traffic' then jsonb_build_object('crash', i.crash) else '{}' end) then return; end if;$a$);
  perform pg_temp.patch(f, $a$witnesses = d ->> 'witnesses' where$a$, $a$witnesses = d ->> 'witnesses', crash = nullif(d -> 'crash', 'null') where$a$);
end $do$;
do $$ declare f text; begin
  foreach f in array array['private.car_items(text)', 'private.outing_car(public.outings)', 'private.outing_site(public.outings)', 'private.crash_data(jsonb)'] loop
    execute format('revoke execute on function %s from public, anon, authenticated', f);
  end loop;
end $$;
