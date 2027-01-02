"""The sessions behind the App Store pictures, written from a new session's own document.

  python3 sessions.py <new session document.json> <folder>      writes one <name>.json per session

07 harmony · 08 drum · 09 euclid · 10 velocity are the four real captures. The like_… sessions copy what the redrawn images 01 to 06 show, for comparing them with the app.
`gestures` is a new session: its steps make the moves the store text describes, with a picture after each.
"""
import copy, json, sys

BASE = json.load(open(sys.argv[1]))
GRID = BASE['machines'][0]['paramsA']

def chords(degrees, voicing='seventh', rate='1/1', colours=None):
    p = copy.deepcopy(GRID); p.update(chordsMode='pattern', chordsDegrees=degrees, chordsSteps=len(degrees), chordsVoicing=voicing, chordsRate=rate)
    if colours: p['chordsColours'] = colours
    return p
def ratchet(**k):
    d = dict(on=True, steps=8, hits=3, offset=0, chance=100, strikes=3, restartBars=0, mode='FIX', rangeMin=2, rangeMax=4, hitCountBits=0xAAAAAAAA, gap='FIT', end='CUT'); d.update(k); return d
def cc(number, **k):
    d = dict(on=True, ccNumber=number, valueMode='HITS', high=127, low=0, hold=25, ramp=50, to='REST', curve='EXP', passes=1); d.update(k); return d
def lengths(line, parts, short, long):
    """Note lengths as REL percentages of the gap: tidy notes in the output roll."""
    for p in parts: line.update({p + 'GateMode': 'REL', p + 'GateShortPct': short, p + 'GateLongPct': long})

RATCHETS = [ratchet(), ratchet(steps=12, hits=5, countsBits=1), ratchet(steps=16, hits=3, offset=6, countsBits=4), ratchet(steps=8, hits=2, offset=3, countsBits=3)]
MODES = [('HITS', 'RIFF', 'PING-PONG', 'CLIMB'), ('RIFF', 'CLIMB', 'HITS', 'PING-PONG'), ('CLIMB', 'PING-PONG', 'RIFF', 'HITS'), ('PING-PONG', 'HITS', 'CLIMB', 'RIFF')]
CCS = [cc(n, valueMode=MODES[o][s], driverLane=o + 1, to='NEXT' if (o + s) % 2 else 'REST', hold=15 + 10 * s, ramp=70 - 10 * o) for o in range(4) for s, n in enumerate((74, 71, 1, 11))]
# per lane: lit stack notes · ORDER · VOICES · SPREAD · octave
STACK = [(0b10110100, [('UP', 4), ('DOWN', 4)], [('1', 4), ('2', 4)], [('TOGETHER', 4)], 0), (0b00010101, [('BOUNCE', 6)], [('3', 2), ('1', 6)], [('STRUM', 4)], 0),
         (0b01010010, [('OUTSIDE IN', 4), ('SHUFFLE', 4)], [('2', 4)], [('RUN', 4), ('TOGETHER', 4)], 0), (0b00000011, [('DOWN', 8)], [('1', 6), ('ALL', 2)], [('TOGETHER', 8)], -1)]

def melodic():
    d = copy.deepcopy(BASE); L = d['euclideousLines']
    L[0].update(pulses=6, steps=8, rate='1/8', riffDir='FWD', riffOctave=1)
    L[1].update(pulses=5, steps=8, rate='1/8', riffDir='REV', riffOctave=0)
    L[2].update(pulses=7, steps=12, rate='1/16', riffDir='PONG', riffOctave=0)
    L[3].update(pulses=7, steps=16, rate='1/16', riffDir='FWD', riffInvert=True, riffStride=3, riffLength=8, riffOctave=-1)
    for i, l in enumerate(L):
        l.update(riffOutMask=1 << i, notesOutMask=1 << i); lengths(l, ('riff', 'stack'), 40, 95)
        lit, order, voices, spread, octave = STACK[i]
        l.update(riffOn=True, notesOn=True, litNotes=lit, octave=octave, notesOrderChain=[dict(value=v, hits=h) for v, h in order],
                 notesVoicesChain=[dict(value=v, hits=h) for v, h in voices], notesSpreadChain=[dict(value=v, hits=h) for v, h in spread])
    d['euclideousRiff'] = {'steps': 8, 'ranks': [1, 4, 6, 8, 7, 5, 3, 2]}
    d['euclideousChords'] = chords([0, 5, 2, 6, 3, 0, 4, 4], colours=[4, 1, 0, 0, 2, 0, 6, 1])
    d['euclideousChords2'] = chords([0, 0, 3, 3, 5, 5, 6, 4], rate='1/2')
    for i in (2, 3): L[i]['poolSrcMask'] = 0b10001          # lanes 3 and 4 read chord grid 2
    d['velocityLevels'] = [4, 2, 3, 1, 4, 2, 3, 2]; d['gateGrid'] = [2, 1, 4, 2, 3, 1, 4, 3]
    return d

