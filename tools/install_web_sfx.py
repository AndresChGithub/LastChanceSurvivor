"""Replace bundled original substitutes with selected CC0 effects (run with Godot closed)."""
import argparse
import io
from pathlib import Path
import zipfile
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
SOUNDS = ROOT / 'Assets' / 'Sounds'
PACKS = {
    'impact': ('https://kenney.nl/assets/impact-sounds',
               'https://kenney.nl/media/pages/assets/impact-sounds/87b4ddecda-1677589768/kenney_impact-sounds.zip',
               'kenney_impactsounds', {
                   'wood': 'impactWood_medium_000.ogg',
                   'stone': 'impactMining_000.ogg',
                   'fiber': 'footstep_grass_000.ogg',
                   'hit': 'impactSoft_heavy_000.ogg',
                   'hurt': 'impactSoft_heavy_002.ogg',
               }),
    'interface': ('https://kenney.nl/assets/interface-sounds',
                  'https://kenney.nl/media/pages/assets/interface-sounds/fa43c1dd4d-1677589452/kenney_interface-sounds.zip',
                  'kenney_interfacesounds', {
                      'click': 'click_001.ogg',
                      'craft': 'confirmation_001.ogg',
                      'error': 'error_001.ogg',
                  }),
    'digital': ('https://kenney.nl/assets/digital-audio',
                'https://kenney.nl/media/pages/assets/digital-audio/216eac4753-1677590265/kenney_digital-audio.zip',
                'kenney_digitalaudio', {
                    'kill': 'powerUp2.ogg',
                    'death': 'lowDown.ogg',
                }),
}


def download(url):
    req = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0'})
    with urllib.request.urlopen(req, timeout=25) as response:
        return response.read()


def valid_ogg(data):
    return data.startswith(b'OggS') and b'vorbis' in data[:4096]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--local', type=Path, help='Folder containing manually downloaded Kenney ZIPs (optional)')
    parser.add_argument('--eat-file', type=Path, help='Optional Apple Bite OGG downloaded from the cited OpenGameArt page')
    args = parser.parse_args()
    if not (ROOT / 'project.godot').is_file() or not SOUNDS.is_dir():
        raise SystemExit('Install the audio patch into your Godot project first.')
    results = {}
    for name, (page, url, mirror, files) in PACKS.items():
        archive = None
        try:
            data = (args.local / url.rsplit('/', 1)[-1]).read_bytes() if args.local else download(url)
            archive = zipfile.ZipFile(io.BytesIO(data))
        except Exception as e:
            print(f'{name}: ZIP unavailable ({e}); trying individual files' if not args.local else f'{name}: ZIP unavailable ({e})')
        for event, original in files.items():
            try:
                if archive:
                    member = next((p for p in archive.namelist() if p.rsplit('/', 1)[-1] == original and '__MACOSX' not in p), None)
                    if member is None:
                        raise ValueError('Sound not found in ZIP')
                    data = archive.read(member)
                elif not args.local:
                    data = download(f'https://cc0-sounds.exi.software/sounds/{mirror}/Audio/{original}')
                else:
                    raise ValueError('Local ZIP unavailable')
                if not valid_ogg(data):
                    raise ValueError('Not an Ogg Vorbis clip')
                (SOUNDS / f'{event}.ogg').write_bytes(data)
                results[event] = f'{original} — Kenney, CC0 1.0 — {page}'
                print(f'Installed {event}: {original}')
            except Exception as e:
                print(f'Kept existing {event}.ogg: {e}')
        if archive:
            archive.close()
    if args.eat_file:
        data = args.eat_file.read_bytes()
        if not valid_ogg(data):
            print('Kept eat.ogg: supplied file is not Ogg Vorbis')
        else:
            (SOUNDS / 'eat.ogg').write_bytes(data)
            results['eat'] = 'apple_bite.ogg — AntumDeluge (from Freesound 333825), CC0 — https://opengameart.org/content/apple-bite'
            print('Installed eat: apple_bite.ogg')
    # Keep prior provenance if a partial repeat import fails.
    credits = SOUNDS / 'CREDITS.txt'
    previous = {}
    if credits.exists():
        for line in credits.read_text(encoding='utf-8').splitlines():
            if ': ' in line:
                key, val = line.split(': ', 1)
                previous[key] = val
    events = [event for _, (_, _, _, files) in PACKS.items() for event in files] + ['eat']
    credits.write_text('Last Chance Survivor — installed sound effects\n' + '\n'.join(f'{event}: {results.get(event, previous.get(event, "Original synthesized fallback supplied with the audio patch"))}' for event in events) + '\n', encoding='utf-8')
    print(f'Updated {len(results)} of {len(events)} clips. The game can run with any remaining original substitutes. Reopen Godot to import the files and re-export.')


if __name__ == '__main__':
    main()
