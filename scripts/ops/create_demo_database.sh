#!/bin/zsh
# D-01: one disposable database for the demonstration journey.
#
# A copy of the NCTB library test database (160 textbooks), migrated to the current schema,
# plus the self-authored demonstration book and its 6 labelled practice questions
# (services.api.seed_demo). The source database is only read.
#
# With PILOT_DIR set to a folder holding candidates.json and review.json (kept outside the
# repository), the reviewed NCTB practice pilot is imported too (services.ingestion.practice_pilot):
# AI-generated questions checked against the textbook page, labelled as such.
#
#   [PILOT_DIR=...] scripts/ops/create_demo_database.sh [target]   # default: adhyay_d01_combined_test
#
# Refuses to touch an existing target. Drop it yourself first if you mean to rebuild it.
set -euo pipefail

SOURCE=adhyay_i01a_library_test
TARGET=${1:-adhyay_d01_combined_test}
[[ $TARGET =~ ^adhyay_[a-z0-9_]*test[a-z0-9_]*$ ]] || { print -u2 "target must match adhyay_*test*"; exit 2; }
export PGHOST="${PGHOST:-$HOME/Library/Application Support/Adhyay/v2-f02}" PGPORT="${PGPORT:-55480}"
V="$HOME/Library/Application Support/Adhyay/venvs/v2-f02-ml/bin"
ROOT=${0:A:h:h:h}

if psql -X -Atd postgres -c "select 1 from pg_database where datname = '$TARGET'" | grep -q 1; then
  print -u2 "$TARGET already exists; not touching it"; exit 1
fi
DUMP=$(mktemp -t adhyay-demo-db)
trap 'rm -f "$DUMP"' EXIT
pg_dump -Fc -d "$SOURCE" -f "$DUMP"   # works while the library API holds connections
createdb "$TARGET"
pg_restore -d "$TARGET" --no-owner "$DUMP"
psql -X -qd postgres -c "COMMENT ON DATABASE $TARGET IS 'adhyay-disposable-test-database'"
(cd "$ROOT" && ADHYAY_DATABASE_URL="postgresql+psycopg:///$TARGET" "$V/alembic" upgrade head)
(cd "$ROOT" && ADHYAY_ENV=test ADHYAY_DEMO_ENABLED=true \
  ADHYAY_DATABASE_URL="postgresql+psycopg:///$TARGET" "$V/python" -m services.api.seed_demo)
if [[ -n "${PILOT_DIR:-}" ]]; then
  (cd "$ROOT" && "$V/python" -m services.ingestion.practice_pilot \
    --database-url "postgresql+psycopg:///$TARGET" \
    --bank "$PILOT_DIR/candidates.json" --review "$PILOT_DIR/review.json")
fi
psql -X -Atd "$TARGET" -c "select 'revisions=' || count(*) from source_revisions
  union all select authorship || '=' || count(*) from practice_questions group by authorship"
