"""Switch only LibraCore's existing HTTPS upstream after an authenticated readiness probe."""
import json
from pathlib import Path
import subprocess
from urllib.request import Request,urlopen

ROOT=Path(__file__).resolve().parents[1]
def main():
    base='http://127.0.0.1:18082'
    assert json.load(urlopen(base+'/ready',timeout=10))['status']=='ready'
    accounts=json.loads((ROOT/'evidence/accounts.private.json').read_text())
    for account in accounts:
        if not account['is_active']:continue
        body=json.dumps({'username':account['username'],'password':account['password']}).encode()
        response=json.load(urlopen(Request(base+'/api/v1/auth/login',data=body,headers={'Content-Type':'application/json'}),timeout=30))
        token=response['data']['access_token']
        assert response['data']['user']['role']==account['role']
        urlopen(Request(base+'/api/v1/auth/logout',method='POST',headers={'Authorization':'Bearer '+token}),timeout=10).read()
    config=Path('/srv/libracore/releases/week8-20261101-lkx/deploy/Caddyfile.existing-host')
    old=config.read_text()
    assert 'reverse_proxy api:8080' in old,'Unexpected upstream; review before changing'
    (ROOT/'evidence/Caddyfile.before').write_text(old)
    # In-place write preserves the inode of the existing bind mount.
    config.write_text(old.replace('reverse_proxy api:8080','reverse_proxy libracore-backend:8080'))
    try:
        subprocess.run(['docker','exec','libracore-https','caddy','validate','--config','/etc/caddy/Caddyfile','--adapter','caddyfile'],check=True)
        subprocess.run(['docker','exec','libracore-https','caddy','reload','--config','/etc/caddy/Caddyfile','--adapter','caddyfile','--force'],check=True)
    except Exception:
        config.write_text(old)
        subprocess.run(['docker','exec','libracore-https','caddy','reload','--config','/etc/caddy/Caddyfile','--adapter','caddyfile','--force'],check=True)
        raise
    print('LibraCore upstream switched; other gateways untouched.')
if __name__=='__main__':main()
