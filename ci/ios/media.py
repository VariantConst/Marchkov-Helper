"""Update only the selected iOS product page. Never change its review state."""
from collections import Counter
from pathlib import Path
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
    if os.environ['ACTION'] != 'inspect':
        raise RuntimeError('Missing verified media manifest')
