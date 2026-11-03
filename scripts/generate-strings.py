"""Turns the Android version's strings into the iOS modules' localized strings.

    python3 -I scripts/generate-strings.py [--check]

Each Android module's res/values*/strings.xml (in upstream/android, from
scripts/update-android.sh) becomes, in the iOS module that ports it:

- <language>.lproj/Localizable.strings for every language the Android version
  has, the development language en from values/. A string a language lacks
  gets the English text, as Android falls back to values/;
- a Swift enum with one member per string, named in lowerCamel:
  stringResource(R.string.prepare_title) is PrepareStrings.prepareTitle, and a
  string with arguments is a function, PrepareStrings.sliceProgress(a, b).

The texts are Android's after aapt2 reads them: escapes resolved, whitespace
outside quotes collapsed. A string with arguments is formatted as Android's
getString(id, args) does, in the locale of the language it is in; its %s
become %@ and its %d %ld for Swift's String(format:). One without arguments
is returned as it is, % signs included, as Android's getString(id) returns it.

Strings that name Android get iOS's own wording from strings-ios/<module>/
values*/strings.xml, in the same format: a string strings-ios/<module>/values/
words anew takes, in every language, that language's text from strings-ios,
or else the iOS English one, never Android's.

--check only compares the generated files with what is on disk.
"""

import os
import re
import sys
import xml.etree.ElementTree as ET

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ANDROID = os.path.join(REPO, 'upstream/android')
IOS = os.path.join(REPO, 'strings-ios')

# Android module: (iOS resources directory, Swift file, Swift enum, bundle[,
# table]). The strings go into Localizable.strings, or into the table named
# last, for a module whose strings share the resources of another.
MODULES = {
    'app': ('app/Resources', 'app/Sources/Generated/AppStrings.swift', 'AppStrings', '.main'),
    'core/ui': ('core/ui/Resources', 'core/ui/Sources/Generated/CoreUIStrings.swift', 'CoreUIStrings', '.module'),
    'feature/about': ('feature/about/Resources', 'feature/about/Sources/Generated/AboutStrings.swift', 'AboutStrings', '.module'),
    'feature/device': ('feature/device/Resources', 'feature/device/Sources/Generated/DeviceStrings.swift', 'DeviceStrings', '.module'),
    'feature/objecttable': ('feature/objecttable/Resources', 'feature/objecttable/Sources/Generated/ObjectTableStrings.swift', 'ObjectTableStrings', '.module'),
    'feature/preferences': ('feature/preferences/Resources', 'feature/preferences/Sources/Generated/PreferencesStrings.swift', 'PreferencesStrings', '.module'),
    'feature/prepare': ('feature/prepare/Resources', 'feature/prepare/Sources/Generated/PrepareStrings.swift', 'PrepareStrings', '.module'),
    'feature/preview': ('feature/preview/Resources', 'feature/preview/Sources/Generated/PreviewStrings.swift', 'PreviewStrings', '.module'),
    'feature/settings': ('feature/settings/Resources', 'feature/settings/Sources/Generated/SettingsStrings.swift', 'SettingsStrings', '.module'),
    'feature/setup': ('feature/setup/Resources', 'feature/setup/Sources/Generated/SetupStrings.swift', 'SetupStrings', '.module'),
    'feature/sidebar': ('feature/sidebar/Resources', 'feature/sidebar/Sources/Generated/SidebarStrings.swift', 'SidebarStrings', '.module'),
    # The slicing service's notification, whose words the app's continued
    # processing task of iOS 26 shows (app/Sources/ContinuedWork.swift).
    'slicing/service': ('app/Resources', 'app/Sources/Generated/SliceNotificationStrings.swift', 'SliceNotificationStrings', '.main',
                        'SliceNotifications'),
}
# Android modules whose strings have no iOS module yet, and why.
NOT_PORTED = {}

# Android's values-<qualifier> to an iOS localization.
LANGUAGES = {'': 'en', 'pt-rBR': 'pt-BR', 'zh-rCN': 'zh-Hans', 'zh-rTW': 'zh-Hant'}

SPECIFIER = re.compile(r'%(?:(\d+)\$)?([-#+ 0,(]*\d*(?:\.\d+)?)([sdfxXoeEgGc%])')
SWIFT_KEYWORDS = {'as', 'break', 'case', 'catch', 'class', 'continue', 'default', 'defer', 'do', 'else', 'enum',
                  'extension', 'false', 'for', 'func', 'guard', 'if', 'import', 'in', 'init', 'is', 'let', 'nil',
                  'operator', 'private', 'protocol', 'public', 'repeat', 'return', 'self', 'static', 'struct',
                  'super', 'switch', 'throw', 'true', 'try', 'var', 'where', 'while'}


