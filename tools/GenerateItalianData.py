"""Nomi e descrizioni italiane ufficiali per il tracker in italiano, dai CSV di PokeAPI.

Uso: python tools/GenerateItalianData.py CARTELLA_CSV TrackerItalianData.ps1
La cartella deve contenere i CSV di https://github.com/PokeAPI/pokeapi/tree/master/data/v2/csv:
moves, move_names, move_flavor_text, abilities, ability_names, ability_flavor_text,
items, item_names, natures, nature_names, types, type_names.
Le chiavi sono i nomi inglesi senza spazi né simboli, in maiuscolo, come nella ROM di Poly.
Per ogni descrizione si prende il testo italiano del gioco più recente che ce l'ha.
"""

import csv
import re
import sys
from pathlib import Path

IT, EN = '8', '9'
# Nomi della ROM (pokeemerald-expansion) diversi da quelli di PokeAPI.
ALIASES = {
    'move': {'VISEGRIP': 'VICEGRIP'},
    'ability': {
        'ASONEICERIDER': 'ASONEGLASTRIER', 'ASONESHADOWRIDER': 'ASONESPECTRIER',
        'EMBODYASPECTTEAL': 'EMBODYASPECTTEALMASK', 'EMBODYASPECTHEARTHFLAME': 'EMBODYASPECTHEARTHFLAMEMASK',
        'EMBODYASPECTWELLSPRING': 'EMBODYASPECTWELLSPRINGMASK', 'EMBODYASPECTCORNERSTONE': 'EMBODYASPECTCORNERSTONEMASK',
        'TERAFROMZERO': 'TERAFORMZERO',
    },
}
# Ordine delle nature nel gioco (lo stesso dell'array $natures dell'overlay).
NATURES = ['hardy', 'lonely', 'brave', 'adamant', 'naughty', 'bold', 'docile', 'relaxed', 'impish', 'lax', 'timid', 'hasty',
           'serious', 'jolly', 'naive', 'modest', 'mild', 'quiet', 'bashful', 'rash', 'calm', 'gentle', 'sassy', 'careful', 'quirky']


def rows(folder, name):
    with open(folder / f'{name}.csv', encoding='utf-8') as handle:
        return list(csv.DictReader(handle))


def key(text):
    return re.sub('[^A-Z0-9]', '', text.upper())


def clean(text):
    return ' '.join(text.replace('­', '').replace('\f', ' ').split())


def quoted(text):
    # PowerShell chiude le stringhe anche con gli apostrofi tipografici (’ in «d’Ancora»): vanno raddoppiati tutti.
    for mark in "'\u2018\u2019\u201a\u201b":
        text = text.replace(mark, mark * 2)
    return "'" + text + "'"


def collect(folder, table, idcol, flavor=True):
    """Chiave inglese -> (nome italiano, descrizione italiana)."""
    identifiers = {r['id']: r['identifier'] for r in rows(folder, table)}
    names = {}
    for r in rows(folder, idcol[:-3] + '_names'):
        names.setdefault(r[idcol], {})[r['local_language_id']] = r['name']
    texts = {}
    if flavor:
        for r in rows(folder, idcol[:-3] + '_flavor_text'):
            if r['language_id'] == IT:
                group = int(r['version_group_id'])
                if r[idcol] not in texts or group > texts[r[idcol]][0]:
                    texts[r[idcol]] = (group, clean(r['flavor_text']))
    result = {}
    for ident_id, identifier in identifiers.items():
        italian = names.get(ident_id, {}).get(IT)
        if not italian:
            continue
        entry = (italian, texts.get(ident_id, (0, ''))[1])
        for k in (key(identifier), key(names.get(ident_id, {}).get(EN, ''))):
            if k:
                result.setdefault(k, entry)
    return result


def hashtable(lines, variable, mapping):
    lines.append(f'$global:{variable} = @{{')
    for k in sorted(mapping):
        lines.append(f'    {quoted(k)} = {quoted(mapping[k])}')
    lines.append('}')


def main():
    folder, output = Path(sys.argv[1]), Path(sys.argv[2])
    moves = collect(folder, 'moves', 'move_id')
    abilities = collect(folder, 'abilities', 'ability_id')
    items = collect(folder, 'items', 'item_id', flavor=False)
    # Le variabili sono globali: il tracker le usa anche dentro le closure dei pannelli.
    for kind, table in (('move', moves), ('ability', abilities)):
        for rom_key, api_key in ALIASES[kind].items():
            if api_key in table:
                table[rom_key] = table[api_key]
    natures = {r['id']: r['identifier'] for r in rows(folder, 'natures')}
    nature_it = {natures[r['nature_id']]: r['name'] for r in rows(folder, 'nature_names') if r['local_language_id'] == IT}
    types = {r['id']: r['identifier'] for r in rows(folder, 'types')}
    type_it = {types[r['type_id']].capitalize(): r['name'] for r in rows(folder, 'type_names') if r['local_language_id'] == IT}
    if len(moves) < 900 or len(abilities) < 300 or len(nature_it) != 25 or len(type_it) < 18:
        raise SystemExit('Dati italiani incompleti')

    lines = ['# Nomi e descrizioni italiane ufficiali (PokeAPI) per il tracker in italiano.',
             '# Generato da tools/GenerateItalianData.py: non modificare a mano.',
             '# Chiave = nome inglese della ROM in maiuscolo, senza spazi né simboli.']
    hashtable(lines, 'italianMoveNames', {k: v[0] for k, v in moves.items()})
    hashtable(lines, 'italianMoveDescriptions', {k: v[1] for k, v in moves.items() if v[1]})
    hashtable(lines, 'italianAbilityNames', {k: v[0] for k, v in abilities.items()})
    hashtable(lines, 'italianAbilityDescriptions', {k: v[1] for k, v in abilities.items() if v[1]})
    hashtable(lines, 'italianItemNames', {k: v[0] for k, v in items.items()})
    hashtable(lines, 'italianTypeNames', type_it)
    lines.append('$global:italianNatureNames = @(' + ', '.join(quoted(nature_it[n]) for n in NATURES) + ')')
    output.write_bytes(('\r\n'.join(lines) + '\r\n').encode('utf-8-sig'))


if __name__ == '__main__':
    main()
