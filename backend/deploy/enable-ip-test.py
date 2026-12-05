"""Root-only, reversible activation of a separate IP HTTPS API prefix.

Does not open public signup, replace certificates or change existing locations.
"""
from pathlib import Path
import os, shutil, subprocess, time

assert os.geteuid()==0
config=Path('/etc/nginx/nginx.conf')
original=config.read_text()
include='        include /etc/nginx/plantquest-api.location.conf;'
marker='        listen 443 ssl default_server;'
if include not in original:
    if original.count(marker)!=1:raise SystemExit('HTTPS server layout changed; no config written')
    modified=original.replace(marker,marker+'\n'+include)
else:modified=original
destination=Path('/etc/nginx/plantquest-api.location.conf')
old_location=destination.read_bytes() if destination.exists() else None
backup=config.with_name('nginx.conf.pre-plantquest-'+str(time.time_ns()))
shutil.copy2(config,backup)
try:
    destination.write_bytes((Path(__file__).parent/'nginx.ip-test.location.conf').read_bytes())
    destination.chmod(0o644)
    config.write_text(modified)
    subprocess.run(['/usr/sbin/nginx','-t'],check=True)
    subprocess.run(['systemctl','reload','nginx'],check=True)
except BaseException:
    config.write_text(original)
    if old_location is None:destination.unlink(missing_ok=True)
    else:destination.write_bytes(old_location)
    raise
print('Enabled /plantquest/ on existing IP HTTPS listener; existing routes retained')
