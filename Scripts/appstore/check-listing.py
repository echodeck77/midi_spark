#!/usr/bin/env python3
"""Check Design/AppStore before anything is uploaded (ferry 2026-12-23 §1.3).

  python3 Scripts/appstore/check-listing.py            the real files
  python3 Scripts/appstore/check-listing.py <folder>   another copy of Design/AppStore (used to prove the check can fail)

Text: subtitle ≤ 30, promotional text ≤ 170, keywords ≤ 100 with no space after a comma, description and What's New ≤ 4000; no "MIIDI", no price,
no mention of SEQ (hidden in release builds). SCENES may be mentioned: it is in the release build (Paul 2026-12-23, replacing the ferry's line).
Images: 01 to 10 with no gap, PNG, exactly 2752 × 2064, no alpha channel. The archive in live-1.0 is not checked: it is the old page as it was.
"""
import os, re, struct, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
STORE = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else os.path.join(ROOT, 'Design', 'AppStore')
LIMITS = {'subtitle': 30, 'promotional_text': 170, 'keywords': 100, 'description': 4000, 'release_notes': 4000}
NAME_WORDS = {'fourfold', 'euclidean', 'sequencer'}
SIZE = (2752, 2064)
bad = []

def fail(where, why): bad.append('%s: %s' % (where, why))

texts = {}
for field, limit in LIMITS.items():
    path = os.path.join(STORE, 'en-GB', field + '.txt')
    if not os.path.exists(path): fail(field, 'missing'); continue
    t = texts[field] = open(path, encoding='utf-8').read().rstrip('\n')
    print('%-17s %4d of %d' % (field, len(t), limit))
    if not t: fail(field, 'empty')
    if len(t) > limit: fail(field, '%d characters, %d allowed' % (len(t), limit))
    if 'MIIDI' in t.upper(): fail(field, 'has the "MIIDI" misspelling')
    if re.search(r'\bSEQ\b', t): fail(field, 'mentions SEQ')
    if re.search(r'[$£€¥]\s?\d|\d+[.,]\d\d\s?(USD|GBP|EUR)|\bprice', t, re.I): fail(field, 'mentions a price')
if 'keywords' in texts:
    if re.search(r',\s|\s,', texts['keywords']): fail('keywords', 'a space beside a comma')
    used = NAME_WORDS | set(re.findall(r'[a-z0-9]+', texts.get('subtitle', '').lower()))
    for k in texts['keywords'].split(','):
        if set(k.lower().split()) & used: fail('keywords', '"%s" is already in the name or subtitle' % k)

def png(path):
    """(width, height, has alpha) from the file's own header and chunks."""
    d = open(path, 'rb').read()
    if d[:8] != b'\x89PNG\r\n\x1a\n': return None
    w, h, _, colour = struct.unpack('>IIBB', d[16:26]); alpha = colour in (4, 6); i = 8
    while i + 8 <= len(d):
        n, kind = struct.unpack('>I4s', d[i:i + 8])
        if kind == b'tRNS': alpha = True
        if kind in (b'IDAT', b'IEND'): break
        i += 12 + n
    return w, h, alpha

folder = os.path.join(STORE, 'screenshots')
files = sorted(f for f in (os.listdir(folder) if os.path.isdir(folder) else []) if not f.startswith('.'))
if [f[:3] for f in files] != ['%02d-' % n for n in range(1, 11)]: fail('screenshots', 'expected 01- to 10-, found ' + (', '.join(files) or 'none'))
for f in files:
    p = png(os.path.join(folder, f))
    if not p: fail(f, 'not a PNG'); continue
    print('%-17s %d × %d%s' % (f, p[0], p[1], ', alpha' if p[2] else ''))
    if p[:2] != SIZE: fail(f, '%d × %d, must be %d × %d' % (p[0], p[1], SIZE[0], SIZE[1]))
    if p[2]: fail(f, 'has an alpha channel')

print('\n' + ('CHECK PASSED' if not bad else 'CHECK FAILED\n  ' + '\n  '.join(bad)))
sys.exit(1 if bad else 0)
