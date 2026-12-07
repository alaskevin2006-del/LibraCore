"""Read-only invariants + isolated backup restore rehearsal on this LibraCore host."""
import json
import subprocess
from pathlib import Path
from migrate_week8 import sql

ROOT=Path(__file__).resolve().parents[1]
def main():
    evidence=ROOT/'evidence'
    subprocess.run(['bash',str(ROOT/'deploy/backup_backend.sh')],check=True)
    target='libracore_restorecheck_20261207'
    assert not sql(f"SELECT SCHEMA_NAME FROM information_schema.schemata WHERE SCHEMA_NAME='{target}'"),'Restore target already exists'
    with (evidence/'v1-restore-check.sql').open('w') as f:
        subprocess.run(['docker','exec','libracore-mysql','sh','-c',
          'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysqldump -uroot --single-transaction --no-tablespaces libracore_v1'],stdout=f,check=True)
    (evidence/'v1-restore-check.sql').chmod(0o600)
    sql(f'CREATE DATABASE {target} CHARACTER SET utf8mb4; USE {target};\n'+(evidence/'v1-restore-check.sql').read_text())
    tables=['users','books','book_copies','borrow_records','sessions']
    counts={t:int(sql('SELECT COUNT(*) FROM libracore_v1.'+t)) for t in tables}
    assert all(int(sql('SELECT COUNT(*) FROM '+target+'.'+t))==n for t,n in counts.items())
    invariant="SELECT COUNT(*) FROM {db}.book_copies c WHERE (c.status='borrowed') <> EXISTS(SELECT 1 FROM {db}.borrow_records l WHERE l.copy_id=c.id AND l.status='active')"
    assert sql(invariant.format(db='libracore_v1'))=='0'
    assert sql(invariant.format(db=target))=='0'
    # Drop only the newly created, fixed-name restore sandbox, never a source database.
    sql('DROP DATABASE '+target)
    before=json.loads((evidence/'containers-before.json').read_text())
    other=[c for c in before if not c['name'].startswith('/libracore')]
    after=json.loads(subprocess.check_output(['docker','inspect']+[c['id'] for c in other],text=True))
    assert all(a['Id']==b['id'] and a['State']['StartedAt']==b['started'] and a['State']['Running'] for a,b in zip(after,other))
    ports=json.loads(subprocess.check_output(['docker','inspect','libracore-mysql','libracore-backend'],text=True))
    assert not ports[0]['HostConfig']['PortBindings']
    assert all(binding['HostIp']=='127.0.0.1' for bindings in ports[1]['HostConfig']['PortBindings'].values() for binding in bindings)
    report=dict(counts=counts,copy_loan_invariant=0,restore_verified=True,unchanged_other_containers=len(other),database_ports_public=False,api_loopback_only=True)
    (evidence/'host-verification.json').write_text(json.dumps(report,indent=2))
    print(json.dumps(report))
if __name__=='__main__':main()
