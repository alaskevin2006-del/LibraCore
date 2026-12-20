"""Activate the already built image; rollback only this project's API on readiness failure."""
import json
import subprocess
import time
from pathlib import Path
from urllib.request import urlopen
from upgrade_reader_services import main as migrate
ROOT=Path(__file__).resolve().parents[1]
OLD=Path('/srv/libracore/releases/backend-20261207/deploy/compose.backend-host.yaml')
def compose(path):
    subprocess.run(['docker','compose','-p','libracore_backend_v1','-f',str(path),'up','-d','--no-deps','backend'],check=True)
def main():
    migrate()
    new=ROOT/'deploy/compose.backend-host.yaml'
    subprocess.run(['docker','compose','-f',str(new),'config','--quiet'],check=True)
    try:
        compose(new)
        for _ in range(25):
            try:
                if json.load(urlopen('http://127.0.0.1:18082/ready',timeout=2))['status']=='ready':break
            except Exception:pass
            time.sleep(2)
        else:raise RuntimeError('New API readiness failed')
    except Exception:
        compose(OLD)
        raise
    before=json.loads((ROOT/'evidence/containers-before.json').read_text())
    other=[c for c in before if not c['name'].startswith('/libracore')]
    after=json.loads(subprocess.check_output(['docker','inspect']+[c['id'] for c in other],text=True))
    assert all(a['Id']==b['id'] and a['State']['StartedAt']==b['started'] and a['State']['Running'] for a,b in zip(after,other))
    helper=Path('/srv/libracore/runtime/backend-compose.sh')
    helper.write_text((ROOT/'deploy/backend-compose.sh').read_text());helper.chmod(0o700)
    report={'schema_version':2,'image':'libracore-backend:20261208','unchanged_other_containers':len(other),'ready':True}
    (ROOT/'evidence/activation.json').write_text(json.dumps(report,indent=2))
    print(json.dumps(report))
if __name__=='__main__':main()
