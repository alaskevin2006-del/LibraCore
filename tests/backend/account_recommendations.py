"""Account and recommendation checks against the isolated HTTP/SQL fixture."""
import json
import secrets
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from threading import Event, Thread


slow_call = Event()
release_call = Event()


def verify_accounts(request, check, login, admin, reader_id, old_password):
    token = login('reader-a', old_password)
    other = login('reader-a', old_password)
    nickname = '/api/v1/me/nickname'
    original = request('/api/v1/me', token=token)[1]['data']
    request(nickname, 'PATCH', {'nickname': '匿名'}, expected=401)
    for name in ['　 ', '名' * 101]:
        request('/api/v1/me', 'PATCH', {'display_name': name}, token, 422)
    profile = request('/api/v1/me', 'PATCH', {'display_name': '  小栖读者　'}, token, 200)[1]['data']
    check('reader contract persists trimmed display_name and preserves other fields',
          profile == dict(original, display_name='小栖读者') and
          request('/api/v1/me', token=other)[1]['data'] == profile)
    for invalid in [{}, {'nickname': '   '}, {'nickname': '字' * 101},
                    {'nickname': '其他', 'id': '1'}, {'nickname': '其他', 'is_active': False}]:
        request(nickname, 'PATCH', invalid, token, 422)
    updated = request(nickname, 'PATCH', {'nickname': '图书爱好者'}, token, 200)[1]['data']
    check('nickname only changes own display_name and persists across sessions',
          updated == dict(original, display_name='图书爱好者') and
          request('/api/v1/me', token=other)[1]['data'] == updated)

    reset = '/api/v1/readers/' + reader_id + '/password/reset'
    new_password = secrets.token_hex(16)
    payload = {'new_password': new_password}
    request(reset, 'POST', payload, expected=401)
    request(reset, 'POST', payload, token, 403)
    admin_id = request('/api/v1/me', token=admin)[1]['data']['id']
    for target in [admin_id, '99999999']:
        request('/api/v1/readers/' + target + '/password/reset', 'POST', payload, admin, 404)
    request(reset, 'POST', {'new_password': 'short'}, admin, 422)
    request(reset, 'POST', dict(payload, role='admin'), admin, 422)
    request('/api/v1/me', token=token, expected=200)
    request(reset, 'POST', payload, admin, 204)
    for old_token in [token, other]:
        request('/api/v1/me', token=old_token, expected=401)
    request('/api/v1/auth/login', 'POST', {'username': 'reader-a', 'password': old_password},
            expected=401)
    fresh = login('reader-a', new_password)
    check('only admin resets a reader, revoking all old sessions and preserving profile',
          request('/api/v1/me', token=fresh)[1]['data'] == updated)


class Provider(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        assert self.path == '/v1/chat/completions'
        assert self.headers['Authorization'] == 'Bearer local-test-key'
        body = json.loads(self.rfile.read(int(self.headers['Content-Length'])))
        assert body['model'] == 'test-model'
        prompt = json.loads(body['messages'][1]['content'])
        assert body['stream'] is False and len(body['messages']) == 2
        if 'message' in prompt:
            assert set(prompt) == {'message', 'books'}
            assert len(prompt['books']) > 100
            assert all(set(book) == {'id', 'title', 'author', 'category', 'description',
                                     'available_copies'} for book in prompt['books'])
            text = prompt['message']
            if text in ('429', '503', '504'):
                self.send_error(int(text))
                return
            assert text in ('现代文学', '字' * 2000, 'blank')
            self.reply(' \n' if text == 'blank' else '先读《朝花夕拾》。')
            return
        assert set(prompt) == {'query', 'books', 'limit'}
        assert len(prompt['books']) > 100
        assert all(set(book) == {'id', 'title', 'author', 'category', 'description'}
                   for book in prompt['books'])
        query = prompt['query']
        if query == 'slow':
            slow_call.set()
            release_call.wait(15)
            return
        if query == 'unavailable':
            self.send_error(503)
            return
        ids = ['0', '2', '2', '1', '3']
        if query == 'none':
            ids = []
        elif query == 'unknown':
            ids = ['99999999']
        else:
            assert query in ('人工智能入门', 'malformed')
        content = 'not json' if query == 'malformed' else json.dumps({'book_ids': ids})
        self.reply(content)

    def reply(self, content):
        response = json.dumps({'choices': [{'message': {'content': content}}]}).encode()
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(response)))
        self.end_headers()
        self.wfile.write(response)


