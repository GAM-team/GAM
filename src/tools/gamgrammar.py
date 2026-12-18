#!/usr/bin/env python3
"""Read src/GamCommands.txt and produce a machine-readable grammar, or check the file for mistakes.

GamCommands.txt is the single list of every GAM command and of every <Placeholder> used in them.
This tool turns it into data so that other programs (a graphical front end, tab completion, a
documentation generator) can use the same list instead of keeping their own copy, and it can
check the file for the mistakes that make the list hard to use.

Usage:
    python gamgrammar.py json  [GamCommands.txt] [output.json]   write the grammar as JSON
    python gamgrammar.py check [GamCommands.txt]                 report problems; exit 1 if there
                                                                 are problems not in the baseline
    python gamgrammar.py check --update-baseline                 accept the current problems

What is read (same rules as mkGamRef.py):
    <Name> ::= ...      starts a definition; indented lines below it continue it
    gam ...             starts a command; indented lines below it continue it
    # Title             starts a section
    A blank line, or the start of the next entry, ends an entry. All other lines are prose.

Checks (the baseline file tools/gamgrammar-baseline.txt lists problems that already existed when
the check was added, so that only NEW problems fail):
    undefined   a <Placeholder> is used but never defined
    unbalanced  [] () or <> are not balanced inside one entry
    duplicate   a <Placeholder> is defined twice with different text
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_INPUT = os.path.join(HERE, '..', 'GamCommands.txt')
BASELINE = os.path.join(HERE, 'gamgrammar-baseline.txt')

DEFINITION_START = re.compile(r'^<([A-Za-z0-9_]+)>\s*::=\s*(.*)$')
COMMAND_START = re.compile(r'^gam(\s.*)?$')
SECTION_START = re.compile(r'^# (.+?)\s*$')
PLACEHOLDER = re.compile(r'<([A-Za-z0-9_]+)>')


def read_entries(path):
    """Return (definitions, commands). Each entry keeps its line number and its text lines."""
    with open(path, encoding='utf-8') as handle:
        lines = handle.read().splitlines()
    definitions = []   # {'name', 'line', 'section', 'text'}
    commands = []      # {'line', 'section', 'text'}
    section = ''
    current = None     # the entry that continuation lines are added to
    for number, raw in enumerate(lines, start=1):
        line = raw.rstrip()
        if not line.strip():
            current = None                       # a blank line ends the entry
            continue
        match = SECTION_START.match(line)
        if match:
            section = match.group(1)
            current = None
            continue
        match = DEFINITION_START.match(line)
        if match:
            current = {'name': match.group(1), 'line': number, 'section': section, 'text': [match.group(2).strip()]}
            definitions.append(current)
            continue
        if COMMAND_START.match(line):
            current = {'line': number, 'section': section, 'text': [line.strip()]}
            commands.append(current)
            continue
        if current is not None and raw[:1] in (' ', '\t'):
            current['text'].append(line.strip())  # an indented line continues the entry
        else:
            current = None                        # prose
    return definitions, commands


def joined(entry):
    """The entry as one line, pieces separated by one space."""
    return ' '.join(part for part in entry['text'] if part)


def command_head(text):
    """The words of a command before its first optional [..] or group (..) part.
    An optional entity such as [<UserTypeEntity>] is kept because it is part of how the command starts."""
    head = []
    for token in text.split():
        if token.startswith('(') or (token.startswith('[') and not re.fullmatch(r'\[<[A-Za-z0-9_]+>\]', token)):
            break
        head.append(token)
    return ' '.join(head)


def build_grammar(path):
    """The grammar as plain data (lists and dictionaries) ready for json.dump."""
    definitions, commands = read_entries(path)
    grammar = {'source': 'GamCommands.txt', 'definitions': {}, 'commands': []}
    for entry in definitions:
        text = joined(entry)
        # A repeated definition keeps the first one; the check reports differences.
        grammar['definitions'].setdefault(entry['name'], {
            'text': text, 'section': entry['section'], 'line': entry['line'],
            'references': sorted(set(PLACEHOLDER.findall(text)))})
    for index, entry in enumerate(commands):
        text = joined(entry)
        grammar['commands'].append({
            'id': index, 'section': entry['section'], 'line': entry['line'],
            'head': command_head(text), 'usage': text,
            'references': sorted(set(PLACEHOLDER.findall(text)))})
    return grammar


def find_problems(path):
    """The sorted list of problem lines, one per problem, in a stable text form."""
    definitions, commands = read_entries(path)
    defined = {}
    problems = set()
    for entry in definitions:
        text = joined(entry)
        if entry['name'] in defined and defined[entry['name']] != text:
            problems.add(f'duplicate <{entry["name"]}> is defined twice with different text')
        defined.setdefault(entry['name'], text)
    for kind, entries in (('definition', definitions), ('command', commands)):
        for entry in entries:
            text = joined(entry)
            label = f'<{entry["name"]}>' if kind == 'definition' else command_head(text)
            if text.count('[') != text.count(']') or text.count('(') != text.count(')') \
                    or text.count('<') != text.count('>'):
                problems.add(f'unbalanced {kind} {label}')
            for name in PLACEHOLDER.findall(text):
                if name not in defined:
                    problems.add(f'undefined <{name}>')
    return sorted(problems)


def read_baseline():
    if not os.path.exists(BASELINE):
        return set()
    with open(BASELINE, encoding='utf-8') as handle:
        return {line.rstrip('\n') for line in handle if line.strip() and not line.startswith('#')}


def main(argv):
    if not argv or argv[0] not in ('json', 'check'):
        print(__doc__)
        return 2
    command = argv[0]
    rest = [arg for arg in argv[1:] if not arg.startswith('--')]
    path = rest[0] if rest else DEFAULT_INPUT
    if command == 'json':
        grammar = build_grammar(path)
        text = json.dumps(grammar, indent=1, sort_keys=True)
        if len(rest) > 1:
            with open(rest[1], 'w', encoding='utf-8', newline='\n') as handle:
                handle.write(text + '\n')
        else:
            print(text)
        return 0
    problems = find_problems(path)
    if '--update-baseline' in argv:
        with open(BASELINE, 'w', encoding='utf-8', newline='\n') as handle:
            handle.write('# Problems in GamCommands.txt that already existed. Fix one, then remove its line.\n')
            handle.write('# Regenerate with: python gamgrammar.py check --update-baseline\n')
            handle.write('\n'.join(problems) + '\n')
        print(f'baseline written: {len(problems)} problems')
        return 0
    baseline = read_baseline()
    new = [problem for problem in problems if problem not in baseline]
    fixed = sorted(baseline - set(problems))
    print(f'{len(problems)} problems, {len(baseline)} in the baseline, {len(new)} new, {len(fixed)} fixed')
    for problem in new:
        print('NEW   ', problem)
    for problem in fixed:
        print('FIXED ', problem, '(remove it from the baseline)')
    return 1 if new else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
