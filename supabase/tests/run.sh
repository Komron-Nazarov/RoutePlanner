#!/bin/sh
# Checks the migrations and the access rules in a throwaway Postgres. Needs Docker.
set -e
cd "$(dirname "$0")/.."
name="tracking-check-$$"
docker run --rm -d --name "$name" -e POSTGRES_PASSWORD=check postgres:17-alpine > /dev/null
trap 'docker rm -fv "$name" > /dev/null' EXIT
until docker exec "$name" pg_isready -h 127.0.0.1 -U postgres > /dev/null 2>&1; do sleep 0.3; done
{
    echo '\set ON_ERROR_STOP on'
    cat tests/stubs.sql
    # pg_cron is not in this image, the stub has cron.schedule.
    cat migrations/*.sql | grep -v '^create extension'
} | docker exec -i "$name" psql -q -h 127.0.0.1 -U postgres -v ON_ERROR_STOP=1 > /dev/null
docker exec -i "$name" psql -qAt -h 127.0.0.1 -U postgres -v ON_ERROR_STOP=1 < tests/access.sql 2>&1 | sed 's/^INFO:  //' | grep -v '^$'
