"""Real authenticated multipart upload and SQL persistence checks, called by integration.py."""
import json
import struct
import zlib
from pathlib import Path
from urllib.request import Request, urlopen
from urllib.error import HTTPError


def verify_covers(port, admin, reader, request, check, contract, *unused):
    base = f'http://127.0.0.1:{port}'
    def upload(image, token=admin, field='file', copies=1, expected=201):
        boundary = 'LibraCoverBoundary'
        part = (f'--{boundary}\r\nContent-Disposition: form-data; name="{field}"; filename="../../spoof.txt"\r\n'
                'Content-Type: application/octet-stream\r\n\r\n').encode() + image + b'\r\n'
        body = part * copies + f'--{boundary}--\r\n'.encode()
        headers = {'Content-Type': 'multipart/form-data; boundary=' + boundary}
        if token: headers['Authorization'] = 'Bearer ' + token
        req = Request(base + '/api/v1/uploads/images', data=body, headers=headers)
        try: response = urlopen(req, timeout=20)
        except HTTPError as e: response = e
        if expected == 413:
            assert response.status == 413
            return {}
        result = json.load(response)
        assert response.status == expected, result
        contract.validate('/api/v1/uploads/images', 'POST', response.status, result)
        return result
    def chunk(kind, data):
        return struct.pack('!I', len(data)) + kind + data + struct.pack('!I', zlib.crc32(kind+data))
    png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('!2I5B', 1, 1, 8, 2, 0, 0, 0)) + chunk(b'IDAT', zlib.compress(b'\x00\x10\x20\x30')) + chunk(b'IEND', b'')
    jpg = (Path(__file__).parent / 'fixtures/cover.jpg').read_bytes()
    upload(png, token=None, expected=401)
    upload(png, token=reader, expected=403)
    check('cover upload requires active administrator authentication', True)
    upload(b'<svg></svg>', expected=415)
    upload(png[:20], expected=422)
    upload(jpg[:30], expected=422)
    upload(png, field='other', expected=400)
    upload(png, copies=2, expected=400)
    upload(b'x' * (1024*1024 + 1), expected=413)
    check('cover rejects fake/truncated images, wrong fields, multiple files and existing body-limit overflow', True)
    urls = []
    for image, extension in [(png, '.png'), (jpg, '.jpg')]:
        url = upload(image)['data']['cover_url']
        assert url.startswith(base+'/media/covers/') and url.endswith(extension)
        with urlopen(url) as response:
            assert response.read() == image
            assert response.headers['X-Content-Type-Options'] == 'nosniff'
            assert response.headers.get_content_type() == ('image/png' if extension=='.png' else 'image/jpeg')
        urls.append(url)
    assert upload(png)['data']['cover_url'] not in urls
    check('PNG and JPEG anonymously retrievable with correct MIME, original bytes and unique server filenames', True)
    old = request('/api/v1/books', expected=200)[1]['data']
    check('migrated existing books return null cover_url', all(b['cover_url'] is None for b in old))
    book = request('/api/v1/books', 'POST', {'isbn':'COVER-01','title':'Cover check','author':'Test','cover_url':urls[0]}, admin, 201)[1]['data']
    path = '/api/v1/books/'+book['id']
    assert request(path, expected=200)[1]['data']['cover_url'] == urls[0]
    assert any(b['cover_url']==urls[0] for b in request('/api/v1/books', expected=200)[1]['data'])
    # 编辑允许更换封面；伪造地址仍然拒绝。
    assert request(path, 'PATCH', {'cover_url':urls[1]}, admin, 200)[1]['data']['cover_url'] == urls[1]
    request(path, 'PATCH', {'cover_url':'https://elsewhere.invalid/x.png'}, admin, 422)
    request(path, 'PATCH', {'cover_url':base+'/media/covers/'+'0'*32+'.png'}, admin, 422)
    request('/api/v1/books', 'POST', {'title':'X','author':'Test','cover_url':'https://elsewhere.invalid/x.png'}, admin, 422)
    request('/api/v1/books', 'POST', {'title':'X','author':'Test','cover_url':base+'/media/covers/'+'0'*32+'.png'}, admin, 422)
    check('cover URL saved to SQL and returned by list/detail; forged URLs rejected, replacement allowed', True)
    request(path, 'DELETE', token=admin, expected=204)
    book = request('/api/v1/books', 'POST', {'isbn':'COVER-02','title':'No cover','author':'Test'}, admin, 201)[1]['data']
    check('book creation without upload remains compatible', book['cover_url'] is None)
    request('/api/v1/books/'+book['id'], 'DELETE', token=admin, expected=204)
    request('/media/covers/not-a-cover.png', expected=404)
    request('/media/covers/'+'0'*32+'.jpg', expected=404)
    check('missing and invalid media names use standard 404 errors', True)
