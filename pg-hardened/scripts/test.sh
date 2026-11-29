#!/bin/sh
set -eu
service=${1:-db}
case "$service" in db|timeseries-lab) ;; *) exit 2 ;; esac
work=$(mktemp -d)
export SECRET_DIR="$work/secrets" PG_HOST_PORT=0
project="pgh-test-$(openssl rand -hex 8)"
dc() { docker compose -p "$project" "$@"; }
cleanup() {
    dc down --volumes --remove-orphans >/dev/null || :
    rm -rf "$work"
}
trap cleanup EXIT
./scripts/secrets.sh
dc build --pull --no-cache "$service"
dc up -d --wait --no-build "$service"
sql() { dc exec -T "$service" psql -X -v ON_ERROR_STOP=1 -U postgres -d appdb "$@"; }
run_as() {
    role=$1
    secret=$2
    shift 2
    dc exec -T "$service" sh -ec '
        role=$1
        secret=$2
        shift 2
        export PGPASSWORD="$(cat "/run/secrets/$secret")"
        exec psql -X -w -v ON_ERROR_STOP=1 -h 127.0.0.1 -U "$role" -d appdb "$@"
    ' _ "$role" "$secret" "$@"
}
cid=$(dc ps -q "$service")
test "$(docker inspect -f '{{.HostConfig.ReadonlyRootfs}}' "$cid")" = true
test "$(docker inspect -f '{{.HostConfig.PidsLimit}}' "$cid")" = 200
test "$(docker inspect -f '{{.HostConfig.Memory}}' "$cid")" = 1073741824
dc exec -T "$service" sh -ec '
    test "$(id -u)" = 70
    grep -Eq "^CapEff:[[:space:]]+0+$" /proc/1/status
    grep -Eq "^NoNewPrivs:[[:space:]]+1$" /proc/1/status
'
run_as migrator migrator_password <<'SQL'
CREATE TABLE app.items (id integer PRIMARY KEY, v vector(2));
CREATE INDEX items_hnsw ON app.items USING hnsw (v vector_l2_ops);
ALTER TABLE app.items ENABLE ROW LEVEL SECURITY;
CREATE POLICY items_app_all ON app.items FOR ALL TO app USING (true) WITH CHECK (true);
CREATE SEQUENCE app.seq_check;
CREATE TABLE bitemporal_check (
    id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    item_id uuid NOT NULL,
    valid_range tstzrange NOT NULL,
    system_range tstzrange NOT NULL,
    EXCLUDE USING gist (
        item_id WITH =,
        valid_range WITH &&,
        system_range WITH &&
    )
);
SQL
run_as app app_password <<'SQL'
INSERT INTO app.items VALUES (1, '[0,0]'), (2, '[2,1]'), (3, '[5,5]');
UPDATE app.items SET v = '[2,1]' WHERE id = 2;
DELETE FROM app.items WHERE id = 3;
INSERT INTO bitemporal_check (item_id, valid_range, system_range)
VALUES (
    '00000000-0000-0000-0000-000000000001',
    '[2025-01-01 00:00+00, 2025-01-02 00:00+00)',
    '[2025-01-01 00:00+00, infinity)'
);
UPDATE bitemporal_check
SET valid_range = '[2025-01-01 00:00+00, 2025-01-03 00:00+00)';
DELETE FROM bitemporal_check;
SQL
test "$(run_as app app_password -Atc "SELECT id FROM app.items ORDER BY v <-> '[1.9,1]' LIMIT 1")" = 2
test "$(run_as app app_password -Atc "SELECT nextval('app.seq_check')")" = 1
test "$(run_as app app_password -Atc "SHOW statement_timeout")" = 30s
test "$(run_as app app_password -Atc "SHOW idle_in_transaction_session_timeout")" = 1min
test "$(sql -Atc "SELECT NOT (rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls) FROM pg_roles WHERE rolname='migrator'")" = t
test "$(sql -Atc "SELECT NOT (rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls) FROM pg_roles WHERE rolname='app'")" = t
assert_reject() {
    expected=$1
    shift
    if err=$("$@" 2>&1 >/dev/null); then
        echo "Unexpected success (expected reject: $expected)" >&2
        exit 1
    fi
    if ! printf '%s\n' "$err" | grep -Fq "$expected"; then
        echo "Unexpected error message (expected '$expected'): $err" >&2
        exit 1
    fi
}
assert_reject "must be owner of table" run_as app app_password -c 'ALTER TABLE app.items DISABLE ROW LEVEL SECURITY'
assert_reject "must be owner of table" run_as app app_password -c 'DROP TABLE app.items'
assert_reject "permission denied for schema app" run_as app app_password -c 'CREATE TABLE app.unauthorized (id integer)'
test "$(sql -Atc "SELECT c.relrowsecurity AND pg_get_userbyid(c.relowner) = 'migrator' FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'app' AND c.relname = 'items'")" = t
assert_reject "pg_hba.conf rejects connection" run_as postgres admin_password -c 'SELECT 1'
if dc exec -T -e PGPASSWORD=wrong "$service" psql -X -w -h 127.0.0.1 -d appdb -U app -c 'SELECT 1' >/dev/null 2>&1; then
    echo "Unexpected password authentication success" >&2
    exit 1
fi
if dc exec -T -e PGPASSWORD=wrong "$service" psql -X -w -h 127.0.0.1 -d appdb -U migrator -c 'SELECT 1' >/dev/null 2>&1; then
    echo "Unexpected migrator password authentication success" >&2
    exit 1
fi
if [ "$service" = timeseries-lab ]; then
    test "$(docker inspect -f '{{.HostConfig.NetworkMode}}' "$cid")" = none
    sql <<'SQL'
CREATE TABLE metrics(ts timestamptz NOT NULL, val integer);
SELECT create_hypertable('metrics', by_range('ts'));
INSERT INTO metrics VALUES ('2025-01-01 UTC', 7);
CREATE MATERIALIZED VIEW hourly WITH (timescaledb.continuous) AS
  SELECT time_bucket('1 hour', ts) AS bucket, sum(val) AS total FROM metrics GROUP BY 1
  WITH NO DATA;
CALL refresh_continuous_aggregate('hourly', NULL, NULL);
SQL
    test "$(sql -Atc 'SELECT total FROM hourly')" = 7
fi
dc up -d --force-recreate --no-build --wait "$service"
test "$(sql -Atc 'SELECT count(*) FROM app.items')" = 2
dc exec -T "$service" pg_dump -U postgres -d appdb -Fc > "$work/backup.dump"
sql -c 'CREATE DATABASE restore_check'
restored() { dc exec -T "$service" psql -X -v ON_ERROR_STOP=1 -U postgres -d restore_check "$@"; }
if [ "$service" = timeseries-lab ]; then
    restored -c 'CREATE EXTENSION timescaledb' -c 'SELECT timescaledb_pre_restore()'
fi
dc exec -T "$service" pg_restore -U postgres -d restore_check --exit-on-error < "$work/backup.dump"
if [ "$service" = timeseries-lab ]; then
    restored -c 'SELECT timescaledb_post_restore()'
    test "$(restored -Atc 'SELECT total FROM hourly')" = 7
fi
test "$(restored -Atc 'SELECT count(*) FROM app.items')" = 2
if [ -n "${TEST_IMAGE_TAG:-}" ]; then
    image_id=$(docker inspect -f '{{.Image}}' "$(dc ps -q "$service")")
    docker tag "$image_id" "$TEST_IMAGE_TAG"
fi
