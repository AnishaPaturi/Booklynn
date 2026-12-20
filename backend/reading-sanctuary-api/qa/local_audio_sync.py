"""Local two-client acceptance test. Requires requests, FFmpeg and an isolated API on port 18167."""
import hashlib
import json
import pathlib
import secrets
import subprocess
import sys
import tempfile
import uuid

import requests

base = 'http://127.0.0.1:18167/api/v1'

def req(client, method, path, **kw):
    r = client.request(method, base + path, timeout=600, allow_redirects=False, **kw)
    print(method, path.split('/')[1], r.status_code, flush=True)
    r.raise_for_status()
    return r


def main():
    if not __debug__:
        raise RuntimeError('Assertions required')
    auth = dict(email='bltest' + secrets.token_hex(9) + '@example.invalid', password=secrets.token_urlsafe(24) + 'T4!')
    a, b = (requests.Session(), requests.Session())
    a.trust_env = b.trust_env = False
    audio = pathlib.Path(sys.argv[1])
    cover = pathlib.Path(sys.argv[2])
    size = audio.stat().st_size
    uid = req(a, 'POST', '/users/register', json={**auth, 'displayName': 'Temporary Booklynn QA'}).json()['id']

    def login(s):
        v = req(s, 'POST', '/auth/login', json=auth).json()
        assert v['userId'] == uid
        s.headers['Authorization'] = 'Bearer ' + v['accessToken']

    def sync():
        sid = req(a, 'POST', '/shelves', json=dict(name='QA cabinet')).json()['id']
        assert sid in [x['id'] for x in req(b, 'GET', '/shelves').json()]
        path = '/shelves-studio/figurines'
        rig = {'joints': {'Left elbow': 35}, 'hairColor': 4279308561}
        body = dict(shelfId=sid, characterName='Key keeper', bookTitle='The Brass Key', tierIndex=1, positionX=0.2, scale=1.0, rotationDeg=25, pose='DANGLING_LEGS', rigConfigJson=json.dumps(rig))
        fid = req(a, 'POST', path, json=body).json()['id']

        def read(c):
            return next((x for x in req(c, 'GET', path).json() if x['id'] == fid))
        x = read(b)
        assert x['shelf_id'] == sid and json.loads(x['rig_config_json']) == rig
        req(b, 'PUT', path + '/' + fid, json={**body, 'expectedVersion': 1, 'positionX': -0.35, 'characterName': 'Guardian'})
        stale = a.put(base + path + '/' + fid, json={**body, 'expectedVersion': 1}, timeout=15)
        assert stale.status_code == 409
        x = read(a)
        assert float(x['position_x']) == -0.35 and x['current_version'] == 2 and (x['character_name'] == 'Guardian')
        print('two-session round trip passed')

    def upload():
        path = '/books/upload-chunks'
        session = req(a, 'POST', path, json=dict(fileName=audio.name, size=size, requestId=str(uuid.uuid4()))).json()
        path += '/' + session['uploadId']
        count = 0
        sha = hashlib.sha256()
        with audio.open('rb') as src:
            while (block := src.read(session['chunkBytes'])):
                offset = src.tell() - len(block)
                req(a, 'POST', path, data={'offset': offset}, files={'file': ('part', block)})
                sha.update(block)
                count += 1
                if count == 2:
                    login(a)
                    assert req(a, 'GET', path).json()['receivedBytes'] == src.tell()
        print('bytes and chunks', size, count, flush=True)
        result = req(a, 'POST', path + '/finish').json()
        saved = req(a, 'POST', '/books/confirm', json=dict(uploadId=result['uploadId'], title='The Brass Key', author='Booklynn QA')).json()
        path = '/books/' + saved['id']
        file = path + '/files/' + req(b, 'GET', path + '/files').json()[0]['id']
        with audio.open('rb') as src:
            for start in [512, size // 2, size - 1500]:
                src.seek(start)
                part = req(b, 'GET', file, headers={'Range': f'bytes={start}-{start + 1023}'})
                assert part.status_code == 206 and part.content == src.read(1024)
                assert part.headers['Content-Type'].startswith('audio/mp4')
        with tempfile.TemporaryDirectory() as folder:
            local = pathlib.Path(folder) / 'received.m4b'
            with req(b, 'GET', file, stream=True) as download, local.open('wb') as dest:
                for block in download.iter_content(1024 * 1024):
                    dest.write(block)
            with local.open('rb') as check:
                assert hashlib.file_digest(check, 'sha256').digest() == sha.digest()
            subprocess.run(['ffmpeg', '-xerror', '-loglevel', 'error', '-i', str(local), '-t', '8', '-map', '0:a', '-f', 'null', '-'], check=True)
        print('ranges, download hash and decoding passed')
        assert req(b, 'GET', path + '/cover').content == cover.read_bytes()
        print('cover matched')
        delta = req(b, 'GET', '/sync/pull', params={'deviceId': devices[1], 'cursor': 0}).json()
        change = next((x for x in delta['changes'] if x['entityId'] == saved['id']))
        payload = json.loads(change['payload'])
        assert payload['id'] == saved['id'] and isinstance(payload['createdAt'], str)
        print('sync JSON and timestamp passed')
    try:
        login(a)
        login(b)
        devices = [req(client, 'POST', '/sync/devices', json=dict(deviceName=name, platform='WEB')).json()['id'] for client, name in [(a, 'QA-A'), (b, 'QA-B')]]
        assert devices[0] != devices[1]
        sync()
        upload()
    finally:
        if 'Authorization' not in a.headers:
            login(a)
        if req(a, 'GET', '/users/me').json()['id'] == uid:
            req(a, 'DELETE', '/users/me')


if __name__ == "__main__":
    main()
