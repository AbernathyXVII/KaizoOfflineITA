"""Extract public, static StartAB tracker catalogues without running site code."""
from __future__ import annotations

import json
import re
from pathlib import Path

root = Path(__file__).resolve().parents[3]
panel = (root / 'work/startab-TrackerPanel-4EQMbZlz.js').read_text(encoding='utf-8')
tables = (root / 'work/startab-pointsTable-CQkmdaHd.js').read_text(encoding='utf-8')


def js_literal(text: str):
    # These four published arrays contain only JSON-like objects, numbers,
    # null and quoted strings. Never eval executable website code.
    text = re.sub(r'([A-Za-z][A-Za-z0-9_]*):', r'"\1":', text)
    text = re.sub(r'(?<=:)\.(\d+)', r'0.\1', text)
    return json.loads(text)


def array(source: str, prefix: str, suffix: str):
    if source.count(prefix) != 1:
        raise ValueError(f'Cannot identify unique array: {prefix}')
    part = source.split(prefix, 1)[1].split(suffix, 1)[0]
    return js_literal('[' + part + ']')


mega = array(tables, 'const M2=[', '],TH={marts:M2}')
evolution = array(panel, 'const Tr=[', '],Er={items:Tr}')
bands = array(tables, 'TH={marts:M2},LH=[', '],NH=[')
events = array(tables, '],NH=[', '];function MH(')
assert [len(x['items']) for x in mega] == [6, 24, 22, 21, 8]
assert len(evolution) >= 15 and len(bands) == 5 and len(events) == 27
data = {
    'sourceMegaAndPoints': 'https://core.startab.it/assets/pointsTable-CQkmdaHd.js',
    'sourceEvolutions': 'https://core.startab.it/assets/TrackerPanel-4EQMbZlz.js',
    'observed': '2026-12-05',
    'mega': mega,
    'evolution': evolution,
    'bands': bands,
    'events': events,
}
output = root / 'work/kaizo-ironmon-launcher/TrackerExtrasData.json'
output.write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
print(f'Extracted {sum(len(x["items"]) for x in mega)} Mega entries, '
      f'{len(evolution)} evolution items and {len(events)} scoring events: {output}')
