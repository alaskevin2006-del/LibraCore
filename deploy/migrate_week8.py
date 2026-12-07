"""One-time migration of the verified week-eight *demo* database on the existing host.

No source writes. No implicit overwrite of a target schema. Accounts with non-mock
hashes abort instead of silently resetting real accounts. Private evidence stays
on the host (0600). Synthetic copy IDs are explicitly labelled, never real barcodes.
"""
import hashlib
import json
import os
from pathlib import Path
import secrets
import subprocess

ROOT = Path(__file__).resolve().parents[1]
TARGET = 'libracore_v1'
def sql(statement):
    run = subprocess.run(['docker','exec','-i','libracore-mysql','sh','-c',
        'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysql -uroot --default-character-set=utf8mb4 --batch --raw --skip-column-names'],
        input=statement,text=True,capture_output=True)
    if run.returncode:
        raise RuntimeError('SQL failed; raw diagnostic withheld to protect credentials')
    return run.stdout.strip()

def rows(table, fields):
    args=','.join("'%s',%s"%(key,key) for key in fields.split(','))
    return [json.loads(line) for line in sql(f'SELECT JSON_OBJECT({args}) FROM libracore.{table} ORDER BY id').splitlines()]

def literal(value):
    if value is None:return 'NULL'
    if isinstance(value,int):return str(value)
    return "CONVERT(X'%s' USING utf8mb4)" % str(value).encode().hex()

def insert(table, record):
    return f"INSERT INTO {table}({','.join(record)}) VALUES({','.join(literal(v) for v in record.values())});"

def hash_password(password):
    salt=secrets.token_hex(16)
    digest=hashlib.scrypt(password.encode(),salt=salt.encode(),n=131072,r=8,p=1,maxmem=192*1024*1024,dklen=32).hex()
    return 'scrypt-v1$'+salt+'$'+digest

def main():
    os.umask(0o077)
    evidence=ROOT/'evidence';evidence.mkdir(exist_ok=True)
    assert not sql("SELECT SCHEMA_NAME FROM information_schema.schemata WHERE SCHEMA_NAME='libracore_v1'"), 'Target exists: refusing overwrite'
    before=json.loads(subprocess.check_output(['docker','inspect']+subprocess.check_output(['docker','ps','-q'],text=True).split(),text=True))
    snapshot=[{'name':c['Name'],'id':c['Id'],'started':c['State']['StartedAt']} for c in before]
    (evidence/'containers-before.json').write_text(json.dumps(snapshot,indent=2))
    with (evidence/'week8-before.sql').open('w') as backup:
        subprocess.run(['docker','exec','libracore-mysql','sh','-c',
            'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysqldump -uroot --single-transaction --no-tablespaces --databases libracore libra_core'],stdout=backup,check=True)
    books=rows('books','id,isbn,title,author,publisher,publish_year,category,total_copies,available_copies,created_at')
    readers=rows('readers','id,reader_card_id,name,password_hash,email,status,created_at')
    admins=rows('admins','id,username,name,password_hash,created_at')
    loans=rows('borrow_records','id,reader_id,book_id,borrow_time,due_time,return_time,status')
    assert all(u['password_hash'].startswith('mock_hash_') for u in readers+admins), 'Non-demo credentials need an explicit migration policy'
    assert len(books)==15 and len(readers)==3 and len(admins)==1 and len(loans)==2, 'Unexpected source dataset; inspect first'
    statements=['SET time_zone=\'+00:00\';','START TRANSACTION;']
    credentials=[];mapping=[];issues=[]
    for role,users in [('reader',readers),('admin',admins)]:
        for u in users:
            user_id=u['id'] if role=='reader' else 1000000+u['id']
            username=u.get('reader_card_id',u.get('username'));password=secrets.token_urlsafe(18)
            statements.append(insert('users',dict(id=user_id,username=username,password_hash=hash_password(password),role=role,
                display_name=u['name'],email=u.get('email'),is_active=int(u.get('status','active')=='active'))))
            credentials.append(dict(username=username,password=password,role=role,is_active=u.get('status','active')=='active'))
    next_copy=1;copy_for_loan={}
    for b in books:
        statements.append(insert('books', {k:b[k] for k in ['id','isbn','title','author','publisher','category']}))
        # A year alone is not a known publication date. Preserve it in the migration ledger.
        active=[l for l in loans if l['book_id']==b['id'] and l['status']!='returned']
        missing=b['total_copies']-b['available_copies']-len(active)
        assert missing>=0 and b['total_copies']>=1,'Source inventory contradicts loans'
        if missing:issues.append(dict(book_id=b['id'],unexplained_unavailable=missing,action='quarantined as retired until inventory is verified'))
        for i in range(b['total_copies']):
            status='borrowed' if i<len(active) else ('retired' if i<len(active)+missing else 'available')
            statements.append(insert('book_copies',dict(id=next_copy,book_id=b['id'],barcode=f'LEGACY-LOGICAL-{b["id"]}-{i+1}',status=status)))
            if i<len(active):copy_for_loan[active[i]['id']]=next_copy
            next_copy+=1
        mapping.append(dict(book_id=b['id'],legacy_publish_year=b['publish_year'],legacy_created_at=b['created_at']))
    assert all(l['status'] in ('active','overdue') for l in loans),'Returned history requires reviewed mapping'
    for l in loans:
        # Old deployment TZ was Asia/Shanghai. Historical DATETIME values were local wall time.
        from datetime import datetime,timedelta
        utc=lambda value:(datetime.fromisoformat(value)-timedelta(hours=8)).strftime('%Y-%m-%d %H:%M:%S')
        statements.append(insert('borrow_records',dict(id=l['id'],copy_id=copy_for_loan[l['id']],reader_id=l['reader_id'],
            status='active',borrowed_at=utc(l['borrow_time']),due_at=utc(l['due_time']))))
    statements.append('COMMIT;')
    sql('CREATE DATABASE libracore_v1 CHARACTER SET utf8mb4; USE libracore_v1;\n'+(ROOT/'database/v1/schema.sql').read_text())
    sql('USE libracore_v1;\n'+'\n'.join(statements))
    app_password=secrets.token_hex(24)
    sql(f"CREATE USER 'libra_backend_v1'@'%' IDENTIFIED BY '{app_password}'; GRANT SELECT,INSERT,UPDATE,DELETE ON libracore_v1.* TO 'libra_backend_v1'@'%';")
    config=Path('/srv/libracore/runtime/config/backend-v1.env')
    assert not config.exists(),'Runtime config already exists'
    config.write_text(f'MYSQL_HOST=libracore-mysql\nMYSQL_DATABASE=libracore_v1\nMYSQL_USER=libra_backend_v1\nMYSQL_PASSWORD={app_password}\n')
    (evidence/'accounts.private.json').write_text(json.dumps(credentials,ensure_ascii=False,indent=2))
    (evidence/'migration-ledger.private.json').write_text(json.dumps(dict(book_metadata=mapping,loan_copy_mapping=copy_for_loan,inventory_issues=issues),ensure_ascii=False,indent=2))
    summary=dict(books=len(books),copies=next_copy-1,users=len(credentials),loans=len(loans),quarantined=sum(i['unexplained_unavailable'] for i in issues),source_unchanged=True)
    (evidence/'migration-summary.json').write_text(json.dumps(summary,indent=2))
    print(json.dumps(summary))
if __name__=='__main__':main()
