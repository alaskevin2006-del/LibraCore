"""Append one LibraCore backup entry to the deploying user's cron; preserve other entries."""
from pathlib import Path
import subprocess
ROOT=Path(__file__).resolve().parents[1]
entry=f'15 3 * * * /bin/bash {ROOT}/deploy/backup_backend.sh >> /srv/libracore/runtime/backups/backend-v1/cron.log 2>&1 # libracore-backend-v1-backup'
result=subprocess.run(['crontab','-l'],capture_output=True,text=True)
assert result.returncode in (0,1)
old=result.stdout
if 'libracore-backend-v1-backup' not in old:
    subprocess.run(['crontab','-'],input=old.rstrip()+'\n'+entry+'\n',text=True,check=True)
print('Daily 03:15 host-local backup entry installed; other cron entries preserved.')
