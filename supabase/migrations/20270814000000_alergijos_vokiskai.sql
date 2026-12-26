-- Alergijų grupių atpažinimas, kai alergija ar vaistas įrašomi vokiškai (NSAR, Aminoglykoside, Lokalanästhetika ir pan.).
-- Paleidžiama vieną kartą po 20270813000000_kursu_pazymejimai.sql. Tik papildo atpažįstamus žodžius, ankstesni lieka.
-- Sąrašas, kaip ir visas alergijų grupių sąrašas, laukia gydytojo patikros.
do $$ declare f text := pg_get_functiondef('private.clinic_allergy_groups()'::regprocedure); x text[];
begin
  foreach x slice 1 in array array[
    ['"nvnu|nsaid|nesteroid|', '"nvnu|nsaid|nsar|nesteroid|nichtsteroid|'],
    ['"aminoglik|aminoglyc"', '"aminoglik|aminogly[ck]"'],
    ['"linkozamid|lincosamid"', '"lin[ck]o[sz]amid"'],
    ['"tetracikl","drug"', '"tetra[cz][iy][ck]l","drug"'],
    ['|local an"', '|local an|lokalan"']
  ] loop
    if (length(f) - length(replace(f, x[1], ''))) / length(x[1]) <> 1 then raise exception 'nerasta vieta: %', x[1]; end if;
    f := replace(f, x[1], x[2]);
  end loop;
  execute f;
end $$;
