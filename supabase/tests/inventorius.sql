-- Inventoriaus bandymai. Viskas vyksta vienoje transakcijoje ir pabaigoje atšaukiama.
-- Paleidimas: psql -v ON_ERROR_STOP=1 -f supabase/tests/inventorius.sql (bandomojoje duomenų bazėje). Nesėkmė sustabdo su klaida.
begin;
create schema bandymas;
grant usage, create on schema bandymas to public;
create function bandymas.zmogus(vardas text, lygiai jsonb default '{}', admin boolean default false, komanda text default 'lt-emt') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into public.invites (username, name, team_id, sys, must_change) values (vardas, vardas, komanda, admin, false);
  insert into auth.users (id, email) values (u, vardas || '@emt.invalid');
  insert into public.rights select komanda, u, key, value::int from jsonb_each_text(lygiai);
  return u;
end $$;
create function bandymas.id(vardas text) returns uuid language sql security definer as $$ select user_id from public.members where username = vardas $$;
create function bandymas.kaip(vardas text, kodas boolean default true) returns void language plpgsql as $$
begin
  reset role;
  perform set_config('request.jwt.claims', json_build_object('sub', bandymas.id(vardas), 'role', 'authenticated', 'aal', case when kodas then 'aal2' else 'aal1' end)::text, true);
  set local role authenticated;
end $$;
create function bandymas.lygu(gauta anyelement, laukta anyelement, kas text) returns void language plpgsql as $$
begin
  if gauta is distinct from laukta then raise exception 'NEPAVYKO: % (gauta %, laukta %)', kas, gauta, laukta; end if;
  raise notice 'gerai: %', kas;
end $$;
create function bandymas.draudziama(sakinys text, kodas text, kas text) returns void language plpgsql as $$
begin
  begin
    execute sakinys;
  exception when others then
    if sqlerrm not like '%' || kodas || '%' then raise exception 'NEPAVYKO: % (klaida %, laukta %)', kas, sqlerrm, kodas; end if;
    raise notice 'gerai: %', kas;
    return;
  end;
  raise exception 'NEPAVYKO: % (leista)', kas;
end $$;
create table bandymas.k (k text primary key, v text); grant all on bandymas.k to public;
create function bandymas.g(text) returns text language sql stable as $$ select v from bandymas.k where k = $1 $$;
create function bandymas.r(kur text, k text default null) returns jsonb language sql stable as $$
  select case when k is null then public.inv_state('lt-emt') -> kur else (select x from jsonb_array_elements(public.inv_state('lt-emt') -> kur) x where x ->> 'id' = bandymas.g(k)) end
$$;
create function bandymas.v(kur text, k text) returns int language sql stable as $$ select (bandymas.r(kur, k) ->> 'version')::int $$;
create function bandymas.partija(d text, p text) returns jsonb language sql stable as $$ select x from jsonb_array_elements(bandymas.r('lots')) x where x ->> 'product_id' = bandymas.g(p) and coalesce(x ->> 'box_id', x ->> 'place') = coalesce(bandymas.g(d), d) limit 1 $$;

insert into public.teams (id, name) values ('kita', 'Kita komanda');
select bandymas.zmogus('b.adm', '{"inv":3,"mis":3}'), bandymas.zmogus('b.pildo', '{"inv":2}'), bandymas.zmogus('b.mato', '{"inv":1}'), bandymas.zmogus('b.vaistai', '{"inv":2,"kvs":1}'), bandymas.zmogus('b.be', '{"mis":3}'), bandymas.zmogus('b.kitas', '{"inv":3,"kvs":1}', false, 'kita');

