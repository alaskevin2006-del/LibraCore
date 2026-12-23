"""Non-destructive public acceptance: adds labelled QA fixtures, soft-deletes them afterwards.
Use BASE_URL and ACCOUNT_FILE environment variables. TLS verification is mandatory.
Tokens/passwords never appear in the result or console output.
"""
import concurrent.futures
import json
import os
from pathlib import Path
import secrets
import ssl
import time
from datetime import datetime, timezone
from urllib.error import HTTPError
from urllib.request import Request, build_opener, HTTPSHandler, ProxyHandler

def main():
    base=os.environ['BASE_URL'].rstrip('/')
    accounts=json.loads(Path(os.environ['ACCOUNT_FILE']).read_text(encoding='utf-8'))
    admin=next(a for a in accounts if a['role']=='admin' and a['is_active'])
    reader=next(a for a in accounts if a['role']=='reader' and a['is_active'])
    checks=[]
    def check(name,ok):
        if not ok:raise AssertionError(name)
        checks.append(name);print('PASS',name,flush=True)
    def request(path,method='GET',body=None,token=None,status=200):
        headers={}
        if body is not None:headers['Content-Type']='application/json';body=json.dumps(body).encode()
        if token:headers['Authorization']='Bearer '+token
        # Each worker owns its opener. Never use system HTTP proxies for the host IP.
        opener=build_opener(ProxyHandler({}),HTTPSHandler(context=ssl.create_default_context()))
        try:r=opener.open(Request(base+path,data=body,headers=headers,method=method),timeout=40)
        except HTTPError as e:r=e
        raw=r.read();value=json.loads(raw) if raw else None
        if status is not None and r.status!=status:raise AssertionError(f'{method} {path}: expected {status}, got {r.status}')
        return r.status,value
    def login(a):return request('/api/v1/auth/login','POST',{'username':a['username'],'password':a['password']})[1]['data']['access_token']
    request('/health');request('/ready');check('HTTPS liveness and readiness',True)
    request('/api/v1/auth/login','POST',{},status=422);check('login route exists (not 404)',True)
    at=login(admin);rt=login(reader)
    request('/api/v1/me',token=at);request('/api/v1/me',token=rt);check('migrated administrator and reader can login',True)
    request('/api/v1/readers',token=rt,status=403);request('/api/v1/loans',token=rt,status=403)
    request('/api/v1/books','POST',{'title':'denied','author':'QA'},token=rt,status=403);check('reader cannot perform administrator operations',True)
    count=request('/api/v1/books')[1]['meta']['total'];check('legacy catalog remains visible',count>=15)
    history=request('/api/v1/me/loans',token=rt)[1]['data'];check('legacy loan history retained',any(l['status']=='active' for l in history))
    tag='qa-'+secrets.token_hex(6)
    password=secrets.token_urlsafe(18)
    user=request('/api/v1/readers','POST',{'username':tag,'display_name':'公网验收读者','password':password},at,201)[1]['data']
    qt=login({'username':tag,'password':password})
    book=request('/api/v1/books','POST',{'title':'公网验收-'+tag,'author':'自动验收'},at,201)[1]['data']
    bp='/api/v1/books/'+book['id']
    request(bp,'PATCH',{'category':'验收'},at)
    copy=request(bp+'/copies','POST',{'barcode':tag},at,201)[1]['data']
    check('admin creates reader, book and physical copy',True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        results=list(pool.map(lambda _:request('/api/v1/loans','POST',{'copy_id':copy['id']},qt,None),range(4)))
    check('public concurrent borrow has one winner',sorted(s for s,_ in results)==[201,409,409,409])
    loan=next(v['data'] for s,v in results if s==201);lp='/api/v1/loans/'+loan['id']
    check('new timestamps are UTC and current',abs((datetime.now(timezone.utc)-datetime.fromisoformat(loan['borrowed_at'].replace('Z','+00:00'))).total_seconds())<120)
    request(lp,token=rt,status=403);request(bp,'DELETE',token=at,status=409)
    request(lp+'/return','POST',token=qt);request(lp+'/return','POST',token=qt,status=409)
    check('return, ownership and active-loan guards',True)
    request('/api/v1/stats',token=at);request('/api/v1/me/loans?overdue=true',token=rt)
    request('/api/v1/books/export',token=at);check('statistics, overdue and export available',True)
    request('/api/v1/me','PATCH',{'display_name':'公网验收更新'},qt)
    for _ in range(2):request('/api/v1/me/favorites','POST',{'book_id':book['id']},qt)
    favorites=request('/api/v1/me/favorites',token=qt)[1]
    check('favorites persist without duplicates',favorites['meta']['total']==1 and favorites['data'][0]['id']==book['id'])
    request('/api/v1/me/favorites/'+book['id'],'DELETE',token=qt,status=204)
    notice=request('/api/v1/announcements','POST',{'title':'联调验收-'+tag,'body':'仅用于部署验收，随后撤下。'},at,201)[1]['data']
    np='/api/v1/announcements/'+notice['id']
    request(np);request(np,'PATCH',{'body':'验收已更新'},at)
    request(np,'DELETE',token=qt,status=403)
    request(np,'DELETE',token=at,status=204);request(np,status=404)
    check('announcement publish edit and archive with permissions',True)
    old_session=login({'username':tag,'password':password})
    new_password=secrets.token_urlsafe(20)
    request('/api/v1/me/password','POST',{'current_password':password,'new_password':new_password},qt,204)
    request('/api/v1/me',token=qt,status=401);request('/api/v1/me',token=old_session,status=401)
    request('/api/v1/auth/login','POST',{'username':tag,'password':password},status=401)
    qt=login({'username':tag,'password':new_password})
    check('password rotation revokes every session',True)
    request(bp,'DELETE',token=at,status=204)
    request('/api/v1/readers/'+user['id'],'DELETE',token=at,status=204)
    request('/api/v1/me',token=qt,status=401)
    request('/api/v1/auth/logout','POST',token=at,status=204)
    request('/api/v1/auth/logout','POST',token=rt,status=204)
    check('QA fixtures archived and sessions revoked',True)
    report={'tested_at_utc':datetime.now(timezone.utc).isoformat(),'base_url':base,'tls_verified':True,'passed':len(checks),'checks':checks,
            'fixtures':{'book_id':book['id'],'reader_id':user['id'],'loan_id':loan['id'],'state':'archived/disabled/returned'}}
    output=Path(os.environ.get('REPORT_FILE','tests/backend/results-public.json'))
    output.write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    print('Public acceptance completed:',len(checks))
if __name__=='__main__':main()
