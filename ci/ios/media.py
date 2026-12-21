"""Update only the selected iOS product page. Never change its review state."""
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
from pathlib import Path
import time
from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener
import os
import store

VERSION, NUMBER = Path('pubspec.yaml').read_text().split('\nversion: ', 1)[1].splitlines()[0].split('+')
SCREENS = 'APP_SCREENSHOT'
PREVIEW = 'APP_PREVIEW'
CATEGORY = 'APP_SCREENSHOTS_AND_PREVIEWS'


def target():
    if store.app_info() != 'zh-Hans':
        raise RuntimeError('Unexpected primary locale')
    version = store.version_info(VERSION)
    build = store.build_info(VERSION, NUMBER)
    if not version or not build:
        raise RuntimeError('This version or build does not exist')
    selected = store.api('appStoreVersions/' + version['id'] + '/relationships/build')
    if selected != store.ref('builds', build['id']):
        raise RuntimeError('Selected build does not match')
    loc, = store.api('appStoreVersions/' + version['id'] + '/appStoreVersionLocalizations')
    if loc['attributes']['locale'] != 'zh-Hans':
        raise RuntimeError('Unexpected localization')
    state = version['attributes']['appStoreState']
    print('Version', VERSION, NUMBER, state, version['attributes']['releaseType'])
    return loc['id'], state


def placements(loc):
    rows = store.api('appStoreVersionLocalizations/' + loc + '/placements',
                     **{'filter[placementType]': SCREENS + ',' + PREVIEW,
                        'sort': 'placementGroupPosition', 'include': 'image,video', 'limit': 200})
    if len(rows) >= 200:
        raise RuntimeError('Refuse to change a partial placement list')
    return rows


GROUPS = {
    'duo': 'IPHONE_DUO_PROFILE',
    'iphone': 'IPHONE_DYNAMIC_ISLAND_LARGE_PROFILE',
    'ipad': 'IPAD_13_PROFILE',
}
EDITABLE = {'PREPARE_FOR_SUBMISSION', 'READY_FOR_REVIEW',
            'DEVELOPER_REJECTED'}
READY = {'ACTIVE', 'PARENT_PREPARE_FOR_SUBMISSION', 'PARENT_READY_FOR_REVIEW',
         'PARENT_WAITING_FOR_REVIEW'}
PLACEMENTS = 'appAssetLibraryPlacements'


class Direct(HTTPRedirectHandler):
    def redirect_request(self, *args):
        return None


def linked(row):
    name = 'image' if row['attributes']['placementType'] == SCREENS else 'video'
    return row['relationships'][name]['data']['id']


def group_rows(rows, group):
    return [r for r in rows if r['attributes']['placementGroup'] == group]


def previous():
    prior = store.version_info('3.2.0')
    loc, = store.api('appStoreVersions/' + prior['id'] + '/appStoreVersionLocalizations')
    return {(r['attributes']['placementGroup'], linked(r))
            for r in placements(loc['id']) if r['attributes']['placementType'] == SCREENS}


def filename(file, data):
    return f"MH-{VERSION}-{file.parent.name}-{file.stem}-{sha256(data).hexdigest()[:16]}{file.suffix}"


def reserve(library, catalog, file):
    data = file.read_bytes()
    name = filename(file, data)
    video = file.suffix == '.mp4'
    kind = 'appAssetLibraryVideos' if video else 'appAssetLibraryImages'
    for row in catalog:
        a = row['attributes']
        if (row['type'] == kind and a.get('referenceName') == name and
                a.get('fileSize') == len(data) and a.get('fileName') == name and
                a['state'] not in ('FAILED', 'ARCHIVED', 'AWAITING_UPLOAD', 'REJECTED')):
            return store.ref(kind, row['id'])
    attrs = {'fileName': name, 'referenceName': name, 'fileSize': len(data), 'category': CATEGORY}
    if video:
        attrs['previewFrameTimeCode'] = '00:00:03:00'
    item = store.write(kind, attrs=attrs, assetLibrary=store.ref('appAssetLibraries', library))
    sent = 0
    for op in sorted(item['attributes']['uploadOperations'], key=lambda op: op['offset']):
        if (urlsplit(op['url']).scheme != 'https' or op['method'] != 'PUT' or
                op['offset'] != sent or op['length'] <= 0):
            raise RuntimeError('Invalid asset upload operation')
        chunk = data[sent:sent + op['length']]
        if len(chunk) != op['length']:
            raise RuntimeError('Invalid byte range')
        req = Request(op['url'], data=chunk, method='PUT',
                      headers={h['name']: h['value'] for h in op['requestHeaders']})
        # Signed upload requests must never contain the App Store Connect bearer token.
        for attempt in range(3):
            try:
                with build_opener(Direct).open(req, timeout=100) as response:
                    response.read()
                break
            except OSError as error:
                if attempt == 2:
                    raise RuntimeError(f"Media upload failed ({getattr(error, 'code', 'IO')})") from None
                time.sleep(2 ** attempt)
        sent += len(chunk)
    if sent != len(data):
        raise RuntimeError('Upload did not cover the file')
    store.write(kind, item['id'], attrs={'uploaded': True})
    print('Uploaded', file.parent.name, file.name)
    return store.ref(kind, item['id'])


