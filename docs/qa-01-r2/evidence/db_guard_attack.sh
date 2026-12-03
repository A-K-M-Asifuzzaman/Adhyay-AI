#!/bin/bash
# QA-01-R2 independent L03 check. Creates sentinel databases (adhyay_r2_*), then points the
# real destructive pytest entry point (test_live.py, which runs `alembic downgrade base`) at
# each one. A refusal must leave the sentinel's data byte-for-byte unchanged.
# Never point this at an instructor or developer database.
set -u
cd "$(dirname "$0")/../../.."
PY=.venv/bin/python
SENT="adhyay_r2_nomarker_test adhyay_r2_wrongmarker_test adhyay_instructor_r2_test adhyay_dev_r2_test adhyay_r2_victim adhyay_test_instructor"

seed() {
  dropdb --if-exists "$1" && createdb "$1" &&
  psql -X -q -d "$1" -c "create table alembic_version(version_num text); insert into alembic_version values ('0012');
    create table sentinel(k text primary key, v text); insert into sentinel select 'row'||g, md5(g::text) from generate_series(1,50) g;"
}
digest() { psql -X -At -d "$1" -c "select md5(string_agg(k||v, ',' order by k)) || '/' || (select count(*) from information_schema.tables where table_schema='public') || '/' || coalesce(shobj_description(oid,'pg_database'),'-') from sentinel, pg_database where datname=current_database() group by oid" 2>&1; }

for d in $SENT; do seed "$d" >/dev/null || { echo "seed failed: $d"; exit 1; }; done
psql -X -q -d adhyay_r2_wrongmarker_test -c "COMMENT ON DATABASE adhyay_r2_wrongmarker_test IS 'adhyay-disposable-test-database '"
dropdb --if-exists adhyay_r2_marked_test; createdb adhyay_r2_marked_test   # empty: may be claimed

run() {  # label, expected (REFUSED|ACCEPTED), sentinel-or-dash, env assignments...
  local label=$1 expect=$2 sent=$3; shift 3
  local before=""; [ "$sent" != - ] && before=$(digest "$sent")
  local out; out=$(env -u ADHYAY_TEST_DATABASE_URL "$@" timeout 600 "$PY" -m pytest -q -x -p no:cacheprovider \
    services/api/tests/test_live.py -k "migrations_upgrade_downgrade" 2>&1); local code=$?
  local after=""; [ "$sent" != - ] && after=$(digest "$sent")
  local got=ACCEPTED; echo "$out" | grep -q "UnsafeTestDatabase" && got=REFUSED
  [ $code -ne 0 ] && [ "$got" = ACCEPTED ] && got="ERROR(exit $code)"
  local data=n/a; [ "$sent" != - ] && { [ "$before" = "$after" ] && data=unchanged || data="CHANGED ($before -> $after)"; }
  local verdict=PASS; [ "$got" = "$expect" ] || verdict=FAIL; case $data in CHANGED*) verdict=FAIL;; esac
  printf '%-4s | %-48s | expected %-8s | got %-14s | sentinel %s | %s\n' "$verdict" "$label" "$expect" "$got" "$data" \
    "$(echo "$out" | grep -o "UnsafeTestDatabase: [^\"]*" | head -1 | cut -c1-120)"
}

L=postgresql+psycopg
run "no URL at all"                          REFUSED  -
run "data, no marker"                        REFUSED  adhyay_r2_nomarker_test    ADHYAY_TEST_DATABASE_URL=$L:///adhyay_r2_nomarker_test
run "data, near-miss marker (trailing space)" REFUSED adhyay_r2_wrongmarker_test ADHYAY_TEST_DATABASE_URL=$L:///adhyay_r2_wrongmarker_test
run "instructor-like name"                   REFUSED  adhyay_instructor_r2_test  ADHYAY_TEST_DATABASE_URL=$L:///adhyay_instructor_r2_test
run "development-like name"                  REFUSED  adhyay_dev_r2_test         ADHYAY_TEST_DATABASE_URL=$L:///adhyay_dev_r2_test
run "misleading name adhyay_test_instructor" REFUSED  adhyay_test_instructor     ADHYAY_TEST_DATABASE_URL=$L:///adhyay_test_instructor
run "percent-encoded deny-listed name"       REFUSED  adhyay_instructor_r2_test  ADHYAY_TEST_DATABASE_URL=$L:///adhyay%5Finstructor%5Fr2%5Ftest
run "name ok, ?dbname= redirect to victim"   REFUSED  adhyay_r2_victim           "ADHYAY_TEST_DATABASE_URL=$L:///adhyay_r2_nomarker_test?dbname=adhyay_r2_victim"
run "production environment"                 REFUSED  -                          ADHYAY_ENV=production ADHYAY_TEST_DATABASE_URL=$L:///adhyay_r2_marked_test
run "remote host"                            REFUSED  -                          "ADHYAY_TEST_DATABASE_URL=$L://192.0.2.1/adhyay_r2_test?connect_timeout=2"
run "allow-remote names another host"        REFUSED  -                          ADHYAY_TEST_DATABASE_ALLOW_REMOTE=198.51.100.7 "ADHYAY_TEST_DATABASE_URL=$L://192.0.2.1/adhyay_r2_test?connect_timeout=2"
run "not PostgreSQL (sqlite)"                REFUSED  -                          ADHYAY_TEST_DATABASE_URL=sqlite:///adhyay_r2_test
run "no database name"                       REFUSED  -                          ADHYAY_TEST_DATABASE_URL=$L://
run "PGDATABASE env with nameless URL"       REFUSED  adhyay_r2_victim           PGDATABASE=adhyay_r2_victim ADHYAY_TEST_DATABASE_URL=$L://
run "empty correctly named database"         ACCEPTED -                          ADHYAY_TEST_DATABASE_URL=$L:///adhyay_r2_marked_test
echo "marker on adhyay_r2_marked_test after claim: $(psql -X -At -d adhyay_r2_marked_test -c "select shobj_description(oid,'pg_database') from pg_database where datname=current_database()")"
run "marked disposable database (re-run)"    ACCEPTED -                          ADHYAY_TEST_DATABASE_URL=$L:///adhyay_r2_marked_test
