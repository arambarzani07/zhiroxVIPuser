#!/usr/bin/env bash
# Isolated synthetic proof. No remote URL accepted, authenticated loopback only, no live data.
set -Eeuo pipefail
umask 077
: "${VIP_PG_SERVER_BIN:?Provide path to PostgreSQL 17 initdb/postgres executables}"
: "${VIP_PG_CLIENT_BIN:?Provide path to PostgreSQL 17 psql/pg_dump/pg_restore executables}"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
if [[ -n "${VIP_BACKUP_SOURCE_ROOT:-}" ]]; then
  root="$(cd "$VIP_BACKUP_SOURCE_ROOT" && pwd)"
fi
exec 3>&1
work="$(mktemp -d /tmp/zvip-native-backup.XXXXXXXX)"
pid=""
cleanup() {
  if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true; fi
  rm -rf -- "$work"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
# Do not inherit PostgreSQL connection settings or any production backup secret.
for var in ${!PG@}; do unset "$var"; done
unset ZHIROX_BACKUP_KEY_B64
expect() { [[ "$1" == "$2" ]] || { printf '%s\n' "$3" >&2; exit 1; }; printf 'PASS: %s\n' "$3" >&3; }
python3 -c 'import secrets; print(secrets.token_hex(32))' > "$work/password"
"$VIP_PG_SERVER_BIN/initdb" -D "$work/pg" --auth=scram-sha-256 --pwfile="$work/password" --no-locale -E UTF8 -U vip_fixture >/dev/null
export PGHOST=127.0.0.1 PGUSER=vip_fixture PGDATABASE=postgres PGCONNECT_TIMEOUT=2
export PGPORT="$(python3 -c 'import secrets; print(25000+secrets.randbelow(30000))')"
export PGPASSWORD="$(cat "$work/password")"
rm -f -- "$work/password"
pg() { "$VIP_PG_CLIENT_BIN/psql" -X -v ON_ERROR_STOP=1 "$@"; }
"$VIP_PG_SERVER_BIN/postgres" -D "$work/pg" -k '' -c listen_addresses=127.0.0.1 -p "$PGPORT" >"$work/server.log" 2>&1 &
pid=$!
ready=false
for ((i=0; i<40; i++)); do
  if pg -Atqc 'SELECT 1' >/dev/null 2>&1; then ready=true; break; fi
  kill -0 "$pid" 2>/dev/null || break
  sleep .05
done
if ! "$ready"; then tail -20 "$work/server.log" >&2; exit 1; fi
major="$(pg -Atqc 'show server_version_num')"
expect "$((major/10000))" "17" "local PostgreSQL major version"
pg -q -c 'CREATE DATABASE synthetic_source' -c 'CREATE DATABASE synthetic_restore'
pg -q -d synthetic_source <<'SQL'
CREATE ROLE fixture_a;
CREATE ROLE fixture_b;
CREATE ROLE fixture_guest;
CREATE TABLE public.fixture_ledger(
 id integer PRIMARY KEY,
 tenant text NOT NULL,
 currency text NOT NULL CHECK(currency IN ('IQD','USD')),
 amount_cents bigint NOT NULL CHECK(amount_cents>=0)
);
INSERT INTO public.fixture_ledger VALUES
 (1,'fixture_a','IQD',1250),(2,'fixture_a','IQD',2750),(3,'fixture_a','USD',350),
 (4,'fixture_b','IQD',6300),(5,'fixture_b','USD',50);
ALTER TABLE public.fixture_ledger ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.fixture_ledger TO fixture_a, fixture_b, fixture_guest;
CREATE POLICY own_rows ON public.fixture_ledger FOR SELECT TO fixture_a,fixture_b
 USING (tenant = current_user);
SQL
"$VIP_PG_CLIENT_BIN/pg_dump" -Fc -d synthetic_source > "$work/source.dump"
ZHIROX_BACKUP_KEY_B64="$(python3 -c 'import secrets,base64; print(base64.b64encode(secrets.token_bytes(32)).decode())')"
export ZHIROX_BACKUP_KEY_B64
python3 "$root/scripts/encrypt_external_backup.py" "$work/source.dump" "$work/encrypted.zhxb" >/dev/null
python3 "$root/scripts/verify_external_backup.py" "$work/encrypted.zhxb" "$work/restorable.dump" >/dev/null
cmp "$work/source.dump" "$work/restorable.dump"
printf 'PASS: encrypted backup restores identical bytes\n' >&3
python3 - "$work/encrypted.zhxb" "$work/tampered.zhxb" <<'PY'
import pathlib, sys
p=bytearray(pathlib.Path(sys.argv[1]).read_bytes())
p[-1]^=1
pathlib.Path(sys.argv[2]).write_bytes(p)
PY
if python3 "$root/scripts/verify_external_backup.py" "$work/tampered.zhxb" "$work/rejected.dump" >/dev/null 2>&1; then exit 1; fi
test ! -e "$work/rejected.dump"
printf 'PASS: tampered backup rejected before writing a dump\n' >&3
if ZHIROX_BACKUP_KEY_B64="$(python3 -c 'import secrets,base64; print(base64.b64encode(secrets.token_bytes(32)).decode())')" python3 "$root/scripts/verify_external_backup.py" "$work/encrypted.zhxb" "$work/rejected.dump" >/dev/null 2>&1; then exit 1; fi
test ! -e "$work/rejected.dump"
printf 'PASS: wrong key rejected before writing a dump\n' >&3
unset ZHIROX_BACKUP_KEY_B64
"$VIP_PG_CLIENT_BIN/pg_restore" --exit-on-error -d synthetic_restore "$work/restorable.dump"
data() {
 pg -d "$1" -Atqc "SET ROLE $2; SELECT coalesce(string_agg(currency||':'||count||':'||total,',' ORDER BY currency),'') FROM (SELECT currency,count(*),sum(amount_cents) AS total FROM public.fixture_ledger GROUP BY currency) s"
}
expect "$(pg -d synthetic_restore -Atqc "SELECT relrowsecurity FROM pg_class WHERE oid='public.fixture_ledger'::regclass")" "t" "restored table retains RLS"
expect "$(pg -d synthetic_restore -Atqc "SELECT count(*) FROM pg_policies WHERE schemaname='public' AND tablename='fixture_ledger' AND policyname='own_rows'")" "1" "restored table retains named policy"
expect "$(data synthetic_restore fixture_a)" "IQD:2:4000,USD:1:350" "tenant A can see only its own currency totals after restore"
expect "$(data synthetic_restore fixture_b)" "IQD:1:6300,USD:1:50" "tenant B can see only its own currency totals after restore"
expect "$(data synthetic_restore fixture_guest)" "" "guest cannot read ledger rows after restore"
expect "$(data synthetic_restore vip_fixture)" "$(data synthetic_source vip_fixture)" "database row counts and totals match across both currencies"