-- 1. Prekės ir teisės
select bandymas.kaip('b.pildo', false);
insert into bandymas.k select 'pir', public.inv_save_product('lt-emt', null, null, '{"lt":"Pirštinės","en":"Gloves","pack":100,"weight":5}');
insert into bandymas.k select 'tva', public.inv_save_product('lt-emt', null, null, '{"lt":"Tvarstis","en":"Bandage"}');
select bandymas.lygu(jsonb_array_length(bandymas.r('products')) >= 2, true, 'pildantis itraukia prekes');
select bandymas.draudziama($$select public.inv_save_product('lt-emt', null, null, '{"lt":" "}')$$, 'need_name', 'be pavadinimo');
select bandymas.draudziama($$select public.inv_save_product('lt-emt', null, null, '{"lt":"X","controlled":true}')$$, 'denied', 'kontroliuojamos prekes be teises neitraukia');
select public.inv_save_product('lt-emt', bandymas.g('tva'), 1, '{"lt":"Tvarstis 10 cm","en":"Bandage","weight":20}');
select bandymas.draudziama($$select public.inv_save_product('lt-emt', bandymas.g('tva'), 1, '{"lt":"Y"}')$$, 'conflict', 'pasenusi versija');
select bandymas.kaip('b.mato');
select bandymas.draudziama($$select public.inv_save_product('lt-emt', null, null, '{"lt":"X"}')$$, 'denied', 'matantis nekeicia');
select bandymas.lygu(jsonb_typeof(public.inv_state('lt-emt')), 'object', 'matantis mato');
select bandymas.draudziama($$select count(*) from public.inv_lots$$, 'permission denied for table inv_lots', 'lentele tiesiogiai neskaitoma');
select bandymas.kaip('b.be');
select bandymas.draudziama($$select public.inv_state('lt-emt')$$, 'denied', 'be teises nemato');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.inv_state('lt-emt')$$, 'denied', 'kita komanda nemato');
select bandymas.draudziama($$select public.inv_save_product('kita', bandymas.g('pir'), 1, '{"lt":"X"}')$$, 'product_not_found', 'kitos komandos preke nekeiciama');

