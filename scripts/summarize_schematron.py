#!/usr/bin/env python3
"""Résume un rapport SVRL, un fichier à la fois.

Sort en échec si une assertion de rôle FATAL a échoué. Les règles de rôle
CAUTION signalent des slots facultatifs absents (« MAY be present ») : elles
sont affichées en mode bavard mais ne font pas échouer la validation.

`--refuse=<règles>` inverse le verdict, pour le spécimen qu'on attend non
conforme : il n'est ✓ que si ce sont exactement ces règles-là qui l'ont refusé.
C'est ce qui prouve qu'une règle mord, ce qu'un spécimen conforme ne dit pas.

Le rapport est lu par un analyseur XML, et non par une expression régulière :
un faux négatif ici passerait pour une validation réussie, ce qui est le pire
verdict qu'un contrôle de conformité puisse rendre.

Appelé par scripts/validate_schematron.sh.
"""
import sys
from xml.etree import ElementTree

SVRL = '{http://purl.oclc.org/dsdl/svrl}'


def failedAssertions(report):
    root = ElementTree.parse(report).getroot()

    for failure in root.iter(f'{SVRL}failed-assert'):
        text = failure.find(f'{SVRL}text')

        yield {
            'role': failure.get('role', 'INCONNU'),
            'id': failure.get('id', '?'),
            'location': failure.get('location', ''),
            'text': ' '.join((text.text or '').split()) if text is not None else '',
        }


def conformanceVerdict(message, rule, fatal, remarks):
    if not fatal:
        suffix = f' ({len(remarks)} slot(s) facultatif(s) absent(s))' if remarks else ''
        print(f'  ✓ {message} / {rule}{suffix}')
        return 0

    print(f'  ✗ {message} / {rule} — {len(fatal)} règle(s) violée(s)')
    for e in fatal:
        print(f'      {e["id"]} : {e["text"]}')
        if e['location']:
            print(f'          en {e["location"]}')

    return 1


def refusalVerdict(message, rule, fatal, expected):
    """Verdict inversé, pour un spécimen qu'on attend non conforme.

    Il vaut ✓ si, et seulement si, ce sont exactement les règles nommées qui
    l'ont refusé : un spécimen qui passe ne démontre rien, et un spécimen refusé
    par une règle de plus démontre autre chose que ce qu'on voulait montrer.
    """
    obtained = {e['id'] for e in fatal}

    if obtained == expected:
        print(f'  ✓ {message} / {rule} — refusé par {", ".join(sorted(obtained))}, comme attendu')
        return 0

    print(f'  ✗ {message} / {rule} — refus attendu de {", ".join(sorted(expected))}')
    for identifier in sorted(expected - obtained):
        print(f'      {identifier} n\'a pas refusé le spécimen')
    for e in fatal:
        if e['id'] not in expected:
            print(f'      {e["id"]} a refusé en plus : {e["text"]}')

    return 1


def expectedRules(options):
    """`--refuse=R-EDM-ebMS-017,R-EDM-ebMS-037`, ou None hors validation négative.

    Une liste jointe par des virgules plutôt que des arguments qui suivent :
    l'option reste alors placée n'importe où, à côté de `--verbose`.
    """
    for option in options:
        if option.startswith('--refuse='):
            return set(option.removeprefix('--refuse=').split(','))

    return None


def main():
    report, message, rule = sys.argv[1:4]
    options = sys.argv[4:]
    verbose = '--verbose' in options
    expected = expectedRules(options)

    failures = list(failedAssertions(report))
    fatal = [e for e in failures if e['role'] == 'FATAL']
    remarks = [e for e in failures if e['role'] != 'FATAL']

    if expected is None:
        code = conformanceVerdict(message, rule, fatal, remarks)
    else:
        code = refusalVerdict(message, rule, fatal, expected)

    if verbose:
        for e in remarks:
            print(f'      [{e["role"]}] {e["id"]} : {e["text"]}')

    return code


if __name__ == '__main__':
    sys.exit(main())