@contextmanager
def mock_provider():
    with ThreadingHTTPServer(('127.0.0.1', 0), Provider) as server:
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            yield f'http://127.0.0.1:{server.server_port}/v1/chat/completions'
        finally:
            server.shutdown()
            thread.join()


def verify_recommendations(request, check, login, admin, sql):
    reader = login('reader-b', 'new-password-test')
    path = '/api/v1/recommendations'
    export = '/api/v1/books/export/all'
    request(export, token=reader, expected=403)
    request(export, expected=401)
    request(path, 'POST', {'query': 'test'}, expected=401)
    for body in [{'query': '  '}, {'query': 'x', 'limit': 11}, {'query': 'x', 'limit': 0},
                 {'query': 'x', 'endpoint': 'invalid'}, {'query': '字' * 501}]:
        request(path, 'POST', body, reader, 422)

    values = ','.join(f"('Example {i}', 'Author')" for i in range(101))
    sql('INSERT INTO libracore_v1.books(title,author) VALUES ' + values)
    books = request(export, token=admin, expected=200)[1]['data']
    count = int(sql("SELECT COUNT(*) FROM libracore_v1.books WHERE status='active'"))
    check('one-click JSON includes all active books beyond page one',
          len(books) == count > 100 and all(book['status'] == 'active' for book in books))
    chat = '/api/v1/ai/chat'
    request(chat, 'POST', {'message': '现代文学'}, expected=401)
    for invalid in [{}, {'message': 42}, {'message': ' \t　'}, {'message': '字' * 2001},
                    {'message': '现代文学', 'history': []}]:
        request(chat, 'POST', invalid, reader, 422)
    for message in (' 现代文学　', '\n' + '字' * 2000 + ' '):
        assert request(chat, 'POST', {'message': message}, reader, 200)[1] == {
            'data': {'reply': '先读《朝花夕拾》。'}}
    check('single-turn chat accepts 1-2000 trimmed characters and returns data.reply',
          request(chat, 'POST', {'message': '504'}, reader, 504)[1]['code'] == 'AI_TIMEOUT')
    request(chat, 'POST', {'message': '429'}, reader, 429)
    for message in ('blank', '503'):
        problem = request(chat, 'POST', {'message': message}, reader, 503)[1]
        assert problem['code'] == 'AI_UNAVAILABLE' and problem['message'] == '小栖暂时无法回复，请稍后再试。'
    matches = request(path, 'POST', {'query': '人工智能入门', 'limit': 2}, reader, 200)[1]['data']
    by_id = {book['id']: book for book in books}
    check('AI receives catalog and query, IDs filtered, deduplicated and ranked',
          matches == [by_id['2'], by_id['1']])
    assert request(path, 'POST', {'query': 'none'}, reader, 200)[1]['data'] == []
    with ThreadPoolExecutor(max_workers=1) as executor:
        slow = executor.submit(request, path, 'POST', {'query': 'slow'}, reader, 504)
        try:
            assert slow_call.wait(5)
            request(chat, 'POST', {'message': '现代文学'}, reader, 429)
            busy = request(path, 'POST', {'query': 'none'}, admin, 503)[1]
            request('/api/v1/me', token=reader, expected=200)
            check('AI timeout and concurrency limit leave other endpoints responsive',
                  busy['code'] == 'AI_BUSY' and slow.result()[1]['code'] == 'AI_TIMEOUT')
        finally:
            release_call.set()
    for query in ['unavailable', 'malformed', 'unknown']:
        request(path, 'POST', {'query': query}, reader, 502)
    check('invalid model output and upstream failures do not affect ordinary endpoints',
          request('/api/v1/me', token=reader, expected=200)[1]['data']['role'] == 'reader')

    # This isolated catalog is no longer needed by other tests.
    sql("UPDATE libracore_v1.books SET description=REPEAT('x', 3000) WHERE title LIKE 'Example %'")
    too_large = request(path, 'POST', {'query': 'test'}, reader, 503)[1]
    check('oversized model prompt is rejected without truncating catalog',
          too_large['code'] == 'CATALOG_TOO_LARGE')
    sql("UPDATE libracore_v1.books SET status='archived'")
    check('empty catalog yields no suggestions without a provider call',
          request(path, 'POST', {'query': 'test'}, reader, 200)[1]['data'] == [])
