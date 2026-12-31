# Creates the read-only "metrics" account and the exporters' config files.
set -eu
umask 077
PGPASSWORD=$(cat /run/secrets/db_password)
export PGPASSWORD PGHOST=postgres PGUSER=app PGCONNECT_TIMEOUT=3

sql() { psql -X -q -v ON_ERROR_STOP=1 -d "$1" -f "/config/$2"; }

# The services create their tables on first start, so wait for those.
attempt=0
until sql postgres role.sql && sql orders_db orders.sql && sql products_db products.sql && sql users_db users.sql; do
  attempt=$((attempt + 1))
  [ "$attempt" -lt 40 ] || { echo "the databases are not ready" >&2; exit 1; }
  sleep 3
done

# Both passwords are hexadecimal, so they need no escaping.
sed "s/__PASSWORD__/$(cat /run/secrets/metrics_password)/" /config/sql_exporter.yml > /generated/sql_exporter.yml
printf '{"redis://redis:6379":"%s"}' "$(cat /run/secrets/redis_password)" > /generated/redis.json
