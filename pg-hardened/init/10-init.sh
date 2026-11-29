#!/bin/sh
set -eu
# Compose mounts role passwords as files. Generate SCRAM verifiers through
# psql's password command to keep plaintext out of SQL logs.
migrator_password=$(cat /run/secrets/migrator_password)
test -n "$migrator_password"
app_password=$(cat /run/secrets/app_password)
test -n "$app_password"

psql -X -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<'SQL'
BEGIN;
CREATE EXTENSION IF NOT EXISTS vector;
CREATE EXTENSION IF NOT EXISTS btree_gist;
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE ROLE migrator LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE SCHEMA app AUTHORIZATION migrator;
ALTER ROLE migrator SET search_path = app, public;

CREATE ROLE app LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
GRANT USAGE ON SCHEMA app TO app;
ALTER ROLE app SET search_path = app, public;
ALTER ROLE app SET statement_timeout = '30s';
ALTER ROLE app SET idle_in_transaction_session_timeout = '60s';

ALTER DEFAULT PRIVILEGES FOR ROLE migrator IN SCHEMA app
    GRANT SELECT, INSERT, UPDATE, DELETE ON TABLES TO app;
ALTER DEFAULT PRIVILEGES FOR ROLE migrator IN SCHEMA app
    GRANT USAGE, SELECT ON SEQUENCES TO app;
COMMIT;
SQL

printf '%s\n%s\n' "$migrator_password" "$migrator_password" |
    psql -X -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" -c '\password migrator'

printf '%s\n%s\n' "$app_password" "$app_password" |
    psql -X -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" -c '\password app'

# Reject postgres superuser over TCP while keeping local peer auth inside the
# container and SCRAM-SHA-256 TCP auth for non-superuser roles (migrator, app).
hba=$(psql -X -At -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" -c 'SHOW hba_file')
hba_dir=$(dirname "$hba")
hba_tmp=$(mktemp "$hba_dir/pg_hba.conf.XXXXXX")
trap 'rm -f "$hba_tmp"' EXIT
cat > "$hba_tmp" <<'HBA'
# TYPE  DATABASE        USER            ADDRESS                 METHOD
local   all             postgres                                peer
local   all             all                                     peer
local   replication     postgres                                peer
host    all             postgres        all                     reject
host    replication     postgres        all                     reject
host    all             all             all                     scram-sha-256
HBA
chmod 600 "$hba_tmp"
mv "$hba_tmp" "$hba"
trap - EXIT
psql -X -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" -c 'SELECT pg_reload_conf();' >/dev/null
