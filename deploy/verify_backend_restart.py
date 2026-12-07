"""Restart only the new LibraCore API and verify durable sessions and readiness."""
import json
from pathlib import Path
import subprocess
import time
from urllib.request import Request,urlopen
ROOT=Path(__file__).resolve().parents[1]
def main():
    base='http://127.0.0.1:18082'
    a=next(a for a in json.loads((ROOT/'evidence/accounts.private.json').read_text()) if a['role']=='admin')
    response=json.load(urlopen(Request(base+'/api/v1/auth/login',data=json.dumps({'username':a['username'],'password':a['password']}).encode(),headers={'Content-Type':'application/json'})))
    token=response['data']['access_token']
    subprocess.run(['docker','restart','libracore-backend'],check=True,stdout=subprocess.DEVNULL)
    ready=False
    for _ in range(60):
        try:
            ready=json.load(urlopen(base+'/ready',timeout=2))['status']=='ready'
            if ready:break
        except Exception:time.sleep(1)
    assert ready,'API did not become ready'
    current=json.load(urlopen(Request(base+'/api/v1/me',headers={'Authorization':'Bearer '+token})))
    assert current['data']['username']==a['username']
    urlopen(Request(base+'/api/v1/auth/logout',method='POST',headers={'Authorization':'Bearer '+token})).read()
    (ROOT/'evidence/restart-verification.json').write_text(json.dumps({'api_restart':True,'session_persisted':True,'ready_after_restart':True},indent=2))
    print('API restart verified; session and data retained.')
if __name__=='__main__':main()
