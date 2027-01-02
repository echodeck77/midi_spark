#!/bin/sh
# Fourfold Controller in or out of Fourfold's extension (Paul, 2027-01-02: "Fourfold controller should be removed from this release"). OUT until Paul says otherwise.
#   sh Scripts/controller-switch.sh on     a host lists it beside Fourfold (wanted by two-plugins.sh, and by the build that ships it one day)
#   sh Scripts/controller-switch.sh off    a host lists Fourfold alone
#   sh Scripts/controller-switch.sh        say which it is now
# It changes two things together: the second entry of Fourfold/AU/Info.plist (what a host finds), and `fourfoldControllerShips` in Fourfold/Engine/FourfoldProduct.swift
# (whether a Fourfold joins the list a Controller reads, and saves an ID for it). The Controller's code is compiled either way. Do not commit it `on` without Paul's word.
set -e
cd "$(dirname "$0")/.."
python3 - "$1" <<'PY'
import re, sys
P, S = 'Fourfold/AU/Info.plist', 'Fourfold/Engine/FourfoldProduct.swift'
ENTRY = ''.join('\t' * n + t + '\n' for n, t in [
    (4, '<dict>'), (5, '<key>description</key>'), (5, '<string>Plays the scenes of the Fourfolds beside it</string>'), (5, '<key>manufacturer</key>'), (5, '<string>PBrt</string>'),
    (5, '<key>name</key>'), (5, '<string>Paul Barrett: Fourfold Controller</string>'), (5, '<key>sandboxSafe</key>'), (5, '<true/>'), (5, '<key>subtype</key>'), (5, '<string>Frfc</string>'),
    (5, '<key>tags</key>'), (5, '<array>'), (6, '<string>MIDI</string>'), (5, '</array>'), (5, '<key>type</key>'), (5, '<string>aumi</string>'), (5, '<key>version</key>'), (5, '<integer>65536</integer>'), (4, '</dict>')])
plist, code = open(P, encoding='utf8').read(), open(S, encoding='utf8').read()
listed = ENTRY in plist
if not listed and 'Frfc' in plist: sys.exit('controller-switch: the Controller\'s entry in %s is not the one this script knows; nothing changed' % P)
flag = re.search(r'let fourfoldControllerShips = (true|false)', code).group(1) == 'true'
mode = sys.argv[1] if len(sys.argv) > 1 else ''
if mode in ('on', 'off'):
    want = mode == 'on'
    if want and not listed:
        end = '\t\t\t</array>\n\t\t</dict>\n\t\t<key>NSExtensionPointIdentifier</key>'
        assert plist.count(end) == 1; plist = plist.replace(end, ENTRY + end)
    if not want: plist = plist.replace(ENTRY, '')
    open(P, 'w', encoding='utf8').write(plist)
    open(S, 'w', encoding='utf8').write(re.sub(r'(let fourfoldControllerShips = )(true|false)', r'\g<1>' + ('true' if want else 'false'), code))
    listed = flag = want
if listed != flag: sys.exit('controller-switch: %s and %s disagree; run it with on or off' % (P, S))
print('Fourfold Controller is', 'ON' if listed else 'OFF')
PY