def ready(asset):
    for _ in range(120):
        a = store.api(asset['type'] + '/' + asset['id'])['attributes']
        if a['state'] in ('COMPLETE', 'PREPARE_FOR_SUBMISSION', 'READY_FOR_REVIEW',
                          'WAITING_FOR_REVIEW', 'ACCEPTED', 'APPROVED'):
            return
        if a['state'] not in ('UPLOAD_COMPLETE', 'AWAITING_UPLOAD'):
            raise RuntimeError(f"Media processing {a['state']}: {[e.get('code') for e in a.get('stateDetails') or []]}")
        time.sleep(7)
    raise RuntimeError('Asset still processing. Inspect before retrying.')


def wait_group(loc, group, expected, ordered=False):
    for _ in range(18):
        rows = group_rows(placements(loc), group)
        if any(r['attributes']['state'] == 'FAILED' for r in rows):
            raise RuntimeError('Failed placement in ' + group)
        ids = [linked(r) for r in rows]
        if ((ids == expected if ordered else Counter(ids) == Counter(expected))
                and all(r['attributes']['state'] in READY for r in rows)):
            return rows
        time.sleep(3)
    raise RuntimeError(f"Unexpected placements {group}: {Counter(r['attributes']['state'] for r in rows)}")


def apply(loc, group, assets, inherited):
    dest = store.ref('appStoreVersionLocalizations', loc)
    expected = [a['id'] for a in assets]
    rows = group_rows(placements(loc), group)
    existing = [linked(r) for r in rows]
    old = [r for r in rows if linked(r) not in expected]
    if len(set(existing)) != len(rows) or any(
            (group, linked(r)) not in inherited or r['attributes']['placementType'] != SCREENS
            for r in old):
        raise RuntimeError('Unexpected media. Refusing to replace unrecognized placements.')
    if len(old) + sum(a['type'] == 'appAssetLibraryImages' for a in assets) > 10:
        raise RuntimeError('Not enough room to place the new screenshots safely')
    for asset in assets:
        if asset['id'] in existing:
            continue
        video = asset['type'] == 'appAssetLibraryVideos'
        print('Placing', group, 'video' if video else 'image')
        store.write(PLACEMENTS, attrs={'placementType': PREVIEW if video else SCREENS,
                                      'placementGroup': group},
                    appStoreVersionLocalization=dest, **{'video' if video else 'image': asset})
    # Only detach screenshots inherited from 3.2.0 after every replacement is usable.
    wait_group(loc, group, expected + [linked(r) for r in old])
    if old:
        if store.version_info(VERSION)['attributes']['appStoreState'] not in EDITABLE:
            raise RuntimeError('Version locked during media update')
        for row in old:
            store.api(PLACEMENTS + '/' + row['id'], 'DELETE')
        print('Removed inherited placements', group, len(old))
    rows = wait_group(loc, group, expected)
    if [linked(r) for r in rows] != expected:
        refs = {linked(r): store.ref(PLACEMENTS, r['id']) for r in rows}
        store.write('appAssetLibraryPlacementOrderingRequests', attrs={'placementGroup': group},
                    orderedPlacements=[refs[i] for i in expected], appStoreVersionLocalization=dest)
        wait_group(loc, group, expected, ordered=True)
    print('Verified order', group, len(expected))


