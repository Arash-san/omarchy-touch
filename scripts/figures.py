"""Run with Python 3 and librsvg. Input is local to this repository."""
import csv
from math import ceil, hypot
from statistics import median

from art import Figure, ROOT, WHITE, MUTED, MINT, GOLD, BLUE, LILAC


def read(platform, task):
    with (ROOT / 'traces' / f'{platform}-{task}.csv').open() as f:
        return list(csv.DictReader(f))


def stroke():
    rows = read('omarchy', 'spiral')
    assert [r['event'] for r in rows if r['event'] != 'move'] == ['down', 'up']
    t, x, y, p = [[float(row[k]) for row in rows] for k in ('ms', 'x', 'y', 'pressure')]
    assert all(0 <= v <= 1 for v in p)
    f = Figure(570, LILAC)
    f.rect(638, 0, 562, 570, 'url(#dots)')
    f.add('''<defs>
    <linearGradient id="ink" x1="0" y1="0" x2="1" y2="0.6">
      <stop stop-color="#60ffe0"/><stop offset=".35" stop-color="#62d8ff"/>
      <stop offset=".66" stop-color="#a28bff"/><stop offset="1" stop-color="#ff9cd6"/>
    </linearGradient>
    <linearGradient id="wash" x2="0" y2="1">
      <stop stop-color="#ab89ff" stop-opacity=".50"/><stop offset="1" stop-color="#7250db" stop-opacity=".05"/>
    </linearGradient></defs>''')
    f.header('OMARCHY TOUCH  /  HYPRLAND', 'TB373FU    •    PEN INPUT', LILAC)
    f.label(48, 175, 'One pen stroke', 76, WHITE, 800, space=-3.5)
    f.label(53, 230, 'Reported pressure and position', 32, '#d3dcf5')
    f.label(54, 340, 'PRESSURE', 20, LILAC, 700, mono=True, space=2)
    f.label(570, 340, f'{len(t):,} events', 21, MUTED, 500, 'end', True)
    for j, v in enumerate(['1', '', '0']):
        f.line(84, 374+j*54, 570, 374+j*54)
        f.label(54, 380+j*54, v, 19, MUTED, mono=True)
    wave = ' '.join(f'{84+486*ms/t[-1]:.2f},{482-108*pressure:.2f}' for ms, pressure in zip(t,p))
    f.add(f'<polygon fill="url(#wash)" points="84,482 {wave} 570,482"/>')
    f.add(f'<polyline points="{wave}" fill="none" stroke="#c8a7ff" stroke-width="2.3" stroke-linejoin="round"/>')
    f.label(84, 517, '0 s', 20, MUTED, mono=True)
    f.label(570, 517, f'{t[-1]/1000:.2f} s', 20, MUTED, 500, 'end', True)
    scale = min(485/(max(x)-min(x)), 439/(max(y)-min(y)))
    pts = [(898+(a-(max(x)+min(x))/2)*scale, 307+(b-(max(y)+min(y))/2)*scale) for a,b in zip(x,y)]
    path = ' '.join(f'{a:.2f},{b:.2f}' for a,b in pts)
    for width, opacity in [(22,.04),(12,.1),(5.2,1)]:
        f.add(f'<polyline points="{path}" fill="none" stroke="url(#ink)" stroke-linecap="round" '
              f'stroke-linejoin="round" stroke-width="{width}" opacity="{opacity}"/>')
    for a,b in (pts[0],pts[-1]):
        f.dot(a,b,15,WHITE,.15)
        f.dot(a,b,6,WHITE)
    f.save('pen-trace')


def gaps(platform, task):
    rows = read(platform, task)
    values = [round(float(b['ms']) - float(a['ms']), 3)
              for a, b in zip(rows, rows[1:]) if b['event'] != 'down']
    positive = sorted(t for t in values if t > 0)
    return median(positive), positive[ceil(.95 * len(positive)) - 1]


def intervals():
    f = Figure(598, BLUE)
    f.header('OMARCHY TOUCH  /  ANDROID', 'TB373FU    •    BROWSER EVENTS', BLUE)
    f.label(50, 135, 'Time between pen events', 48, weight=750, space=-1.5)
    systems = [('android', GOLD), ('omarchy', MINT)]
    for i, (platform, color) in enumerate(systems):
        x = 765 + i*190
        f.dot(x, 121, 8, color)
        f.label(x+18, 130, platform.title(), 25, color, 600)
    f.line(54, 169, 1146, 169)
    for x, title in [(54, 'Task'), (252, 'Median gap'), (717, '95th percentile')]:
        f.label(x, 219, title, 27, WHITE, 650)
    for j, task in enumerate(['slow-lines', 'light-lines', 'hard-lines', 'spiral']):
        y = 272+j*75
        f.label(54, y+9, task.replace('-', ' ').capitalize(), 26)
        for i, (platform, color) in enumerate(systems):
            for x, value in zip([252, 717], gaps(platform, task)):
                width = value * 13.1
                f.rect(x, y-19+i*25, width, 16, color, 3)
                f.label(x+width+13, y-4+i*25, f'{value:.1f}', 21, color, 600, mono=True)
    f.label(54, 567, 'Milliseconds on the same scale   /   One drawing session per system', 22, MUTED)
    f.save('intervals')


def dots():
    with (ROOT / 'traces/dot-contacts.csv').open() as file:
        rows = list(csv.DictReader(file))
    f = Figure(590, LILAC)
    f.header('OMARCHY TOUCH  /  PEN TESTS', 'TB373FU    •    10 TARGETS', LILAC)
    f.label(51, 134, 'Which dots registered?', 47, weight=750, space=-1.5)
    f.dot(817, 120, 9, MINT)
    f.label(838, 128, 'Contact', 23, WHITE)
    f.dot(993, 120, 10, MUTED)
    f.dot(993, 120, 7, '#101b2c')
    f.label(1014, 128, 'No event', 23, WHITE)
    f.line(53, 168, 1147, 168)
    for x, label in [(54, 'Session'), (380, 'Light taps'), (797, 'Normal taps')]:
        f.label(x, 216, label, 27, weight=650)
    for i, (trial, label) in enumerate([('dots', 'Initial test'), ('instant', 'Instant ink'), ('nudge', 'Pressure update')]):
        y = 275 + 99*i
        f.label(54, y+10, label, 28, weight=600)
        for left, task in [(380, 'light'), (797, 'normal')]:
            hits = set()
            if not any(r["session"] == trial and r["task"] == task for r in rows):
                raise ValueError(f"Missing dot capture for {trial} {task}")
            for row in rows:
                if (row['session'], row['task']) != (trial, task):
                    continue
                # The test page used two rows of five circles, radius 34 CSS px.
                w, h, x, py = (float(row[k]) for k in ('width', 'height', 'x', 'y'))
                for n in range(10):
                    cx = w * (.14 + .18 * (n % 5))
                    cy = h * (.33 if n < 5 else .67)
                    if hypot(x-cx, py-cy) <= 34:
                        hits.add(n)
            for n in range(10):
                x, cy = left + 11 + 38*(n % 5), y-18+36*(n//5)
                f.dot(x, cy, 12, MINT if n in hits else MUTED)
                if n not in hits:
                    f.dot(x, cy, 9, '#0a1120')
            f.label(left+211, y+10, f'{len(hits)}/10', 28, WHITE, 600, mono=True)
    f.label(54, 557, 'Each circle marks a target position. Contact durations varied across sessions.', 22, MUTED)
    f.save('dot-tests')


if __name__ == '__main__':
    stroke()
    intervals()
    dots()
