#!/usr/bin/env bash
# Reviewed private installation. Does not modify Nginx, public ports or other apps.
set -euo pipefail
test "$(id -u)" = 0
test -f /opt/plantquest/current/backend/requirements.lock
if ! command -v /usr/pgsql-17/bin/postgres >/dev/null; then
    cat > /etc/yum.repos.d/plantquest-pgdg.repo <<'REPO'
[plantquest-pgdg-common]
name=PlantQuest PostgreSQL common
baseurl=https://mirrors.aliyun.com/postgresql/repos/yum/common/redhat/rhel-8-x86_64/
enabled=0
gpgcheck=1
gpgkey=https://download.postgresql.org/pub/repos/yum/keys/PGDG-RPM-GPG-KEY-RHEL
module_hotfixes=1
[plantquest-pgdg17]
name=PlantQuest PostgreSQL 17
baseurl=https://mirrors.aliyun.com/postgresql/repos/yum/17/redhat/rhel-8-x86_64/
enabled=0
gpgcheck=1
gpgkey=https://download.postgresql.org/pub/repos/yum/keys/PGDG-RPM-GPG-KEY-RHEL
module_hotfixes=1
REPO
    dnf install -y --disablerepo='*' --enablerepo=alinux3-os,alinux3-updates,plantquest-pgdg-common,plantquest-pgdg17 --setopt=timeout=20 --setopt=retries=1 postgresql17-server postgresql17
fi
if ! test -f /var/lib/pgsql/17/data/PG_VERSION; then
    /usr/pgsql-17/bin/postgresql-17-setup initdb
    cat >> /var/lib/pgsql/17/data/postgresql.conf <<'PG'

# PlantQuest: Unix socket only; no database port is exposed.
listen_addresses = ''
shared_buffers = '64MB'
max_connections = 30
log_statement = 'none'
log_min_error_statement = 'panic'
PG
fi
systemctl enable --now postgresql-17
id plantquest >/dev/null 2>&1 || useradd --system --home-dir /var/lib/plantquest --shell /sbin/nologin plantquest
install -d -o plantquest -g plantquest -m 700 /var/lib/plantquest
install -d -m 700 /etc/plantquest /var/backups/plantquest
runuser -u postgres -- /usr/pgsql-17/bin/psql -tAc "SELECT 1 FROM pg_roles WHERE rolname='plantquest'" | grep -q 1 || runuser -u postgres -- /usr/pgsql-17/bin/createuser plantquest
runuser -u postgres -- /usr/pgsql-17/bin/psql -tAc "SELECT 1 FROM pg_database WHERE datname='plantquest'" | grep -q 1 || runuser -u postgres -- /usr/pgsql-17/bin/createdb -O plantquest plantquest
test -x /opt/plantquest/venv/bin/python || python3.11 -m venv /opt/plantquest/venv
/opt/plantquest/venv/bin/pip install --disable-pip-version-check -q -r /opt/plantquest/current/backend/requirements.lock
if ! test -f /etc/plantquest/service.env; then
    python3.11 - <<'PY'
from pathlib import Path
import secrets
p=Path('/etc/plantquest/service.env')
p.write_text('PQ_ENV=production\nPQ_DATABASE_URL="postgresql+psycopg:///plantquest?host=/var/run/postgresql"\n'
 'PQ_SECRET='+secrets.token_hex(32)+'\nPQ_DATA_KEY='+secrets.token_hex(32)+'\n'
 'PQ_PUBLIC_URL=https://plantquest.0517.online\nPQ_PUBLIC_SIGNUP=false\nPQ_PUBLIC_RELEASE_APPROVED=false\n'
 'PQ_CONTENT_ROOT=/opt/plantquest/current\nPQ_MAIL_MODE=resend\nRESEND_API_KEY=\n'
 'PQ_MAIL_FROM="探植记 <no-reply@mail.0517.online>"\nPQ_STORAGE=oss\n'
 'PQ_SUPPORT_EMAIL=2453798@tongji.edu.cn\nPQ_OPERATOR_NAME=\nPQ_POLICY_VERSION=2026-10-30\n')
p.chmod(0o600)
PY
fi
install -m 644 /opt/plantquest/current/backend/deploy/plantquest.service /etc/systemd/system/plantquest.service
if ! test -f /etc/plantquest/backup.key; then
    python3.11 - <<'PY'
from pathlib import Path
import secrets
p=Path('/etc/plantquest/backup.key');p.write_text(secrets.token_hex(32)+'\n');p.chmod(0o600)
PY
fi
install -m 644 /opt/plantquest/current/backend/deploy/plantquest-backup.service /etc/systemd/system/plantquest-backup.service
install -m 644 /opt/plantquest/current/backend/deploy/plantquest-backup.timer /etc/systemd/system/plantquest-backup.timer
systemctl daemon-reload
systemctl enable --now plantquest
systemctl enable --now plantquest-backup.timer
