-- Vidinių tarnybų slaptažodžiai. Vykdoma vieną kartą, kai sukuriama tuščia duomenų bazė.
\set pgpass `echo "$POSTGRES_PASSWORD"`
alter user authenticator with password :'pgpass';
alter user supabase_auth_admin with password :'pgpass';