-- 2. Dėžės ir partijos
select bandymas.kaip('b.pildo', false);
insert into bandymas.k select 'd1', public.inv_save_box('lt-emt', null, null, '{"code":"T-1","lt":"Tvarstymas","tare":5,"place":"Sandėlis"}');
insert into bandymas.k select 'd2', public.inv_save_box('lt-emt', null, null, '{"code":"T-2"}');
select bandymas.draudziama($$select public.inv_save_box('lt-emt', null, null, '{"code":"t-1"}')$$, 'box_code', 'toks numeris jau yra');
select bandymas.lygu(bandymas.r('boxes', 'd1') #>> '{last,place}', 'Sandėlis', 'pradine vieta');
select public.inv_save_lot('lt-emt', null, null, jsonb_build_object('product', bandymas.g('pir'), 'place', 'Lentyna A', 'batch', 'P1', 'expires', '2028-07-31', 'qty', 10, 'pack', true, 'owner', 'GMPT'));
select bandymas.draudziama($$select public.inv_save_lot('lt-emt', null, null, jsonb_build_object('product', bandymas.g('pir'), 'qty', 0, 'owner', 'GMPT'))$$, 'need_qty', 'nulinis kiekis');
select bandymas.draudziama($$select public.inv_save_lot('lt-emt', null, null, jsonb_build_object('product', bandymas.g('pir'), 'qty', 1, 'owner', 'Nežinoma'))$$, 'need_owner', 'nezinomas savininkas');
select public.inv_move_lot(bandymas.partija('Lentyna A', 'pir') ->> 'id', 1, 4, bandymas.g('d1'), null);
select bandymas.lygu(bandymas.partija('d1', 'pir') ->> 'qty', '4', 'dalis perkelta i deze');
select bandymas.lygu(bandymas.partija('Lentyna A', 'pir') ->> 'qty', '6', 'likutis lentynoje');
select bandymas.lygu(bandymas.partija('d1', 'pir') ->> 'pack', 'true', 'pakuotes zyma lieka');
select public.inv_move_lot(bandymas.partija('Lentyna A', 'pir') ->> 'id', 2, 2, bandymas.g('d1'), null);
select bandymas.lygu((select count(*)::int from jsonb_array_elements(bandymas.r('lots')) x where x ->> 'box_id' = bandymas.g('d1')), 1, 'tokia pati partija sudedama');
select bandymas.lygu(bandymas.partija('d1', 'pir') ->> 'qty', '6', 'sudetas kiekis');
select bandymas.draudziama($$select public.inv_move_lot(bandymas.partija('d1', 'pir') ->> 'id', (bandymas.partija('d1', 'pir') ->> 'version')::int, 99, bandymas.g('d2'), null)$$, 'need_qty', 'daugiau nei yra');
select bandymas.draudziama($$select public.inv_move_lot(bandymas.partija('d1', 'pir') ->> 'id', (bandymas.partija('d1', 'pir') ->> 'version')::int, 1, bandymas.g('d1'), null)$$, 'same_place', 'i ta pacia vieta');
select public.inv_move_lot(bandymas.partija('d1', 'pir') ->> 'id', (bandymas.partija('d1', 'pir') ->> 'version')::int, 6, bandymas.g('d2'), null);
select bandymas.lygu(bandymas.partija('d1', 'pir'), null::jsonb, 'perkelus viska dezeje nelieka');
select public.inv_move_lot(bandymas.partija('d2', 'pir') ->> 'id', (bandymas.partija('d2', 'pir') ->> 'version')::int, 6, bandymas.g('d1'), null);
select public.inv_set_norm(bandymas.g('d1'), bandymas.g('pir'), 8, true);
select public.inv_set_norm(bandymas.g('d1'), bandymas.g('tva'), 5, false);
select public.inv_set_norm(bandymas.g('d1'), bandymas.g('tva'), 0, false);
select bandymas.lygu((select count(*)::int from jsonb_array_elements(bandymas.r('norms')) x where x ->> 'box_id' = bandymas.g('d1')), 1, 'nuline norma nerodoma');
select bandymas.draudziama($$select public.inv_save_product('lt-emt', bandymas.g('pir'), 1, '{"lt":"Pirštinės","active":false}')$$, 'product_in_use', 'turimos prekes nepaslepia');
select bandymas.draudziama($$select public.inv_save_box('lt-emt', bandymas.g('d1'), bandymas.v('boxes', 'd1'), '{"code":"T-1","active":false}')$$, 'box_not_empty', 'pilnos dezes nepasalina');

-- 3. Patikra
select bandymas.draudziama($$select public.inv_check_box(bandymas.g('d1'), bandymas.v('boxes', 'd1'), true, '', null)$$, 'denied', 'pildantis dezes netvirtina');
select bandymas.kaip('b.adm', false);
select bandymas.draudziama($$select public.inv_state('lt-emt')$$, 'denied', 'administratoriui butinas kodas');
select bandymas.kaip('b.adm');
select public.inv_check_box(bandymas.g('d1'), bandymas.v('boxes', 'd1'), true, 'PL-7', 12.5);
select bandymas.lygu(bandymas.r('boxes', 'd1') ->> 'checked_by', 'b.adm', 'deze patikrinta');
select bandymas.lygu(bandymas.r('boxes', 'd1') ->> 'seal', 'PL-7', 'plomba');
select bandymas.kaip('b.pildo', false);
select public.inv_save_lot('lt-emt', bandymas.partija('d1', 'pir') ->> 'id', (bandymas.partija('d1', 'pir') ->> 'version')::int, '{"batch":"P1","expires":"2028-07-31","qty":5,"pack":true,"owner":"GMPT"}');
select bandymas.lygu(bandymas.r('boxes', 'd1') ->> 'checked_at', null, 'pakeitus turini patikra nebegalioja');

-- 4. Kontroliuojamos prekės
select bandymas.kaip('b.vaistai', false);
select bandymas.draudziama($$select public.inv_state('lt-emt')$$, 'denied', 'kontroliuojamu teisei butinas kodas');
select bandymas.kaip('b.vaistai');
insert into bandymas.k select 'kon', public.inv_save_product('lt-emt', null, null, '{"lt":"Pramanytas K","controlled":true}');
select public.inv_save_lot('lt-emt', null, null, jsonb_build_object('product', bandymas.g('kon'), 'box', bandymas.g('d2'), 'qty', 3, 'owner', 'ESSC'));
select bandymas.lygu(bandymas.r('products', 'kon') ->> 'lt', 'Pramanytas K', 'su teise matoma');
select bandymas.kaip('b.pildo', false);
select bandymas.lygu(public.inv_state('lt-emt')::text like '%Pramanytas K%', false, 'be teises pavadinimo nera niekur');
select bandymas.lygu(public.inv_state('lt-emt')::text like '%' || bandymas.g('kon') || '%', false, 'be teises nera ir numerio');
select bandymas.lygu(public.inv_history('lt-emt', 'box', bandymas.g('d2'))::text like '%Pramanytas K%', false, 'istorijoje be teises nera');
select bandymas.draudziama($$select public.inv_save_lot('lt-emt', null, null, jsonb_build_object('product', bandymas.g('kon'), 'qty', 1, 'owner', 'ESSC'))$$, 'product_not_found', 'be teises neitraukia');

-- 5. Siunta ir skenavimas
select bandymas.kaip('b.adm');
insert into bandymas.k select 'mis', public.create_mission('lt-emt', 'misija', 'Slapta bandymo misija', 'Pramanytalis', '', current_date, '');
insert into bandymas.k select 's1', public.inv_save_ship('lt-emt', null, null, jsonb_build_object('name', 'Siunta 1', 'mission', bandymas.g('mis')));
insert into bandymas.k select 's2', public.inv_save_ship('lt-emt', null, null, '{"name":"Siunta 2"}');
select bandymas.lygu(bandymas.r('ships', 's1') ->> 'mission', 'Slapta bandymo misija', 'misija matoma turinciam teise');
select bandymas.kaip('b.pildo', false);
select bandymas.lygu(bandymas.r('ships', 's1') ->> 'mission', null, 'misijos pavadinimas be misiju teises nerodomas');
select bandymas.draudziama($$select public.inv_save_ship('lt-emt', null, null, jsonb_build_object('name', 'X', 'mission', bandymas.g('mis')))$$, 'mission_not_found', 'nematomos misijos nepriskiria');
select public.inv_ship_boxes(bandymas.g('s1'), 1, array[bandymas.g('d1'), bandymas.g('d2')], '1', true, false);
select bandymas.lygu(jsonb_array_length(bandymas.r('ships', 's1') -> 'boxes'), 2, 'dezes siuntoje');
select bandymas.lygu(bandymas.r('ships', 's1') ->> 'hidden', 'true', 'pranesama, kad yra nematomu prekiu');
select bandymas.draudziama($$select public.inv_ship_boxes(bandymas.g('s2'), 1, array[bandymas.g('d1')], '', true, false)$$, 'box_taken', 'deze jau kitoje siuntoje');
select public.inv_ship_boxes(bandymas.g('s2'), 1, array[bandymas.g('d1')], '', true, true);
select public.inv_ship_boxes(bandymas.g('s2'), 2, array[bandymas.g('d1')], '', false, false);
select bandymas.lygu(jsonb_array_length(bandymas.r('ships', 's2') -> 'boxes'), 0, 'deze isimta');
select bandymas.lygu(public.inv_scan(bandymas.g('s1'), bandymas.g('d1'), 'loaded', 'Vilnius') ->> 'result', 'ok', 'nuskaityta');
select bandymas.lygu(public.inv_scan(bandymas.g('s1'), bandymas.g('d1'), 'loaded', 'Vilnius') ->> 'result', 'again', 'antra karta neiraso');
select bandymas.lygu(public.inv_scan(bandymas.g('s2'), bandymas.g('d1'), 'loaded', 'Vilnius') ->> 'result', 'foreign', 'ne is sios siuntos');
select bandymas.lygu(jsonb_array_length(bandymas.r('ships', 's1') -> 'moves'), 1, 'vienas judejimas');
select bandymas.lygu(bandymas.r('boxes', 'd1') ->> 'place', 'Vilnius', 'paskutine vieta');
select bandymas.draudziama($$select public.inv_scan(null, bandymas.g('d1'), 'moved', ' ')$$, 'need_place', 'be vietos');
select public.inv_save_ship('lt-emt', bandymas.g('s1'), bandymas.v('ships', 's1'), jsonb_build_object('name', 'Siunta 1', 'mission', bandymas.g('mis'), 'closed', true));
select bandymas.draudziama($$select public.inv_scan(bandymas.g('s1'), bandymas.g('d1'), 'received', 'X')$$, 'ship_closed', 'baigta siunta nekeiciama');
select bandymas.kaip('b.mato');
select bandymas.draudziama($$select public.inv_scan(null, bandymas.g('d1'), 'moved', 'X')$$, 'denied', 'matantis neskenuoja');
select bandymas.kaip('b.kitas');
select bandymas.draudziama($$select public.inv_scan(null, bandymas.g('d1'), 'moved', 'X')$$, 'box_not_found', 'kita komanda dezes neranda');

-- 6. Nustatymai
select bandymas.kaip('b.pildo', false);
select bandymas.draudziama($$select public.inv_save_setup('lt-emt', 1, array['A'], 60)$$, 'denied', 'pildantis nustatymu nekeicia');
select bandymas.kaip('b.adm');
select public.inv_save_setup('lt-emt', 1, array['GMPT', 'Raudonasis Kryžius'], 60);
select bandymas.lygu(bandymas.r('setup') ->> 'warn', '60', 'nustatymai issaugoti');
select bandymas.kaip('b.kitas');
select public.inv_save_setup('kita', null, array['Mūsų'], 30);
select bandymas.lygu(public.inv_state('kita') #>> '{setup,owners,0}', 'Mūsų', 'kita komanda turi savo nustatymus');
rollback;