def scene(d):
    """The document's lanes, riff, grids and outputs as one captured scene."""
    s = dict(lines=copy.deepcopy(d['euclideousLines']))
    for k, f in dict(riff='euclideousRiff', velocityLevels='velocityLevels', gateGrid='gateGrid', ratchets='euclideousEmitterRatchets', ccs='euclideousEmitterCCs', outputMutes='euclideousOutputMutes').items():
        if d.get(f) is not None: s[k] = copy.deepcopy(d[f])
    return s
def with_scenes(d, hits, active):
    bank = []
    for i in range(16):
        if i >= len(hits) or hits[i] is None: bank.append({}); continue
        e = copy.deepcopy(d)
        if i != active:
            for l, k in zip(e['euclideousLines'], hits[i]): l['pulses'] = k; l['notesOn'] = k % 2 == 0; l['riffOn'] = k % 2 == 1 or k > 5
        bank.append({'scene': scene(e)})
    d['fourfoldScenes'] = bank; d['fourfoldActiveScene'] = active; d['fourfoldSceneRevert'] = 4
    return d

def harmony(): return with_scenes(melodic(), [(6, 5, 7, 7), (3, 5, 4, 9), (8, 2, 9, 4), (4, 7, 3, 12), (7, 3, 11, 5), (2, 6, 5, 8), (5, 8, 7, 3)], 0)
def euclid():
    d = melodic(); L = d['euclideousLines']
    # `rotate` shows as OFFSET = steps − rotate; no lane at 16 steps or it would grey out its STEPS +
    L[0].update(pulses=5, steps=8, rotate=0, rate='1/8'); L[1].update(pulses=7, steps=12, rotate=8, rate='1/16', direction='BKW')
    L[2].update(pulses=5, steps=13, rotate=5, rate='1/16', direction='PING-PONG', tilt=0.3); L[3].update(pulses=3, steps=7, rotate=5, rate='1/8T', tilt=-0.4)
    d['euclideousEmitterCCs'] = CCS
    return d
def velocity():
    d = melodic(); d['euclideousKeyRoot'] = 9          # A minor: the tab names notes with sharps only, so a flat key would read D♯ beside the grid's E♭
    for i, l in enumerate(d['euclideousLines']):
        r = [(30, 120, 50, 100), (50, 110, 20, 90), (15, 95, 60, 127), (70, 127, 35, 85)][i]
        l.update(riffVelLevel=r[0], riffVelAccent=r[1], stackVelLevel=r[2], stackVelAccent=r[3], riffVelDirection=['FWD', 'REV', 'PONG', 'FWD'][i], stackVelDirection=['REV', 'FWD', 'FWD', 'PONG'][i],
                 riffVelEvery=['S16', 'S8', 'HIT', 'S16'][i], stackVelEvery=['S8', 'S16', 'S16', 'S4'][i])
    d['euclideousEmitterRatchets'] = RATCHETS
    return d
def drum(rows=None):
    d = copy.deepcopy(BASE); L = d['euclideousLines']
    rows = rows or [(5, 16, 0, [2, 5], 'HITS', 'LAYER', 3, 8), (4, 16, 4, [4, 7, 8], 'MISSES', 'SWAP', 2, 5), (11, 16, 0, [6, 7], 'HITS', 'SWAP', 3, 8), (5, 12, 2, [1, 3, 5], 'PASSES', 'LAYER', 2, 4)]
    for i, (l, (hits, steps, rot, lit, on, how, pick, of)) in enumerate(zip(L, rows)):
        l.update(laneMode='DRUM', pulses=hits, steps=steps, rotate=rot, rate='1/16' if steps > 8 else '1/8', riffOn=True, notesOn=True, swapOn=True, drumPoolLit=[k + 1 in lit for k in range(8)], kitLitOrder=lit,
                 swapCount=on, swapMode=how, swapHits=pick, swapOf=of, riffOutMask=1 << i, notesOutMask=1 << i, drumNote=[36, 38, 42, 39][i],
                 drumVelLevel=[70, 40, 25, 50][i], drumVelAccent=[127, 118, 100, 110][i], kitVelLevel=[30, 45, 20, 60][i], kitVelAccent=[95, 110, 80, 120][i],
                 drumVelDirection=['FWD', 'REV', 'PONG', 'FWD'][i], kitRiffDirection=['PONG', 'FWD', 'REV', 'FWD'][i])
        lengths(l, ('drum', 'kit'), 35, 80)
    d['velocityLevels'] = [4, 2, 3, 1, 4, 2, 3, 2]; d['gateGrid'] = [2, 1, 4, 2, 3, 1, 4, 3]
    d['euclideousEmitterRatchets'] = [ratchet(steps=8, hits=1, offset=7, countsBits=1), ratchet(steps=12, hits=5, countsBits=2), ratchet(steps=16, hits=3, offset=6, countsBits=4), ratchet(steps=8, hits=2, offset=3, countsBits=3)]
    return d

