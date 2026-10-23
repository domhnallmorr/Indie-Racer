"""Rebuild plain colour textures for the roster's explicitly marked placeholders."""
import json
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]


def main():
    roster = json.loads((ROOT / 'content/rosters/irl_2001/manifest.json').read_text(encoding='utf-8'))
    for entry in roster['entries']:
        if not entry.get('livery_placeholder', False):
            continue
        path = ROOT / entry['livery'].removeprefix('res://')
        Image.new('RGB', (64, 64), entry['colour']).save(path)
        print('Placeholder:', entry['driver_name'], path.name)


if __name__ == '__main__':
    main()
