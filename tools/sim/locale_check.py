"""The addons' Czech (SoT/Czech.lua, SoT_EPGP/Czech.lua): every L("...") in the
code has one, every one is used, and the %d / %s are the same in the same order.
Run from _forever_: python3 tools/sim/locale_check.py"""
import glob, re, sys

STRING = r'"((?:[^"\\\n]|\\.)*)"'
A = 'Interface/AddOns/'
code, used = {}, {}
for addon in ('SoT', 'SoT_EPGP', 'SoT_Guild'):
    text = ''
    for f in glob.glob(A + addon + '/**/*.lua', recursive=True):
        if '/Libs/' in f or f.endswith(('Czech.lua', 'HelpCs.lua')):
            continue
        lines = [l for l in open(f).read().split('\n') if not l.strip().startswith('--')]
        text += '\n'.join(lines) + '\n'
    code[addon] = set(re.findall(STRING, text))
    used[addon] = set(re.findall(r'\bL\(' + STRING + r'\)', text))

bad = 0
def say(*what):
    global bad
    bad += 1
    print(*what)

czech = {}
for addon in ('SoT', 'SoT_EPGP'):
    own = dict(re.findall(r'^\t\[' + STRING + r'\] = ' + STRING + ',$', open(A + addon + '/Czech.lua').read(), re.M))
    strings = code[addon] | (code['SoT_Guild'] if addon == 'SoT_EPGP' else set())
    if addon == 'SoT':
        strings |= {'Two-Hand', 'absence'}  # from the website only
    for english, text in own.items():
        if english not in strings:
            say(addon, 'not in the code:', english)
        if re.findall(r'%[-+.\d]*[a-z%]', english) != re.findall(r'%[-+.\d]*[a-z%]', text):
            say(addon, 'other %:', english)
        if english in czech and czech[english] != text:
            say('two texts for:', english)
        if '|' in text.replace('%%   |   %s', ''):
            say(addon, 'a bar:', english)
    czech.update(own)
    for english in sorted(used[addon] - set(czech)):
        say(addon, 'no Czech:', english)
print('locale ok, %d texts' % len(czech) if not bad else '%d problems' % bad)
sys.exit(bad > 0)