def manifest():
    if (VERSION, NUMBER) != ('3.3.0', '8'):
        raise RuntimeError('Media not approved for this build')
    files = {}
    for device, group in GROUPS.items():
        root = Path(__file__).parent / 'media' / VERSION / device
        screens = sorted(root.glob('*.png'))
        previews = sorted(root.glob('*.mp4'))
        if len(screens) != (7 if device == 'duo' else 4) or len(previews) != int(device == 'duo'):
            raise RuntimeError('Unexpected media count')
        files[group] = previews + screens
    return files


def verify_live(rows):
    """Read only the assets actually placed on this version, in display order."""
    files = manifest()
    if len(rows) != sum(map(len, files.values())):
        raise RuntimeError('Unexpected number of placements')
    for group, paths in files.items():
        current = group_rows(rows, group)
        if len(current) != len(paths):
            raise RuntimeError('Unexpected media count for ' + group)
        for file, row in zip(paths, current):
            kind = 'appAssetLibraryVideos' if file.suffix == '.mp4' else 'appAssetLibraryImages'
            attrs = store.api(kind + '/' + linked(row))['attributes']
            data = file.read_bytes()
            if (attrs.get('fileName') != filename(file, data) or attrs.get('fileSize') != len(data)
                    or row['attributes']['state'] in ('FAILED', 'ASSET_PROCESSING')):
                raise RuntimeError('Asset mismatch in ' + group + ' at ' + file.name)
        print('Verified live files and order', group, len(paths))


def prepare(loc, library):
    files = manifest()
    inherited = previous()
    print('Checked previous version', len(inherited), 'screenshots')
    current = placements(loc)
    print('Checked inherited screenshots', sum(
        (r['attributes']['placementGroup'], linked(r)) in inherited for r in current))
    catalog = []
    for plural in ('images', 'videos'):
        catalog.extend(store.api(f'appAssetLibraries/{library}/{plural}',
                                 **{'filter[category]': CATEGORY, 'limit': 200}))
    with ThreadPoolExecutor(max_workers=3) as pool:
        prepared = {g: list(pool.map(lambda f: reserve(library, catalog, f), paths))
                    for g, paths in files.items()}
        for group, assets in prepared.items():
            list(pool.map(ready, assets))
            print('Ready assets', group, len(assets))
    return prepared, inherited


def publish(loc, prepared, inherited):
    for group, assets in prepared.items():
        apply(loc, group, assets, inherited)
    if previous() != inherited:
        raise RuntimeError('Previous version changed during update')
    print('Verified previous version unchanged')



def main():
    loc, state = target()
    library = store.api('apps/' + store.APP + '/assetLibrary')['id']
    rows = placements(loc)
    print('Placements', Counter((p['attributes']['placementGroup'], p['attributes']['placementType'],
                                 p['attributes']['state']) for p in rows))
    if rows:
        print('Relationship types', list(rows[0].get('relationships', {})))
    refs = store.api('appAssetLibraryRefData', **{'filter[features]': 'APP_STORE_VERSIONS'})
    for entry in refs:
        for group in entry['attributes']['placementProfileGroups']:
            if group['platform'] in ('IPHONE_APP_STORE', 'IPAD_APP_STORE'):
                print('Display', group['displayClassId'], group['placementProfileGroupId'])
        for display in entry['attributes'].get('displayClasses', []):
            if display['displayClassId'] in ('IPHONE_DUO', 'IPHONE_DYNAMIC_ISLAND_MEDIUM_DISPLAY', 'IPAD_13_DISPLAY'):
                print('Size', display['displayClassId'], display.get('screenDimensions'))
    action = os.environ['ACTION']
    if action == 'inspect' and (VERSION, NUMBER) == ('3.3.0', '8') and len(rows) == 16:
        verify_live(rows)
    elif action == 'prepare':
        prepare(loc, library)
    elif action == 'publish':
        if state not in EDITABLE:
            raise RuntimeError('Version no longer editable')
        publish(loc, *prepare(loc, library))
        target()
        print('Placements', Counter((p['attributes']['placementGroup'], p['attributes']['placementType'],
                                     p['attributes']['state']) for p in placements(loc)))