def android_text(raw):
    """The string aapt2 compiles from an element's text: escapes resolved,
    whitespace outside double quotes collapsed and trimmed, the quotes dropped."""
    out = []
    quoted = False
    pending_space = False
    index = 0
    while index < len(raw):
        char = raw[index]
        if char == '"':
            quoted = not quoted
            index += 1
            continue
        if char.isspace() and not quoted:
            pending_space = bool(out)
            index += 1
            continue
        if pending_space:
            out.append(' ')
            pending_space = False
        if char == '\\' and index + 1 < len(raw):
            escaped = raw[index + 1]
            if escaped == 'n':
                out.append('\n')
            elif escaped == 't':
                out.append('\t')
            elif escaped == 'u' and re.fullmatch(r'[0-9a-fA-F]{4}', raw[index + 2:index + 6]):
                out.append(chr(int(raw[index + 2:index + 6], 16)))
                index += 4
            else:
                out.append(escaped)
            index += 2
            continue
        out.append(char)
        index += 1
    return ''.join(out)


def read_strings(path):
    """The module's strings of one language, in their order: name -> (text, translatable)."""
    strings = {}
    for element in ET.parse(path).getroot():
        if element.tag != 'string':
            sys.exit(f'{path}: <{element.tag}> is not supported yet')
        strings[element.get('name')] = (android_text(''.join(element.itertext())), element.get('translatable') != 'false')
    return strings


def arguments(text):
    """The arguments a format takes, in order: their Swift types."""
    found = {}
    sequential = 0
    for match in SPECIFIER.finditer(text):
        position, _, conversion = match.groups()
        if conversion == '%':
            continue
        if position:
            index = int(position)
        else:
            sequential += 1
            index = sequential
        found[index] = {'s': 'String', 'c': 'String', 'd': 'Int', 'x': 'Int', 'X': 'Int', 'o': 'Int'}.get(conversion, 'Double')
    if found and sorted(found) != list(range(1, len(found) + 1)):
        sys.exit(f'Arguments {sorted(found)} skip a position in: {text}')
    return [found[index] for index in sorted(found)]


def apple_format(text):
    """Java's format as Foundation's: %s is %@, %d is %ld."""
    def replace(match):
        position, flags, conversion = match.groups()
        prefix = f'%{position}$' if position else '%'
        if conversion == '%':
            return '%%'
        if conversion in 'sc':
            return f'{prefix}{flags}@'
        if conversion in 'dxXo':
            return f'{prefix}{flags}l{conversion}'
        return match.group(0)
    return SPECIFIER.sub(replace, text)


def strings_file(entries):
    def quote(text):
        return text.replace('\\', '\\\\').replace('"', '\\"').replace('\n', '\\n').replace('\t', '\\t').replace('\r', '\\r')
    lines = ['/* Generated by scripts/generate-strings.py from the Android version\'s strings.xml. Do not edit. */', '']
    lines += [f'"{key}" = "{quote(value)}";' for key, value in entries]
    return '\n'.join(lines) + '\n'


def identifier(name):
    words = [word for word in name.split('_') if word]
    result = words[0] + ''.join(word[0].upper() + word[1:] for word in words[1:])
    return f'`{result}`' if result in SWIFT_KEYWORDS else result


def module_entry(module):
    """The module's resources directory, Swift file, Swift enum, bundle and table."""
    resources, swift, enum, bundle, *table = MODULES[module]
    return resources, swift, enum, bundle, table[0] if table else 'Localizable'


def swift_file(module, enum, bundle, table, english):
    table_argument = 'nil' if table == 'Localizable' else f'"{table}"'
    lines = [
        f'// Generated by scripts/generate-strings.py from upstream/android/{module}/src/main/res/values*/strings.xml.',
        '// Do not edit.',
        '',
        'import Foundation',
        '',
        f"/// The strings of the Android version's :{module.replace('/', ':')} (its R.string), in the app's language.",
        f'public enum {enum} {{',
    ]
    names = {}
    for name, (text, _) in english.items():
        swift = identifier(name)
        if swift in names:
            sys.exit(f'{module}: {name} and {names[swift]} share the Swift name {swift}')
        names[swift] = name
        doc = text.replace('\n', '\\n')
        lines.append(f'    /// {doc}')
        types = arguments(text)
        if types:
            parameters = ', '.join(f'_ argument{index + 1}: {kind}' for index, kind in enumerate(types))
            values = ', '.join(f'argument{index + 1}' for index in range(len(types)))
            lines.append(f'    public static func {swift}({parameters}) -> String {{ format("{name}", {values}) }}')
        else:
            lines.append(f'    public static var {swift}: String {{ text("{name}") }}')
        lines.append('')
    lines += [
        f'    private static func text(_ key: String) -> String {{',
        f'        Bundle{bundle}.localizedString(forKey: key, value: nil, table: {table_argument})',
        '    }',
        '',
        '    /// getString(id, args): the arguments formatted in the locale of the language the text is in.',
        '    private static func format(_ key: String, _ arguments: any CVarArg...) -> String {',
        f'        let language = Bundle{bundle}.preferredLocalizations.first ?? "en"',
        '        return String(format: text(key), locale: Locale(identifier: language), arguments: arguments)',
        '    }',
        '}',
        '',
    ]
    return '\n'.join(lines)


