#!/usr/bin/env python3
"""Draw a counterexample with several actors as a sequence diagram in SVG.
Usage: trace.py input.json output.svg    See assets/trace_quota.json for the input format."""
import json, sys
from decimal import Decimal, InvalidOperation
from html import escape

GAP, COL, ROW, LEFT = 150, 96, 60, 70

def width(s): return sum(12 if ord(c) > 0x2e7f else 7 for c in s)
def fail(m): sys.exit('Input error: ' + m)

def text(x, y, s, cls='s', a='middle'):
    return f'<text class="{cls}" x="{x}" y="{y}" text-anchor="{a}">{escape(str(s))}</text>'

def same_value(a, b):
    # JSON numbers compare by value, but Python also equates False with 0 and True with 1.
    return isinstance(a, bool) == isinstance(b, bool) and a == b

def cell_label(value):
    return json.dumps(value, ensure_ascii=False) if isinstance(value, str) else str(value)

def column_layout(spec):
    # Share the widest label in each column across both the original and improved cases.
    # Estimate 14px text without depending on a font renderer. Allow extra room for wide glyphs.
    widths = [max(COL, width(name) + 12) for name in spec['columns']]
    for case in spec['cases']:
        for i, step in enumerate(case['steps'], 1):
            if len(step['values']) != len(widths):
                fail(f"{case['name']}, step {i}: values and columns differ in length")
            for j, value in enumerate(step['values']):
                span = sum(12 if c in '0123456789.-+E' else 16 for c in cell_label(value))
                widths[j] = max(widths[j], span + 40)  # 8 inside the box and 12 outside on each side
    left = LEFT + (len(spec['actors']) - 1) * GAP + 110 - COL // 2
    columns = []
    for size in widths:
        columns.append((left + size // 2, size // 2 - 12))
        left += size
    return columns, left + 2

def case(c, spec, top, columns, right):
    act, cols, limit = spec['actors'], spec['columns'], spec.get('limit')
    X = {n: LEFT + i * GAP for i, n in enumerate(act)}
    head = top + 52; y0 = head + 50; steps = c['steps']; end = y0 + (len(steps) - 1) * ROW + 28
    o = [text(20, top + 16, c['name'], 'h', 'start')]
    split = None; down = {}; dashed = []
    for i, st in enumerate(steps):
        values = st['values']
        if split is None and any(not same_value(values[0], v) for v in values[1:]): split = i
        for key in ('offline', 'online'):
            if key in st and (not isinstance(st[key], str) or st[key] not in X):
                fail(f"unknown actor: {st[key]}")
        if 'offline' in st: down.setdefault(st['offline'], y0 + i * ROW)
        if 'online' in st and st['online'] in down: dashed.append((st['online'], down.pop(st['online']), y0 + i * ROW))
    dashed += [(n, y, end) for n, y in down.items()]
    if split is not None:
        y = y0 + split * ROW
        o.append(f'<rect class="band" x="12" y="{y-30}" width="{right-12}" height="{ROW-4}" rx="4"/>')
    o += [text(X[n], head, n, 'h') for n in act] + [text(x, head, n) for (x, _), n in zip(columns, cols)]
    for n in act:
        y = head + 10
        for m, a, b in sorted((d for d in dashed if d[0] == n), key=lambda d: d[1]):
            o.append(f'<path class="life" d="M{X[n]} {y}V{a-8}"/><path class="life dash" d="M{X[n]} {a+8}V{b-8}"/>'); y = b - 8
        if y < end: o.append(f'<path class="life" d="M{X[n]} {y}V{end}"/>')
    for i, st in enumerate(steps):
        y = y0 + i * ROW
        for ar in st.get('arrows', []):
            for k in ('from', 'to'):
                if ar[k] not in X: fail(f"unknown actor: {ar[k]}")
            a, b = X[ar['from']], X[ar['to']]; d = 1 if b > a else -1
            if width(ar['text']) > abs(b - a) - 16: fail(f"arrow text is too long: {ar['text']}")
            o.append(f'<path class="arr" d="M{a+5*d} {y}H{b-6*d}M{b-12*d} {y-4}L{b-6*d} {y}L{b-12*d} {y+4}"/>' + text((a + b) / 2, y - 9, ar['text']))
        if 'offline' in st:
            x = X[st['offline']]; o.append(f'<path class="cut" d="M{x-5} {y-5}l10 10m0 -10l-10 10"/>')
        for nt in st.get('notes', []):
            if nt['at'] not in X: fail(f"unknown actor: {nt['at']}")
            if width(nt['text']) > GAP - 24: fail(f"note is too long: {nt['text']}")
            o.append(text(X[nt['at']] + 12, y + 18 if st.get('arrows') else y + 4, nt['text'], 's', 'start'))
        for (x, half), v in zip(columns, st['values']):
            over_limit = limit is not None and type(v) in (int, Decimal) and v > limit
            bad = over_limit or any(same_value(v, item) for item in spec.get('bad', []))
            if bad: o.append(f'<rect class="bad" x="{x-half}" y="{y-14}" width="{2*half}" height="26" rx="4"/>')
            o.append(text(x, y + 4, cell_label(v), 'badt' if bad else 'v'))
    return o, end + 14, split

def main():
    if len(sys.argv) != 3: sys.exit(__doc__)
    # Preserve decimal tokens in cells, limits and explicit violations alike.
    with open(sys.argv[1], encoding='utf-8') as src:
        try:
            spec = json.load(src, parse_float=Decimal)
        except InvalidOperation:
            fail('decimal value outside the supported range')
    names = set()
    for name in spec['actors']:
        if not isinstance(name, str): fail('actor names must be strings')
        if name in names: fail(f'duplicate actor: {name}')
        names.add(name)
    columns, right = column_layout(spec)
    body, y, w = [], 14, right + 12
    for c in spec['cases']:
        o, y, split = case(c, spec, y, columns, right); body += o; y += 18
        print(c['name'], '| first diverging step:', 'none' if split is None else split + 1)
    css = '''text{font-family:system-ui,"Apple SD Gothic Neo","Malgun Gothic","Noto Sans CJK KR",sans-serif;font-size:12px;fill:#444}
.h{font-size:14px;font-weight:600;fill:#111}.v{font-size:14px;fill:#111}.badt{font-size:14px;font-weight:600;fill:#8f1f1f}
.v,.badt{white-space:pre}
.bg{fill:#fff}.band{fill:#fff3d6}.bad{fill:#fbe3e3;stroke:#b33;stroke-width:.7}
.life{stroke:#999;fill:none}.dash{stroke-dasharray:3 4}.arr{stroke:#333;stroke-width:1.4;fill:none}.cut{stroke:#b33;stroke-width:2;fill:none}'''
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{y}" viewBox="0 0 {w} {y}" role="img">'
           f'<title>{escape(spec["title"])}</title><desc>{escape(spec["desc"])}</desc><style>{css}</style>'
           f'<rect class="bg" width="{w}" height="{y}"/>' + ''.join(body) + '</svg>')
    open(sys.argv[2], 'w', encoding='utf-8').write(svg)

main()
