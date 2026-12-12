// Typeset the repository name over the empty wallpaper area at native scale.
// The original screen capture stays available as the full-resolution link.
import {readFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {execFileSync} from 'node:child_process';

const file = name => fileURLToPath(new URL('../assets/' + name, import.meta.url));
const screenshot = readFileSync(file('screens/workbench.png'));
const w = screenshot.readUInt32BE(16), h = screenshot.readUInt32BE(20);
if (w !== 2208 || h !== 1185) throw Error('Check label placement for the new capture');

const cover = `<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"
    width="${w}" height="${h}" viewBox="0 0 ${w} ${h}">
  <defs>
    <radialGradient id="shade" cx="0" cy="0" r="1">
      <stop stop-color="#090709" stop-opacity=".92"/>
      <stop offset=".66" stop-color="#090709" stop-opacity=".72"/>
      <stop offset="1" stop-color="#090709" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="rose" x1="0" y1="0" x2="1" y2=".6">
      <stop stop-color="#ffdec7"/><stop offset="1" stop-color="#f6afa4"/>
    </linearGradient>
  </defs>
  <image width="${w}" height="${h}" xlink:href="data:image/png;base64,${screenshot.toString('base64')}"/>
  <rect width="1530" height="507" fill="url(#shade)"/>
  <g transform="translate(88 95)">
    <path d="M0 0l13 -36 M20 0l13 -36 M40 0l13 -36" stroke="#ffc5ae" stroke-width="10"/>
    <text x="84" y="-5" font-family="Adwaita Mono,monospace" font-size="33" font-weight="600"
      letter-spacing="5" fill="#ffe2d5">HYPRLAND</text>
    <text x="-7" y="158" font-family="Adwaita Sans,sans-serif" font-size="139" letter-spacing="-6"
      font-weight="800" fill="#fffaf5">Omarchy<tspan dx="27" fill="url(#rose)">Touch</tspan></text>
  </g>
</svg>`;
execFileSync('rsvg-convert', ['-o', file('omarchy-touch.png')], {input: cover});
