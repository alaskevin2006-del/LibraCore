"""Apply only additive schema 2 to the verified LibraCore database after a private backup.
Application image activation is separate; schema 1 binaries remain compatible.
"""
import json
import os
import subprocess
from pathlib import Path
from migrate_week8 import sql
ROOT = Path(__file__).resolve().parents[1]
def main():
    os.umask(0o077)
    evidence=ROOT/'evidence'
    evidence.mkdir(exist_ok=True)
    versions=sql('SELECT version FROM libracore_v1.schema_version ORDER BY version').splitlines()
    if versions == ['1','2']:
        print('Schema 2 already applied; no changes')
        return
    assert versions == ['1'], 'Unexpected schema version'
    assert sql("SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='libracore_v1' AND table_name IN ('favorites','announcements')") == '0', 'Partial migration requires review'
    containers=json.loads(subprocess.check_output(['docker','inspect']+subprocess.check_output(['docker','ps','-q'],text=True).split(),text=True))
    (evidence/'containers-before.json').write_text(json.dumps([{'name':c['Name'],'id':c['Id'],'started':c['State']['StartedAt']} for c in containers]))
    with (evidence/'before-schema2.sql').open('w') as backup:
        subprocess.run(['docker','exec','libracore-mysql','sh','-c','MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysqldump -uroot --single-transaction --no-tablespaces libracore_v1'],stdout=backup,check=True)
    sql('USE libracore_v1;'+(ROOT/'database/v1/migrations/002_reader_services.sql').read_text())
    assert sql('SELECT MAX(version) FROM libracore_v1.schema_version') == '2'
    print('Backup saved privately; additive schema 2 applied')
if __name__=='__main__':main()