def plain():
    d = melodic(); L = d['euclideousLines']; d['euclideousChords'] = chords([0, 4], voicing='triad')
    for i, (l, (hits, riff)) in enumerate(zip(L, [(6, True), (3, False), (2, False), (3, True)])):
        l.update(pulses=hits, steps=8, rate='1/8', riffOn=riff, notesOn=not riff, riffDir='FWD', riffInvert=False, riffStride=1, riffOctave=1 if i == 0 else 0, poolSrcMask=0b00011)
    return d
def like_overview():
    d = plain()
    # per lane: hits · riff direction · stride · stack notes lit (0: STACK off) · riff octave
    for l, (hits, way, stride, lit, octave) in zip(d['euclideousLines'], [(6, 'FWD', 1, 0, 1), (3, 'REV', 1, 0b10101, 0), (5, 'FWD', 3, 0b11, 0), (3, 'FWD', 1, 0, -1)]):
        l.update(pulses=hits, riffOn=True, riffDir=way, riffStride=stride, riffOctave=octave, notesOn=lit != 0, litNotes=lit or 1,
                 notesOrderChain=[dict(value='UP', hits=8)], notesVoicesChain=[dict(value='1', hits=8)], notesSpreadChain=[dict(value='TOGETHER', hits=8)])
    return d
def overview():
    """Picture 01 (Paul 2027-01-02): the riff a rising diagonal; lanes 1 and 4 forwards, lane 2 ping-pong, lane 3 backwards over the first four columns."""
    d = like_overview(); d['euclideousKeyRoot'] = 0; d['euclideousRiff'] = {'steps': 8, 'ranks': [1, 2, 3, 4, 5, 6, 7, 8]}
    for l, (way, length) in zip(d['euclideousLines'], [('FWD', 8), ('PONG', 8), ('REV', 4), ('FWD', 8)]): l.update(riffDir=way, riffLength=length, riffStride=1)
    return d
def like_riff():
    d = plain(); L = d['euclideousLines']
    for l in L: l.update(riffOn=True, notesOn=False, pulses=5)
    L[1]['riffDir'] = 'REV'; L[2]['riffStride'] = 3; L[3]['riffInvert'] = True
    return d
def like_chords():
    d = plain()
    for l, (lit, octave) in zip(d['euclideousLines'], [(0b00111000, 0), (0b00010100, 0), (0b00000101, -2), (0b11100000, 0)]): l.update(notesOn=True, litNotes=lit, octave=octave)
    return d
def like_drums():
    d = drum([(4, 8, 0, [3, 5], 'HITS', 'LAYER', 2, 4), (4, 16, 2, [4, 8], 'HITS', 'LAYER', 2, 4), (5, 8, 0, [6], 'HITS', 'LAYER', 2, 5), (2, 8, 0, [7], 'HITS', 'LAYER', 1, 2)])
    d.pop('euclideousEmitterRatchets'); return d
def like_outputs():
    d = melodic(); L = d['euclideousLines']
    for i, (l, (hits, steps, rate, riff)) in enumerate(zip(L, [(6, 8, '1/8', True), (3, 8, '1/8', False), (5, 8, '1/8', True), (12, 16, '1/16', True)])):
        l.update(pulses=hits, steps=steps, rate=rate, riffOn=riff, notesOn=not riff, riffDir='FWD', riffInvert=False, riffStride=1)
    L[1].update(notesVoicesChain=[dict(value='ALL', hits=8)], notesSpreadChain=[dict(value='TOGETHER', hits=8)])
    return d
def like_lanes():
    d = plain(); L = d['euclideousLines']
    for l, hits in zip(L, (7, 5, 3, 0)): l.update(pulses=hits, riffOn=True, notesOn=False)
    return d

def reel(): return like_outputs()                  # a full tape: melody, chords, bass and a fast line, one to an output
def outputs(): return harmony()                     # the OUT grid with every part routed

def gestures(): return copy.deepcopy(BASE)          # a new session as it opens, for steps/gestures.txt
for f in (gestures, reel, outputs, harmony, drum, euclid, velocity, overview, like_overview, like_riff, like_lanes, like_chords, like_drums, like_outputs): json.dump(f(), open('%s/%s.json' % (sys.argv[2], f.__name__), 'w'))