def outputs():
    files = {}
    modules = sorted({os.path.relpath(root, ANDROID).split('/src/main/res')[0]
                      for root, _, names in os.walk(ANDROID) if 'strings.xml' in names and '/src/main/res/values' in root})
    unknown = [module for module in modules if module not in MODULES and module not in NOT_PORTED]
    if unknown:
        sys.exit(f'Android modules with strings and no iOS module: {", ".join(unknown)}')
    for module in modules:
        if module in NOT_PORTED:
            continue
        resources, swift, enum, bundle, table = module_entry(module)
        res = os.path.join(ANDROID, module, 'src/main/res')
        english = read_strings(os.path.join(res, 'values/strings.xml'))
        ios = os.path.join(IOS, module)
        reworded = ios_strings(module, os.path.join(ios, 'values'), english)
        for directory in sorted(os.listdir(res)):
            match = re.fullmatch(r'values(?:-(.+))?', directory)
            if not match or not os.path.exists(os.path.join(res, directory, 'strings.xml')):
                continue
            qualifier = match.group(1) or ''
            language = LANGUAGES.get(qualifier, qualifier)
            if not re.fullmatch(r'[a-z]{2,3}(-[A-Za-z]+)?', language):
                sys.exit(f'{module}: no iOS localization for values-{qualifier}')
            translated = read_strings(os.path.join(res, directory, 'strings.xml'))
            extra = set(translated) - set(english)
            if extra:
                sys.exit(f'{module} values-{qualifier}: strings missing from values/: {", ".join(sorted(extra))}')
            ios_translated = ios_strings(module, os.path.join(ios, directory), english) if qualifier else reworded
            entries = []
            for name, (text, translatable) in english.items():
                if name in reworded:
                    value = ios_translated.get(name, reworded[name])[0]
                else:
                    value = translated[name][0] if translatable and name in translated else text
                entries.append((name, apple_format(value) if arguments(text) else value))
            files[os.path.join(REPO, resources, f'{language}.lproj', f'{table}.strings')] = strings_file(entries)
        shown = {name: reworded.get(name, entry) for name, entry in english.items()}
        files[os.path.join(REPO, swift)] = swift_file(module, enum, bundle, table, shown)
    unknown = sorted(os.path.relpath(root, IOS) for root, _, names in os.walk(IOS)
                     if 'strings.xml' in names and os.path.relpath(root, IOS).rsplit('/', 1)[0] not in modules)
    if unknown:
        sys.exit(f'strings-ios has strings of no Android module: {", ".join(unknown)}')
    return files


def ios_strings(module, directory, english):
    """iOS's wording of the strings of one language; empty when it has none."""
    path = os.path.join(directory, 'strings.xml')
    if not os.path.exists(path):
        return {}
    strings = read_strings(path)
    for name, (text, _) in strings.items():
        if name not in english:
            sys.exit(f'{os.path.relpath(path, REPO)}: {name} is no string of {module}')
        if arguments(text) != arguments(english[name][0]):
            sys.exit(f'{os.path.relpath(path, REPO)}: {name} has other arguments than Android\'s')
    return strings


def main():
    check = '--check' in sys.argv[1:]
    files = outputs()
    on_disk = set()
    tables = {f'{module_entry(module)[4]}.strings' for module in MODULES}
    for resources in {module_entry(module)[0] for module in MODULES}:
        for root, _, names in os.walk(os.path.join(REPO, resources)):
            on_disk.update(os.path.join(root, name) for name in names if name in tables)
    stale = sorted(path for path, text in files.items()
                   if not os.path.exists(path) or open(path, encoding='utf-8').read() != text)
    extra = sorted(on_disk - files.keys())
    if check:
        if stale or extra:
            print(f'The strings are out of date: {len(stale)} files differ, {len(extra)} are not generated', file=sys.stderr)
            for path in stale + extra:
                print('  ' + os.path.relpath(path, REPO), file=sys.stderr)
            sys.exit(1)
        print(f'The strings are up to date: {len(files)} files')
        return
    for path in extra:
        os.remove(path)
    for path in stale:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, 'w', encoding='utf-8') as f:
            f.write(files[path])
    print(f'Wrote {len(stale)} of {len(files)} files, removed {len(extra)}')


if __name__ == '__main__':
    main()
