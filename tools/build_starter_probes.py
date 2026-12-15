"""Build three standalone, read-only mGBA starter probes."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
SOURCE = Path(__file__).resolve().parent / 'starter_probe_template.lua'


def main():
    template = SOURCE.read_text(encoding='ascii')
    for label in ('Camera', 'Laboratorio', 'Scelta'):
        text = template.replace('@@SCENE@@', label)
        for directory in (ROOT / 'outputs', ROOT / 'work/kaizo-ironmon-launcher'):
            target = directory / ('mGBA-Starter-Probe-' + label + '.lua')
            with target.open('x', encoding='ascii', newline='\n') as out:
                out.write(text)
            print(target)


if __name__ == '__main__':
    main()
