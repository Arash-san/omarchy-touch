"""Small SVG drawing helpers. Rasterize at 2x with librsvg for GitHub."""
from html import escape
from pathlib import Path
from subprocess import run

ROOT = Path(__file__).resolve().parents[1]
WHITE = '#f5f7ff'
MUTED = '#b1bdd3'
GRID = '#29364d'
MINT = '#54f3c1'
GOLD = '#ffbd70'
BLUE = '#98b7ff'
LILAC = '#c2a4ff'


class Figure:
    def __init__(self, height, accent=MINT):
        self.height = height
        self.shapes = []
        self.add(f'''<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="{height}"
        viewBox="0 0 1200 {height}">
        <defs>
          <radialGradient id="sky" cx="89%" cy="0%" r="95%">
            <stop stop-color="{accent}" stop-opacity=".115"/>
            <stop offset="1" stop-color="{accent}" stop-opacity="0"/>
          </radialGradient>
          <pattern id="dots" width="24" height="24" patternUnits="userSpaceOnUse">
            <circle cx="2" cy="2" r="1.2" fill="#a1c1ef" opacity=".22"/>
          </pattern>
        </defs>''')
        self.rect(0, 0, 1200, height, '#0a1120')
        self.rect(0, 0, 1200, height, 'url(#sky)')

    def add(self, markup):
        self.shapes.append(markup)

    def rect(self, x, y, w, h, fill, r=0, opacity=1):
        self.add(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="{r}" fill="{fill}" opacity="{opacity}"/>')

    def line(self, x, y, end_x, end_y, color=GRID, width=1.5):
        self.add(f'<line x1="{x}" y1="{y}" x2="{end_x}" y2="{end_y}" stroke="{color}" stroke-width="{width}"/>')

    def dot(self, x, y, r, color, opacity=1):
        self.add(f'<circle cx="{x}" cy="{y}" r="{r}" fill="{color}" opacity="{opacity}"/>')

    def label(self, x, y, text, size=24, color=WHITE, weight=500, anchor='start', mono=False, space=0):
        family = 'Adwaita Mono,monospace' if mono else 'Adwaita Sans,sans-serif'
        self.add(f'<text x="{x}" y="{y}" fill="{color}" font-family="{family}" font-size="{size}" '
                 f'letter-spacing="{space}" text-anchor="{anchor}" font-weight="{weight}">{escape(str(text))}</text>')

    def header(self, title, right, accent=MINT):
        for j in range(3):
            x = 54 + 12*j
            self.line(x, 57, x+8, 35, accent, 6)
        self.label(108, 54, title, 21, accent, 700, mono=True, space=1.5)
        self.label(1148, 54, right, 20, MUTED, 500, 'end', mono=True, space=1)

    def save(self, name):
        path = ROOT / 'assets' / (name + '.png')
        path.parent.mkdir(exist_ok=True)
        src = '\n'.join(self.shapes + ['</svg>'])
        run(['rsvg-convert', '--zoom=2', '-o', str(path)], input=src.encode(), check=True)
