#!/usr/bin/env python3
"""The syntax highlighting hook (docs/HIGHLIGHT.md) on the C64: p8vi-lite64,
the overlay font build with the tests' highlighter (tests/highlight).  Each
suite types its keys, then reads the colour RAM and the editor's rows
(view.row_start and row_len: where each screen row's text is), saves the
text, and works out with the highlighter's rules (highlight_row(), the same
as tests/highlight/highlight.p8) what colour every character should have.
That checks the states carried from row to row: after edits, scrolling and
jumps, a row must have the colours it would have if the whole screen was
drawn again.  Some suites also check how many rows were coloured (the
highlighter's calls): typing on a row colours about that row, not the
screen.

    python3 tests/vice/hltest.py --prg build/p8vi-lite64.prg --font build/oscii.fnt
"""

import argparse
import os
import re
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import edtest  # noqa: E402  (its disk and monitor helpers)

# the highlighter's colours and states (tests/highlight/highlight.p8)
DIGIT, STRING, LINE, BLOCK = 8, 5, 3, 10
IN_LINE, IN_STRING, DEPTH = 0x40, 0x80, 0x3f
EOL = (0x0d, 0x0a)


def step(state, c, plain):
    """The state after character c, and c's colour"""
    if state & IN_LINE:
        return state, LINE
    if state & IN_STRING:
        return (0 if c == ord('"') else state), STRING
    if state:
        if c == ord('[') and state < DEPTH:
            return state + 1, BLOCK
        if c == ord(']'):
            return state - 1, BLOCK
        return state, BLOCK
    if c == ord('['):
        return 1, BLOCK
    if c == ord('"'):
        return IN_STRING, STRING
    if c == ord(';'):
        return IN_LINE, LINE
    if ord('0') <= c <= ord('9'):
        return 0, DIGIT
    return 0, plain


def state_at(text, position, plain):
    state = 0
    for c in text[:position]:
        if c in EOL:
            state &= DEPTH
        else:
            state, _ = step(state, c, plain)
    return state


def highlight_row(text, start, n, plain):
    """The colours of the n characters at start"""
    state = state_at(text, start, plain)
    colours = []
    for c in text[start:start + n]:
        state, colour = step(state, c, plain)
        colours.append(colour)
    return colours


# the text: lines to colour, long ones that wrap, and a [ comment longer
# than the screen, for jumps and scrolls into its middle
LINES = [b'plain 123 text',
         b'a "string 42" b ; comment 7',
         b'[ block 1',
         b'still [ nested ] 2',
         b'end ] 99',
         b'"a string that goes on past the end of the screen row, and on" 5',
         b'; a comment line that is long enough to wrap onto a second row 6']
LINES += [b'line %d has %d and "q%d" here' % (n, n * 7, n) for n in range(8, 30)]
LINES += [b'[ a long comment starts 30']
LINES += [b'inside %d still a comment' % n for n in range(31, 50)]
LINES += [b'it ends here ] 50']
LINES += [b'after %d ; with %d' % (n, n) for n in range(51, 70)]
LINES += [b'last 0']
TEXT = b'\n'.join(LINES) + b'\n'

# (name, keys, most rows the highlighter may colour while they're typed).
# keys in a tuple are typed one after another, the editor done with each
# (keys typed all at once are taken together: the screen moves once)
SUITES = [
    ('draw', '', None),
    ('open-top', r'O[\x1b', None),
    ('open-undo', r'O[\x1bu', None),
    ('close-early', r'3Gx', None),
    ('nest', r'4G0i[\x1b', None),
    ('string-wrap', r'2GA "open string that runs on and on past the edge of the row\x1b', None),
    ('join', r'3GJ', None),
    ('dd-opener', r'3Gdd', None),
    ('jump-into', r'40G', None),
    # (the screen scrolls a row at a time: a row comes in, not 23)
    ('scroll-in-top', (r'60G', r'22k', r'k', r'k', r'k'), 23 + 3 + 2),
    ('scroll-in-bottom', (r'19j', r'j', r'j', r'j', r'j', r'j', r'j'), 6 + 2),
    ('redraw', r'\x0c', None),
    ('x-calls', r'x', 2),
    ('insert-calls', r'Aabc\x1b', 6),
]


def labels(prg):
    """VICE's labels of the build: name -> address"""
    found = {}
    for line in open(os.path.splitext(prg)[0] + '.vice-mon-list'):
        m = re.match(r'al ([0-9a-f]{4}) \.(\S+)', line)
        if m:
            found[m.group(2).replace(':', '.')] = int(m.group(1), 16)
    # (zero page variables are only in the listing: "=156  p8b_main.p8v_MIN_ROW = 156")
    for line in open(os.path.splitext(prg)[0] + '.list', errors='replace'):
        m = re.match(r'^=(\d+)\s+(p8b_\w+\.p8v_\w+) = ', line)
        if m:
            found.setdefault(m.group(2), int(m.group(1)))
    return found


def peek(port, addr, n):
    reply = edtest.monitor(port, [f'm {addr:04x} {addr + n - 1:04x}'], 10)
    return edtest.screen_bytes(reply[0])[:n] if reply else None


