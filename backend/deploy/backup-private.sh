#!/usr/bin/env bash
set -euo pipefail
umask 077
test "$(id -u)" = 0
test -s /etc/plantquest/backup.key
install -d -m 700 /var/backups/plantquest
archive="/var/backups/plantquest/$(date -u +%Y%m%dT%H%M%SZ).pgdump.enc"
partial="${archive}.partial"
export PYTHONPATH=/opt/plantquest/current/backend
trap 'rm -f "$partial"' EXIT
runuser -u postgres -- /usr/pgsql-17/bin/pg_dump --format=custom plantquest | \
    /opt/plantquest/venv/bin/python -m plantquest.backup encrypt --key /etc/plantquest/backup.key > "$partial"
# Validate readability before accepting this backup.
/opt/plantquest/venv/bin/python -m plantquest.backup decrypt --key /etc/plantquest/backup.key --input "$partial" | \
    {
        /usr/pgsql-17/bin/pg_restore --list > /dev/null
        # --list may finish before the dump ends. Drain the remaining bytes so
        # decrypt can verify the final GCM tag without a broken output pipe.
        cat > /dev/null
    }
mv "$partial" "$archive"
# The durable deletion journal is separate; never roll it back with the dump.
find /var/backups/plantquest -maxdepth 1 -type f -name '*.pgdump.enc' -mtime +6 -delete
