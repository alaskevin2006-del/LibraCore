"""Real HTTP/SQL acceptance in an isolated local database. Never uses existing databases.

python3 tests/backend/integration.py /tmp/libracore-v1-build
Optional MYSQL_TEST_BASE=/path/to/mysql-8 distribution selects real MySQL 8.
"""
import concurrent.futures
import getpass
import json
import os
from pathlib import Path
import secrets
import socket
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone
from urllib.request import Request, urlopen
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from contract import Contract

ROOT = Path(__file__).resolve().parents[2]


def free_port():
    with socket.socket() as sock:
        sock.bind(('127.0.0.1', 0))
        return sock.getsockname()[1]


def main():
    build = Path(sys.argv[1]).resolve()
    mysql_base = os.environ.get('MYSQL_TEST_BASE')
    checks = []
    contract = Contract(ROOT / 'api/backend-v1.yaml')
    def check(name, ok):
        if not ok:
            raise AssertionError(name)
        checks.append(name)
        print('PASS', name, flush=True)

    # Preserve logs in ignored build/ after a failure, never in tracked test results.
    logs = ROOT / 'build/backend-test-logs' / ('mysql8' if mysql_base else 'mariadb')
    logs.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix='libracore-v1-') as directory:
        tmp = Path(directory)
        db_port, http_port = free_port(), free_port()
        db = server = None
        password, admin_password, reader_password = [secrets.token_hex(18) for _ in range(3)]
        db_log = (logs / 'database.log').open('w')
        server_log = (logs / 'server.log').open('w')
        sql_socket = str(tmp / 'mysql.sock')
        db_client = str(Path(mysql_base) / 'bin/mysql') if mysql_base else 'mariadb'
        def sql(statement):
            return subprocess.run([db_client, '--no-defaults', '--socket=' + sql_socket, '-uroot',
                                   '--batch', '--skip-column-names', '--default-character-set=utf8mb4'],
                                  input=statement, text=True, check=True, capture_output=True).stdout.strip()
        def start_db():
            binary = str(Path(mysql_base) / 'bin/mysqld') if mysql_base else 'mariadbd'
            args = [binary, '--no-defaults', '--datadir=' + str(tmp / 'data'),
                    '--socket=' + sql_socket, '--pid-file=' + str(tmp / 'mysql.pid'),
                    '--bind-address=127.0.0.1', '--port=' + str(db_port),
                    '--default-time-zone=+00:00', '--user=' + getpass.getuser()]
            if mysql_base:
                args += ['--basedir=' + mysql_base, '--mysqlx=0', '--log-error-verbosity=2']
            proc = subprocess.Popen(args, stdout=db_log, stderr=subprocess.STDOUT)
            for _ in range(300):
                try:
                    sql('SELECT 1;')
                    return proc
                except subprocess.CalledProcessError:
                    if proc.poll() is not None:
                        raise RuntimeError('Database failed; see build/backend-test-logs/database.log')
                    time.sleep(.1)
            proc.terminate()
            raise RuntimeError('Database startup timeout')
        def request(path, method='GET', body=None, token=None, expected=None, raw=False):
            headers = {}
            if token:
                headers['Authorization'] = 'Bearer ' + token
            if body is not None:
                headers['Content-Type'] = 'application/json'
                body = body.encode() if raw else json.dumps(body).encode()
            req = Request(f'http://127.0.0.1:{http_port}' + path, data=body, method=method, headers=headers)
            try:
                response = urlopen(req, timeout=20)
            except HTTPError as error:
                response = error
            payload = response.read()
            result = json.loads(payload) if payload else None
            if expected is not None and response.status != expected:
                # Never print tokens or credentials from successful responses.
                raise AssertionError(f'{method} {path}: expected {expected}, got {response.status}; code={result.get("code") if isinstance(result, dict) else None}')
            if response.status >= 400:
                assert response.headers.get_content_type() == 'application/problem+json'
                assert result['trace_id'] == response.headers['X-Request-ID']
                assert 'SELECT' not in json.dumps(result) and password not in json.dumps(result)
            if path == '/api/v1/books/export/all' and response.status == 200:
                assert response.headers['Content-Disposition'] == 'attachment; filename=books.json'
            contract.validate(path, method, response.status, result)
            return response.status, result
        def login(username, passwd):
            return request('/api/v1/auth/login', 'POST', {'username': username, 'password': passwd}, expected=200)[1]['data']['access_token']
        def start_server(env):
            proc = subprocess.Popen([str(build / 'libracore-server')], env=env, cwd=tmp, stdout=server_log, stderr=subprocess.STDOUT)
            for _ in range(100):
                try:
                    request('/health', expected=200)
                    return proc
                except URLError:
                    if proc.poll() is not None:
                        raise RuntimeError('Backend failed; see build/backend-test-logs/server.log')
                    time.sleep(.1)
            proc.terminate()
            raise RuntimeError('API startup timeout')
        try:
            if mysql_base:
                subprocess.run([str(Path(mysql_base) / 'bin/mysqld'), '--no-defaults', '--initialize-insecure',
                                '--basedir=' + mysql_base, '--datadir=' + str(tmp / 'data'), '--user=' + getpass.getuser()],
                               check=True, stdout=db_log, stderr=db_log)
            else:
                subprocess.run(['mariadb-install-db', '--no-defaults', '--datadir=' + str(tmp / 'data'),
                                '--auth-root-authentication-method=normal'], check=True, stdout=db_log, stderr=db_log)
            db = start_db()
            database_version = sql('SELECT VERSION();')
            sql('CREATE DATABASE libracore_v1 CHARACTER SET utf8mb4;')
            for name in ('schema.sql', 'migrations/002_reader_services.sql', 'seed.sql', 'migrations/003_book_covers.sql'):
                sql('USE libracore_v1;\n' + (ROOT / 'database/v1' / name).read_text())
            sql(f"CREATE USER 'backend_test'@'127.0.0.1' IDENTIFIED BY '{password}'; GRANT SELECT,INSERT,UPDATE,DELETE ON libracore_v1.* TO 'backend_test'@'127.0.0.1';")
            env = dict(os.environ, MYSQL_USER='backend_test', MYSQL_PASSWORD=password, MYSQL_DATABASE='libracore_v1',
                       MYSQL_HOST='127.0.0.1', MYSQL_PORT=str(db_port), LIBRA_PORT=str(http_port),
                       LIBRA_PUBLIC_URL=f'http://127.0.0.1:{http_port}', LIBRA_COVER_DIR=str(tmp / 'covers'),
                       LIBRA_BIND='127.0.0.1', LIBRA_LOAN_LIMIT='2', LIBRA_LOAN_DAYS='30')
            # Never send test data to an AI endpoint inherited from the developer shell.
            env.update(LIBRA_AI_ENDPOINT='', LIBRA_AI_API_KEY='', LIBRA_AI_MODEL='')
            provision_env = dict(env, LIBRA_ADMIN_USERNAME='test-admin', LIBRA_ADMIN_PASSWORD=admin_password)
            provision = subprocess.run([str(build / 'libracore-admin')], env=provision_env, capture_output=True, timeout=20)
            check('admin provisioned with hashed password', provision.returncode == 0 and sql("SELECT password_hash LIKE 'scrypt-v1$%' FROM libracore_v1.users WHERE username='test-admin'") == '1')
            server = start_server(env)
            request('/ready', expected=200)
            books = request('/api/v1/books', expected=200)[1]
            check('15 real books with 30 physical copies', books['meta']['total'] == 15 and sum(b['total_copies'] for b in books['data']) == 30)
            for query, total in [({'q': '软件工程'}, 1), ({'category': '数学'}, 3), ({'q': "' OR 1=1 --"}, 0), ({'q': '%'}, 0)]:
                check('bound search ' + str(query), request('/api/books?' + urlencode(query), expected=200)[1]['meta']['total'] == total)
            for suffix, status in [('page=0', 400), ('page_size=101', 400), ('q=%FF', 422), ('q=a&keyword=b', 400)]:
                request('/api/v1/books?' + suffix, expected=status)
            request('/api/v1/books/01', expected=400)
            request('/api/v1/books/99999999', expected=404)
            request('/api/v1/books', 'POST', {'title': 'a', 'author': 'b'}, expected=401)
            request('/api/v1/auth/login', 'POST', '{broken', expected=400, raw=True)
            request('/api/v1/auth/login', 'POST', {'username': 'test-admin', 'password': 'wrong'}, expected=401)
            check('validation and missing/invalid authentication', True)
            admin = login('test-admin', admin_password)
            request('/api/v1/me', token=admin, expected=200)
            readers = []
            for name in ('reader-a', 'reader-b'):
                reader = request('/api/v1/readers', 'POST', {'username': name, 'password': reader_password, 'display_name': '测试读者'}, admin, 201)[1]['data']
                check('reader response has no password hash', 'password_hash' not in reader)
                readers.append(reader)
            reader_a, reader_b = [login(name, reader_password) for name in ('reader-a', 'reader-b')]
            from covers import verify_covers
            verify_covers(http_port, admin, reader_a, request, check, contract)
            request('/api/v1/readers', token=reader_a, expected=403)
            request('/api/v1/books', 'POST', {'title': 'a', 'author': 'b'}, reader_a, 403)
            request('/api/v1/stats', token=reader_a, expected=403)
            request('/api/v1/books/export', token=reader_a, expected=403)
            request('/api/v1/books/import', 'POST', {'books': [{'title': 'a', 'author': 'b'}]}, reader_a, 403)
            check('extensions also enforce admin permission', True)
            request('/api/v1/readers', 'POST', {'username': 'reader-a', 'password': reader_password, 'display_name': 'Duplicate'}, admin, 409)
            request('/api/v1/readers/' + readers[0]['id'], 'PATCH', {'display_name': '修改读者', 'email': 'demo@example.org'}, admin, 200)
            request('/api/v1/readers', token=admin, expected=200)
            request('/api/v1/readers/' + readers[0]['id'], token=admin, expected=200)
            book = request('/api/v1/books', 'POST', {'title': '事务测试', 'author': 'Test', 'isbn': 'TX-TEST', 'published_on': '2024-02-29'}, admin, 201)[1]['data']
            book_path = '/api/v1/books/' + book['id']
            request(book_path, 'PATCH', {'publisher': '测试出版社', 'description': '真实数据库测试'}, admin, 200)
            request(book_path, 'PATCH', {'isbn': None}, admin, 422)
            request(book_path, 'PATCH', {'publisher': None}, admin, 200)
            check('PATCH null clears value', request(book_path, expected=200)[1]['data']['publisher'] is None)
            request(book_path, 'PATCH', {'published_on': '2023-02-29'}, admin, 422)
            request(book_path, 'PATCH', {'total_copies': 999}, admin, 422)
            copy = request(book_path + '/copies', 'POST', {'barcode': 'TX-COPY'}, admin, 201)[1]['data']
            request('/api/v1/copies/' + copy['id'], 'PATCH', {'barcode': 'TX-COPY-RENAMED'}, admin, 200)
            request('/api/v1/copies/' + copy['id'], expected=200)
            request(book_path + '/copies', expected=200)
            request('/api/v1/copies/' + copy['id'], 'PATCH', {'status': 'borrowed'}, admin, 422)
            request(book_path + '/copies', 'POST', {'barcode': 'TX-COPY-RENAMED'}, admin, 409)
            check('catalog and reader CRUD contracts', True)
            request('/api/v1/loans', 'POST', {'copy_id': copy['id'], 'reader_id': readers[1]['id']}, reader_a, 422)
            with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
                outcomes = list(pool.map(lambda _: request('/api/v1/loans', 'POST', {'copy_id': copy['id']}, reader_a), range(8)))
            print('Concurrent claim statuses:', [(status, body.get('code')) for status, body in outcomes], flush=True)
            check('8 concurrent claims: one winner and seven conflicts', sorted(s for s, _ in outcomes) == [201] + [409] * 7)
            loan = next(body['data'] for status, body in outcomes if status == 201)
            loan_path = '/api/v1/loans/' + loan['id']
            check('loan duration is 30 days', sql(f"SELECT DATEDIFF(due_at,borrowed_at) FROM libracore_v1.borrow_records WHERE id={loan['id']}") == '30')
            request(loan_path, token=reader_b, expected=403)
            request(loan_path + '/return', 'POST', token=reader_b, expected=403)
            request(loan_path, token=reader_a, expected=200)
            request('/api/v1/me/loans?reader_id=' + readers[1]['id'], token=reader_a, expected=403)
            request('/api/v1/loans', token=reader_a, expected=403)
            request('/api/v1/me/loans?status=active', token=reader_a, expected=200)
            request('/api/v1/loans?reader_id=' + readers[0]['id'], token=admin, expected=200)
            request(book_path, 'DELETE', token=admin, expected=409)
            request('/api/v1/copies/' + copy['id'], 'DELETE', token=admin, expected=409)
            request('/api/v1/readers/' + readers[0]['id'], 'DELETE', token=admin, expected=409)
            request('/api/v1/readers/' + readers[0]['id'], 'PATCH', {'is_active': False}, admin, 409)
            check('ownership and active-loan deletion guards', True)
            sql(f"UPDATE libracore_v1.borrow_records SET borrowed_at=DATE_SUB(UTC_TIMESTAMP(),INTERVAL 40 DAY),due_at=DATE_SUB(UTC_TIMESTAMP(),INTERVAL 10 DAY) WHERE id={loan['id']}")
            overdue = request('/api/v1/me/loans?overdue=true', token=reader_a, expected=200)[1]
            stats = request('/api/v1/stats', token=admin, expected=200)[1]['data']
            check('overdue and statistics agree with SQL', overdue['meta']['total'] == 1 and stats['overdue'] == 1 and stats['active'] == 1 and stats['total'] == 1)
            # Account lock prevents two different copies from bypassing the per-reader limit.
            with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
                limits = list(pool.map(lambda copy_id: request('/api/v1/loans', 'POST', {'copy_id': copy_id}, reader_a), ['1', '2']))
            check('concurrent different books respect reader limit', sorted(s for s, _ in limits) == [201, 409])
            other_loan = next(body['data'] for s, body in limits if s == 201)
            request('/api/v1/loans/' + other_loan['id'] + '/return', 'POST', token=admin, expected=200)
            with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
                returned = list(pool.map(lambda _: request(loan_path + '/return', 'POST', token=reader_a), range(2)))
            check('concurrent return only succeeds once', sorted(s for s, _ in returned) == [200, 409])
            check('return restores available inventory', request(book_path, expected=200)[1]['data']['available_copies'] == 1)
            request('/api/v1/copies/' + copy['id'], 'DELETE', token=admin, expected=204)
            request('/api/v1/loans', 'POST', {'copy_id': copy['id']}, reader_b, 409)
            request(book_path, 'DELETE', token=admin, expected=204)
            check('archive hides listing but preserves history', request('/api/v1/books?q=' + 'TX-TEST', expected=200)[1]['meta']['total'] == 0 and request(book_path, expected=200)[1]['data']['status'] == 'archived')
            request('/api/v1/readers/' + readers[0]['id'], 'DELETE', token=admin, expected=204)
            request('/api/v1/me', token=reader_a, expected=401)
            # 停用账号登录返回 403，前端据此提示“账号已停用”而非“密码错误”。
            request('/api/v1/auth/login', 'POST', {'username': 'reader-a', 'password': reader_password}, expected=403)
            request('/api/v1/readers/' + readers[0]['id'], 'PATCH', {'is_active': True}, admin, 200)
            reader_a = login('reader-a', reader_password)
            request(loan_path, token=reader_a, expected=200)
            check('disable revokes sessions; historical loan preserved', True)
            before = int(sql('SELECT COUNT(*) FROM libracore_v1.books'))
            request('/api/v1/books/import', 'POST', {'books': [{'title': 'Rollback', 'author': 'A', 'isbn': 'ROLLBACK'}, {'title': 'Duplicate', 'author': 'B', 'isbn': 'DEMO-001'}]}, admin, 409)
            check('failed import rolls back all earlier inserts', int(sql('SELECT COUNT(*) FROM libracore_v1.books')) == before)
            request('/api/v1/books/import', 'POST', {'books': [{'title': '导入一', 'author': 'A'}]}, admin, 422)
            request('/api/v1/books/import', 'POST', {'books': [{'title': '导入一', 'author': 'A', 'isbn': 'IMPORT-01'}, {'title': '导入二', 'author': 'B', 'isbn': 'IMPORT-02'}]}, admin, 201)
            exported = request('/api/v1/books/export?page_size=2', token=admin, expected=200)[1]
            check('bounded export has pagination metadata', len(exported['data']) == 2 and exported['meta']['total'] == 17)
            # Simulate a failure after copy UPDATE but before loan INSERT, checking atomic rollback.
            sql("USE libracore_v1; CREATE TRIGGER fail_loan BEFORE INSERT ON borrow_records FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='test fault';")
            request('/api/v1/loans', 'POST', {'copy_id': '3'}, reader_b, 503)
            sql('USE libracore_v1; DROP TRIGGER fail_loan;')
            check('injected mid-transaction SQL failure restores copy', sql('SELECT status FROM libracore_v1.book_copies WHERE id=3') == 'available')
            admin_loan = request('/api/v1/loans', 'POST', {'copy_id': '3', 'reader_id': readers[1]['id']}, admin, 201)[1]['data']
            request('/api/v1/loans/' + admin_loan['id'] + '/return', 'POST', token=admin, expected=200)
            # Reader-facing extensions: real persistence, ownership and revocation.
            updated = request('/api/v1/me', 'PATCH', {'display_name': 'New reader', 'email': 'reader@example.org'}, reader_b, 200)[1]['data']
            check('self profile update preserves role', updated['role'] == 'reader' and updated['email'] == 'reader@example.org')
            request('/api/v1/me', 'PATCH', {'role': 'admin'}, reader_b, 422)
            for _ in range(2): request('/api/v1/me/favorites', 'POST', {'book_id':'1'}, reader_b, 200)
            check('favorites are idempotent and private', request('/api/v1/me/favorites', token=reader_b, expected=200)[1]['meta']['total']==1 and request('/api/v1/me/favorites', token=reader_a, expected=200)[1]['meta']['total']==0)
            request('/api/v1/me/favorites/1', 'DELETE', token=reader_a, expected=204)
            check('another reader cannot remove favorites', request('/api/v1/me/favorites', token=reader_b, expected=200)[1]['meta']['total']==1)
            request('/api/v1/me/favorites/1', 'DELETE', token=reader_b, expected=204)
            request('/api/v1/announcements', 'POST', {'title':'Notice','body':'Hello'}, reader_b, 403)
            notice=request('/api/v1/announcements', 'POST', {'title':'Notice','body':'Hello'}, admin, 201)[1]['data']
            np='/api/v1/announcements/'+notice['id']
            request(np, expected=200)
            request(np, 'PATCH', {'body':'Updated'}, admin, 200)
            check('published announcements visible publicly', request('/api/v1/announcements', expected=200)[1]['data'][0]['body']=='Updated')
            request(np, 'DELETE', token=admin, expected=204)
            request(np, expected=404)
            second=login('reader-b',reader_password)
            request('/api/v1/me/password','POST',{'current_password':'wrong','new_password':'new-password-test'},reader_b,403)
            request('/api/v1/me/password','POST',{'current_password':reader_password,'new_password':'new-password-test'},reader_b,204)
            request('/api/v1/me',token=second,expected=401)
            request('/api/v1/me',token=reader_b,expected=401)
            request('/api/v1/auth/login','POST',{'username':'reader-b','password':reader_password},expected=401)
            reader_b=login('reader-b','new-password-test')
            check('password change revokes all sessions and old password', True)
            if os.environ.get('LIBRA_QT_RUNNER'):
                qt_env = dict(os.environ, QT_QPA_PLATFORM='offscreen', QT_QUICK_BACKEND='software',
                              LIBRACORE_API_URL=f'http://127.0.0.1:{http_port}',
                              LIBRA_TEST_ADMIN_PASSWORD=admin_password, LIBRA_TEST_READER_PASSWORD='new-password-test')
                qt = subprocess.run([os.environ['LIBRA_QT_RUNNER'], '-input', str(ROOT/'tests/client')],
                                    env=qt_env, text=True, capture_output=True, timeout=180)
                (logs/'qt.log').write_text(qt.stdout+qt.stderr)
                check('real Qt pages and borrow confirmation against live database', qt.returncode==0)
                reader_b = login('reader-b', 'new-password-test')  # GUI password test revoked the earlier session.

            request('/api/v1/auth/logout', 'POST', token=reader_b, expected=204)
            request('/api/v1/me', token=reader_b, expected=401)
            sql("UPDATE libracore_v1.sessions SET expires_at=DATE_SUB(UTC_TIMESTAMP(),INTERVAL 1 SECOND)")
            request('/api/v1/me', token=admin, expected=401)
            admin = login('test-admin', admin_password)
            check('logout and token expiry enforced', True)
            sql("INSERT INTO libracore_v1.books(id,title,author) VALUES(9007199254740993,'Large ID','Test')")
            check('BIGINT IDs preserved as strings', request('/api/v1/books/9007199254740993', expected=200)[1]['data']['id'] == '9007199254740993')
            invariant = "SELECT COUNT(*) FROM libracore_v1.book_copies c WHERE (c.status='borrowed') <> EXISTS(SELECT 1 FROM libracore_v1.borrow_records l WHERE l.copy_id=c.id AND l.status='active')"
            check('SQL copy/loan invariant holds', sql(invariant) == '0')
            dump_binary = str(Path(mysql_base) / 'bin/mysqldump') if mysql_base else 'mariadb-dump'
            backup = subprocess.check_output([dump_binary, '--no-defaults', '--socket=' + sql_socket,
                                              '-uroot', '--single-transaction', '--no-tablespaces', 'libracore_v1'], text=True)
            sql('CREATE DATABASE libracore_restore CHARACTER SET utf8mb4;')
            sql('USE libracore_restore;\n' + backup)
            table_counts = ['users', 'books', 'book_copies', 'borrow_records', 'sessions', 'favorites', 'announcements']
            check('backup restored into separate database', all(
                sql(f'SELECT COUNT(*) FROM libracore_v1.{table}') == sql(f'SELECT COUNT(*) FROM libracore_restore.{table}')
                for table in table_counts) and sql(invariant.replace('libracore_v1', 'libracore_restore')) == '0')
            server.terminate(); server.wait(timeout=15); server = None
            server = start_server(env)
            request('/api/v1/me', token=admin, expected=200)
            check('API restart preserves sessions and data', request('/api/v1/books/9007199254740993', expected=200)[1]['data']['id'] == '9007199254740993')
            db.terminate(); db.wait(timeout=20); db = None
            request('/api/v1/books', expected=503)
            request('/ready', expected=503)
            request('/health', expected=200)
            check('database outage gives 503 while liveness stays up', True)
            db = start_db()
            for _ in range(100):
                if request('/ready')[0] == 200:
                    break
                time.sleep(.1)
            request('/api/v1/me', token=admin, expected=200)
            check('database restart persists and reconnects', sql(invariant) == '0')
            cover_id = sql("SELECT id FROM libracore_v1.books WHERE cover_url IS NOT NULL LIMIT 1")
            saved_url = request('/api/v1/books/' + cover_id, expected=200)[1]['data']['cover_url']
            server.terminate(); server.wait(timeout=20)
            server = start_server(env)
            with urlopen(saved_url, timeout=10) as response:
                check('cover bytes and SQL URL survive backend process restart',
                      bool(response.read()) and request('/api/v1/books/' + cover_id, expected=200)[1]['data']['cover_url'] == saved_url)

            from account_recommendations import mock_provider, verify_accounts, verify_recommendations
            verify_accounts(request, check, login, admin, readers[0]['id'], reader_password)
            disabled = request('/api/v1/recommendations', 'POST', {'query': 'test'}, admin, 503)[1]
            check('missing AI settings only disable recommendations', disabled['code'] == 'AI_NOT_CONFIGURED')
            server.terminate()
            server.wait(timeout=15)
            server = None
            with mock_provider() as endpoint:
                server = start_server(dict(env, LIBRA_AI_ENDPOINT=endpoint,
                                           LIBRA_AI_API_KEY='local-test-key', LIBRA_AI_MODEL='test-model'))
                verify_recommendations(request, check, login, admin, sql)

            # Cheap successful request flood at the end proves rate limit without repeated password derivation.
            for _ in range(31):
                status, _ = request('/api/v1/auth/login', 'POST', {})
                if status == 429:
                    break
            check('login requests are rate limited', status == 429)
            server.terminate(); server.wait(timeout=15); server = None
            missing = dict(env); missing.pop('MYSQL_PASSWORD')
            failure = subprocess.run([str(build / 'libracore-server')], env=missing, capture_output=True, timeout=5)
            check('startup without credentials fails', failure.returncode != 0)
            expected_operations = {(path, method) for path, item in contract.spec['paths'].items()
                                   for method in item if method in ('get', 'post', 'patch', 'delete')}
            check('all contract operations exercised', contract.seen == expected_operations)
            server_log.flush()
            log_text = (logs / 'server.log').read_text()
            password_hashes = sql('SELECT password_hash FROM libracore_v1.users').splitlines()
            check('logs omit credentials and bearer tokens', all(secret not in log_text for secret in [password, admin_password, reader_password, admin, reader_a, reader_b, 'local-test-key', '人工智能入门'] + password_hashes))
        finally:
            for proc in (server, db):
                if proc and proc.poll() is None:
                    proc.terminate(); proc.wait(timeout=20)
            db_log.close(); server_log.close()
    report = {'tested_at_utc': datetime.now(timezone.utc).isoformat(), 'database': database_version,
              'passed': len(checks), 'checks': checks, 'scope': 'isolated local HTTP + real SQL', 'qt_exercised': bool(os.environ.get('LIBRA_QT_RUNNER'))}
    target = ROOT / 'tests/backend' / os.environ.get('LIBRA_TEST_REPORT', 'results-mysql8.json' if mysql_base else 'results-mariadb.json')
    target.write_text(json.dumps(report, ensure_ascii=False, indent=2) + '\n')
    print(f'Passed {len(checks)} checks; {target}')


if __name__ == '__main__':
    main()