def wait_cycles(port, cycles, timeout=600):
    """Let the emulator run cycles cycles from now (in emulated time, so a
    busy host can't cut it short)"""
    edtest.monitor(port, ['sw reset'], 10)
    end = time.time() + timeout
    while time.time() < end:
        time.sleep(1)
        reply = edtest.monitor(port, ['sw'], 10)
        m = reply and re.search(r'Stopwatch:\s+(\d+)', reply[0])
        if m and int(m.group(1)) >= cycles:
            return True
    return False


def run(args, job):
    i, (name, keys, most_calls) = job
    base = os.path.join(args.work, 'hl-' + name)
    d64 = base + '.d64'
    edtest.make_disk(d64, args.prg, TEXT)
    sym = args.labels
    port = args.port + i
    with open(base + '.log', 'wb') as log:
        emu = subprocess.Popen(edtest.EMU + ['-reu', '-reusize', '512', '-debugcart',
                                             '-remotemonitor', '-remotemonitoraddress', f'ip4://127.0.0.1:{port}',
                                             '-8', d64, '-autostart', d64, '-keybuf', ':e t.txt\\n',
                                             '-limitcycles', '40000000000'],
                               stdout=log, stderr=subprocess.STDOUT, cwd=args.work)
    try:
        time.sleep(5)
        if not edtest.wait_for_editor(port) or not wait_cycles(port, 20_000_000):
            return name, False, ['  the editor did not come up'], None
        before = peek(port, sym['p8b_highlight.p8v_calls'], 2)
        for part in (keys if isinstance(keys, tuple) else (keys,)):
            if part:
                edtest.monitor(port, ['keybuf ' + part], 10)
            if not wait_cycles(port, args.cycles):
                return name, False, ['  the keys did not finish'], None
        colour_ram = peek(port, 0xd800, 1000)
        lsb = peek(port, sym['p8b_view.p8v_row_start_lsb'], 25)
        msb = peek(port, sym['p8b_view.p8v_row_start_msb'], 25)
        lens = peek(port, sym['p8b_view.p8v_row_len'], 25)
        plain = peek(port, sym['p8b_hlscreen.p8v_plain'], 1)
        rows = peek(port, sym['p8b_main.p8v_MIN_ROW'], 1) + peek(port, sym['p8b_main.p8v_MAX_ROW'], 1)
        after = peek(port, sym['p8b_highlight.p8v_calls'], 2)
        if None in (colour_ram, lsb, msb, lens, plain, rows, before, after):
            return name, False, ['  no dump (VICE monitor did not answer)'], None
        edtest.monitor(port, ['keybuf :w o\\n:q!\\npoke 55295,0\\n'], 10)
        emu.wait(timeout=120)
    except subprocess.TimeoutExpired:
        return name, False, ['  did not finish'], None
    finally:
        if emu.poll() is None:
            emu.kill()
            emu.wait()
    out = base + '_o'
    if os.path.exists(out):
        os.remove(out)
    subprocess.run(['c1541', '-attach', d64, '-read', 'o,s', out], capture_output=True)
    if not os.path.exists(out):
        return name, False, ['  the text was not saved'], None
    text = open(out, 'rb').read()
    plain = plain[0] & 15
    lines = []
    for r in range(rows[0], rows[1] + 1):
        start = lsb[r] | msb[r] << 8
        want = [plain] * 40
        if start != 0xffff:
            want[:lens[r]] = highlight_row(text, start, lens[r], plain)
        got = [c & 15 for c in colour_ram[r * 40:r * 40 + 40]]
        wrong = [c for c in range(40) if got[c] != want[c]]
        if wrong:
            c = wrong[0]
            lines.append(f'  row {r} (text at {start}): {len(wrong)} colours wrong, '
                         f'from col {c}: want {want[c]}, got {got[c]}')
    calls = (after[0] | after[1] << 8) - (before[0] | before[1] << 8)
    if most_calls is not None and calls > most_calls:
        lines.append(f'  the highlighter coloured {calls} rows, at most {most_calls} wanted')
    return name, not lines, lines, calls


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('names', nargs='*', help='only these suites')
    ap.add_argument('--prg', default='build/p8vi-lite64.prg')
    ap.add_argument('--font', metavar='FNT', default='build/oscii.fnt')
    ap.add_argument('--font-screen', metavar='HEX', default='b800', help="edtest.py's --font-screen")
    ap.add_argument('--work', default='build')
    ap.add_argument('--port', type=int, default=6700)
    ap.add_argument('--cycles', type=int, default=300_000_000, help='cycles for the keys')
    ap.add_argument('-j', type=int, default=os.cpu_count() or 4)
    args = ap.parse_args()
    args.prg = os.path.abspath(args.prg)
    args.work = os.path.abspath(args.work)
    args.labels = labels(args.prg)
    edtest.FONT = os.path.abspath(args.font)
    edtest.SCREEN_DUMP = edtest.font_dump(args.font_screen)
    suites = [s for s in SUITES if not args.names or s[0] in args.names]
    with ThreadPoolExecutor(args.j) as pool:
        results = list(pool.map(lambda job: run(args, job), enumerate(suites)))
    failed = 0
    for name, ok, lines, calls in results:
        print(f'{name}: {"ok" if ok else "FAIL"}' + (f' ({calls} rows coloured)' if calls is not None else ''))
        for line in lines:
            print(line)
        failed += not ok
    print(f'highlight: {len(results) - failed} of {len(results)} passed')
    sys.exit(1 if failed else 0)


if __name__ == '__main__':
    main()
