#!/usr/bin/env node
/*
 * Generates the original Pocket Chess piece set.
 * Six Staunton-inspired silhouettes are drawn once as SVG, then rendered in two
 * palettes ("classic" ivory/ebony and "gilded" cream-gold/onyx). Each piece is
 * exported at 512x512 with transparency for both the app and the Safari client.
 */
const fs = require('fs');
const path = require('path');

let Resvg;
try {
  ({ Resvg } = require('../build/arttools/node_modules/@resvg/resvg-js'));
} catch (err) {
  try {
    ({ Resvg } = require('@resvg/resvg-js'));
  } catch (err2) {
    console.error('Install @resvg/resvg-js first: npm install @resvg/resvg-js in build/arttools');
    process.exit(1);
  }
}

const ROOT = path.resolve(__dirname, '..');
const WEB_DIR = path.join(ROOT, 'WebAssets', 'pieces');
const ASSET_ROOT = path.join(ROOT, 'PocketChess', 'Resources', 'Assets.xcassets', 'Pieces');
fs.mkdirSync(WEB_DIR, { recursive: true });
fs.mkdirSync(ASSET_ROOT, { recursive: true });

const PALETTES = {
  classic: {
    w: {
      body: ['#FFFEF9', '#F7ECD8', '#E2CDAE', '#BFA484'],
      stroke: '#3B2B1D', rim: '#FFFFFF', shade: '#9C8160',
      accent: ['#E6C37D', '#B68A45', '#7D5C2B'], accentStroke: '#64481F',
      jewel: '#A67A36', eye: '#2A1B10', glow: '#FFF7DE',
    },
    b: {
      body: ['#757784', '#42434D', '#24242B', '#0B0B0E'],
      stroke: '#050507', rim: '#B9BCCB', shade: '#000000',
      accent: ['#F1D28D', '#D1A34F', '#8A6328'], accentStroke: '#4A3311',
      jewel: '#E0B35E', eye: '#E9D9B7', glow: '#D9DCEA',
    },
  },
  gilded: {
    w: {
      body: ['#FFF9E8', '#F6DE9F', '#DDB862', '#B4873D'],
      stroke: '#563B17', rim: '#FFF9E3', shade: '#8E672C',
      accent: ['#8E652B', '#6B491C', '#3F2A0E'], accentStroke: '#3F2A0E',
      jewel: '#7A4F1D', eye: '#3B2510', glow: '#FFF2C8',
    },
    b: {
      body: ['#6A5942', '#3A2E20', '#1D1610', '#080605'],
      stroke: '#030202', rim: '#D8B26C', shade: '#000000',
      accent: ['#FFE5A6', '#E3B45F', '#94682A'], accentStroke: '#5E3F16',
      jewel: '#F1C66D', eye: '#F5E3B8', glow: '#E8C681',
    },
  },
};

function defs(p) {
  const g = (id, cols, x1 = 0, y1 = 0, x2 = 1, y2 = 1) => `
    <linearGradient id="${id}" x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}">
      <stop offset="0" stop-color="${cols[0]}"/>
      <stop offset="0.42" stop-color="${cols[1]}"/>
      <stop offset="0.78" stop-color="${cols[2]}"/>
      <stop offset="1" stop-color="${cols[3]}"/>
    </linearGradient>`;
  return `<defs>
    ${g('body', p.body, 0.12, 0, 0.9, 1)}
    ${g('bodySoft', [p.body[0], p.body[1], p.body[2], p.body[2]], 0.2, 0, 0.85, 1)}
    ${g('accent', p.accent, 0, 0, 1, 1)}
    <radialGradient id="orb" cx="0.35" cy="0.3" r="0.8">
      <stop offset="0" stop-color="${p.rim}"/>
      <stop offset="0.55" stop-color="${p.body[1]}"/>
      <stop offset="1" stop-color="${p.body[2]}"/>
    </radialGradient>
    <linearGradient id="shine" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="${p.rim}" stop-opacity="0.8"/>
      <stop offset="1" stop-color="${p.rim}" stop-opacity="0"/>
    </linearGradient>
    <filter id="blur6" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="6"/></filter>
    <filter id="blur2" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="2"/></filter>
  </defs>`;
}

// Shared pedestal. Draw after the body so it sits in front.
function base(p, scale = 1) {
  return `<g transform="translate(256 462) scale(${scale}) translate(-256 -462)">
    <ellipse cx="256" cy="461" rx="126" ry="21" fill="#000" opacity="0.28" filter="url(#blur6)"/>
    <path d="M148 431 C148 414 178 408 208 416 C236 422 276 422 304 416 C334 408 364 414 364 431 L383 446 C391 453 385 462 372 464 L140 464 C127 462 121 453 129 446 Z"
      fill="url(#body)" stroke="${p.stroke}" stroke-width="5" stroke-linejoin="round"/>
    <path d="M152 431 C190 440 322 440 360 431" fill="none" stroke="url(#accent)" stroke-width="5.5" opacity="0.9" stroke-linecap="round"/>
    <path d="M145 449 C195 459 317 459 367 449" fill="none" stroke="${p.stroke}" stroke-width="2.5" opacity="0.35" stroke-linecap="round"/>
    <path d="M176 421 C214 428 298 428 336 421" fill="none" stroke="url(#shine)" stroke-width="6" opacity="0.55" stroke-linecap="round"/>
  </g>`;
}

function softShadow(cx, cy, rx, ry) {
  return `<ellipse cx="${cx}" cy="${cy}" rx="${rx}" ry="${ry}" fill="#000" opacity="0.22" filter="url(#blur6)"/>`;
}

function pawn(p) {
  return `
    ${softShadow(256, 458, 102, 17)}
    <path d="M222 408 C214 372 226 324 244 292 C232 278 226 262 226 246 C226 220 240 228 256 228 C272 228 286 220 286 246 C286 262 280 278 268 292 C286 324 298 372 290 408 Z"
      fill="url(#body)" stroke="${p.stroke}" stroke-width="5" stroke-linejoin="round"/>
    <path d="M240 318 C236 350 233 380 235 404" fill="none" stroke="url(#shine)" stroke-width="11" opacity="0.65" stroke-linecap="round"/>
    <path d="M278 306 C286 342 292 376 288 405 C282 372 274 338 266 310 Z" fill="${p.shade}" opacity="0.35"/>
    <ellipse cx="256" cy="224" rx="58" ry="18" fill="url(#bodySoft)" stroke="${p.stroke}" stroke-width="5"/>
    <path d="M213 221 C232 227 280 227 299 221" fill="none" stroke="url(#accent)" stroke-width="4.5" stroke-linecap="round"/>
    <circle cx="256" cy="158" r="61" fill="url(#orb)" stroke="${p.stroke}" stroke-width="5"/>
    <ellipse cx="235" cy="136" rx="20" ry="14" fill="${p.rim}" opacity="0.55" transform="rotate(-28 235 136)" filter="url(#blur2)"/>
    <path d="M296 182 C306 196 302 210 288 218" fill="none" stroke="${p.shade}" stroke-width="8" opacity="0.28" stroke-linecap="round"/>
    ${base(p, 0.86)}
  `;
}

function rook(p) {
  return `
    ${softShadow(256, 458, 112, 18)}
    <path d="M190 160 V82 H218 V106 H240 V82 H272 V106 H294 V82 H322 V160 Z"
      fill="url(#body)" stroke="${p.stroke}" stroke-width="5" stroke-linejoin="round"/>
    <path d="M196 88 H212 V108" fill="none" stroke="url(#shine)" stroke-width="5" opacity="0.65" stroke-linecap="round"/>
    <path d="M178 160 H334 L346 181 C347 192 331 197 316 197 H196 C181 197 165 192 166 181 Z"
      fill="url(#bodySoft)" stroke="${p.stroke}" stroke-width="5" stroke-linejoin="round"/>
    <path d="M176 180 C207 188 305 188 336 180" fill="none" stroke="url(#accent)" stroke-width="4.5" stroke-linecap="round"/>
    <path d="M204 197 C214 244 214 326 194 408 H318 C298 326 298 244 308 197 Z"
      fill="url(#body)" stroke="${p.stroke}" stroke-width="5" stroke-linejoin="round"/>
    <path d="M222 204 C228 250 226 326 212 398" fill="none" stroke="url(#shine)" stroke-width="13" opacity="0.62" stroke-linecap="round"/>
    <path d="M288 200 C292 258 286 336 300 404 C304 350 302 260 296 200 Z" fill="${p.shade}" opacity="0.35"/>
    <g stroke="${p.stroke}" stroke-width="3" opacity="0.28" fill="none">
      <path d="M208 244 H304"/><path d="M208 296 H304"/><path d="M204 348 H308"/>
      <path d="M256 202 V244"/><path d="M236 246 V295"/><path d="M276 247 V295"/>
      <path d="M256 298 V346"/><path d="M226 350 V396"/>
    </g>
    <ellipse cx="256" cy="198" rx="64" ry="13" fill="url(#bodySoft)" stroke="${p.stroke}" stroke-width="4.5"/>
    ${base(p, 1.0)}
  `;
}

function knight(p) {
  return `
    ${softShadow(256, 458, 110, 18)}
    <path d="M198 412
      C178 374 170 332 158 292
      C150 266 128 260 108 246
      C88 232 82 208 96 192
      C112 174 142 178 168 168
      C180 152 178 128 186 104
      C190 86 198 70 208 56
      C216 76 220 96 222 118
      C236 96 248 78 260 68
      C260 96 258 122 252 144
      C294 152 334 190 358 250
      C380 304 372 358 348 412 Z"
      fill="url(#body)" stroke="${p.stroke}" stroke-width="5.5" stroke-linejoin="round"/>
    <path d="M194 104 C190 130 194 154 184 176 C176 194 164 208 150 224 C170 210 194 192 204 168 C212 148 204 124 194 104 Z"
      fill="url(#shine)" opacity="0.5"/>
    <path d="M252 144 C292 154 328 190 350 246 C368 294 366 340 350 384 C346 336 334 288 312 246 C292 208 270 184 238 166 Z"
      fill="${p.shade}" opacity="0.4"/>
    <g fill="none" stroke="${p.stroke}" stroke-width="4.5" opacity="0.5" stroke-linecap="round">
      <path d="M262 152 C300 168 332 206 348 252"/>
      <path d="M254 164 C290 184 318 222 334 264"/>
      <path d="M248 180 C278 202 302 236 316 274"/>
      <path d="M318 138 C340 158 354 180 366 206"/>
    </g>
    <path d="M118 208 C128 198 144 194 158 198" fill="none" stroke="${p.stroke}" stroke-width="3" opacity="0.35"/>
    <path d="M96 226 C110 230 126 230 140 226" fill="none" stroke="${p.stroke}" stroke-width="4" opacity="0.75" stroke-linecap="round"/>
    <ellipse cx="116" cy="208" rx="6.5" ry="4" fill="${p.stroke}" opacity="0.7" transform="rotate(-20 116 208)"/>
    <path d="M212 150 C200 144 190 145 182 152 C190 160 204 162 214 158 Z" fill="${p.eye}" stroke="${p.stroke}" stroke-width="2.5"/>
    <circle cx="198" cy="152" r="3" fill="${p.glow}"/>
    <path d="M202 110 C206 124 208 138 206 146" fill="none" stroke="${p.stroke}" stroke-width="3" opacity="0.35" stroke-linecap="round"/>
    <path d="M226 244 C244 270 250 302 244 334" fill="none" stroke="url(#shine)" stroke-width="10" opacity="0.35" stroke-linecap="round"/>
    <ellipse cx="256" cy="405" rx="76" ry="14" fill="url(#bodySoft)" stroke="${p.stroke}" stroke-width="4.5"/>
    <path d="M192 405 C226 414 286 414 320 405" fill="none" stroke="url(#accent)" stroke-width="4.5" stroke-linecap="round"/>
    ${base(p, 0.96)}
  `;
}

function bishop(p) {
  return `
    ${softShadow(256, 458, 100, 17)}
    <path d="M222 408 C216 362 228 298 244 244 C230 232 226 212 234 194 H278 C286 212 282 232 268 244 C284 298 296 362 290 408 Z"
      fill="url(#body)" stroke="${p.stroke}" stroke-width="5" stroke-linejoin="round"/>
    <path d="M238 252 C230 300 226 354 232 397" fill="none" stroke="url(#shine)" stroke-width="12" opacity="0.65" stroke-linecap="round"/>
    <path d="M280 254 C290 300 293 354 286 399 C282 354 272 302 262 264 Z" fill="${p.shade}" opacity="0.35"/>
    <path d="M256 78 C224 112 204 150 210 190 C214 218 232 236 256 242 C280 236 298 218 302 190 C308 150 288 112 256 78 Z"
      fill="url(#body)" stroke="${p.stroke}" stroke-width="5.5" stroke-linejoin="round"/>
    <path d="M256 92 C236 118 222 148 222 176 C232 178 240 170 248 156 C256 138 260 116 256 92 Z"
      fill="${p.rim}" opacity="0.5"/>
    <path d="M292 148 L242 184" fill="none" stroke="${p.stroke}" stroke-width="10" stroke-linecap="round"/>
    <path d="M291 146 L241 182" fill="none" stroke="url(#shine)" stroke-width="3" opacity="0.45" stroke-linecap="round"/>
    <path d="M288 204 C282 220 270 230 256 235" fill="none" stroke="${p.shade}" stroke-width="6" opacity="0.3" stroke-linecap="round"/>
    <circle cx="256" cy="63" r="20" fill="url(#orb)" stroke="${p.stroke}" stroke-width="5"/>
    <circle cx="249" cy="56" r="6" fill="${p.rim}" opacity="0.7"/>
    <ellipse cx="256" cy="242" rx="58" ry="17" fill="url(#bodySoft)" stroke="${p.stroke}" stroke-width="5"/>
    <path d="M204 242 C224 250 288 250 308 242" fill="none" stroke="url(#accent)" stroke-width="5" stroke-linecap="round"/>
    <ellipse cx="256" cy="194" rx="46" ry="12" fill="url(#bodySoft)" stroke="${p.stroke}" stroke-width="4.5"/>
    ${base(p, 0.95)}
  `;
}

function queen(p) {
  const balls = [[154, 148, 16], [212, 96, 15], [256, 72, 17], [300, 96, 15], [358, 148, 16]];
  return `
    ${softShadow(256, 458, 110, 18)}
    <path d="M216 408 C214 360 232 322 240 288 H272 C280 322 298 360 296 408 Z"
      fill="url(#body)" stroke="${p.stroke}" stroke-width="5" stroke-linejoin="round"/>
    <path d="M238 296 C228 334 224 374 228 402" fill="none" stroke="url(#shine)" stroke-width="11" opacity="0.6" stroke-linecap="round"/>
    <path d="M276 298 C284 334 286 372 282 402 C280 360 270 330 262 304 Z" fill="${p.shade}" opacity="0.35"/>
    <path d="M184 286
      C166 250 150 202 154 146
      C178 166 196 196 208 230
      C200 186 204 132 216 98
      C230 138 240 188 244 234
      C248 184 252 120 256 78
      C262 120 266 184 270 234
      C276 188 286 138 300 98
      C310 132 314 186 306 230
      C318 198 336 166 358 146
      C362 202 346 250 328 286
      C300 300 212 300 184 286 Z"
      fill="url(#body)" stroke="${p.stroke}" stroke-width="5.5" stroke-linejoin="round"/>
    <path d="M194 264 C210 218 218 164 220 128 C228 180 226 232 216 274 Z" fill="${p.rim}" opacity="0.45"/>
    <path d="M244 272 C248 218 252 154 256 112 C258 162 258 222 256 276 Z" fill="${p.rim}" opacity="0.35"/>
    <path d="M294 274 C300 230 302 186 302 156 C304 196 296 242 280 278 Z" fill="${p.shade}" opacity="0.3"/>
    ${balls.map(([x, y, r]) => `<circle cx="${x}" cy="${y}" r="${r}" fill="url(#orb)" stroke="${p.stroke}" stroke-width="4.5"/><circle cx="${x - r * 0.3}" cy="${y - r * 0.3}" r="${r * 0.28}" fill="${p.rim}" opacity="0.75"/>`).join('\n    ')}
    <path d="M188 284 C216 294 296 294 324 284"
      fill="none" stroke="url(#bodySoft)" stroke-width="22" stroke-linecap="round"/>
    <path d="M186 285 C216 296 296 296 326 285" fill="none" stroke="${p.stroke}" stroke-width="5" stroke-linecap="round" opacity="0.8"/>
    <ellipse cx="256" cy="294" rx="68" ry="17" fill="url(#bodySoft)" stroke="${p.stroke}" stroke-width="5"/>
    <path d="M194 290 C226 301 286 301 318 290" fill="none" stroke="url(#accent)" stroke-width="6" stroke-linecap="round"/>
    <g fill="url(#accent)" stroke="${p.accentStroke}" stroke-width="1.5">
      <circle cx="218" cy="304" r="5"/><circle cx="238" cy="310" r="5"/><circle cx="256" cy="312" r="5.5"/>
      <circle cx="274" cy="310" r="5"/><circle cx="294" cy="304" r="5"/>
    </g>
    ${base(p, 1.0)}
  `;
}

function king(p) {
  return `
    ${softShadow(256, 458, 112, 18)}
    <path d="M214 408 C210 356 226 318 236 292 H276 C286 318 302 356 298 408 Z"
      fill="url(#body)" stroke="${p.stroke}" stroke-width="5" stroke-linejoin="round"/>
    <path d="M236 300 C226 338 222 376 228 404" fill="none" stroke="url(#shine)" stroke-width="12" opacity="0.62" stroke-linecap="round"/>
    <path d="M278 300 C288 338 290 376 284 404 C280 364 270 332 260 304 Z" fill="${p.shade}" opacity="0.35"/>
    <path d="M190 240 C178 204 196 174 218 162 C222 150 232 142 242 138 C248 128 252 118 256 108 C260 118 264 128 270 138 C280 142 290 150 294 162 C316 174 334 204 322 240 Z"
      fill="url(#body)" stroke="${p.stroke}" stroke-width="5.5" stroke-linejoin="round"/>
    <path d="M202 226 C202 198 216 180 232 170" fill="none" stroke="${p.rim}" stroke-width="10" opacity="0.55" stroke-linecap="round"/>
    <path d="M302 172 C318 188 324 210 318 230" fill="none" stroke="${p.shade}" stroke-width="7" opacity="0.3" stroke-linecap="round"/>
    <circle cx="256" cy="116" r="22" fill="url(#orb)" stroke="${p.stroke}" stroke-width="5"/>
    <path d="M246 42 C246 34 266 34 266 42 V62 H292 C300 62 300 82 292 82 H266 V126 C266 134 246 134 246 126 V82 H220 C212 82 212 62 220 62 H246 Z"
      fill="url(#orb)" stroke="${p.stroke}" stroke-width="5.5" stroke-linejoin="round"/>
    <path d="M225 69 H253 M252 46 V111" fill="none" stroke="${p.rim}" stroke-width="3.5" opacity="0.6" stroke-linecap="round"/>
    <path d="M188 240 C222 252 290 252 324 240 L334 282 C294 298 218 298 178 282 Z"
      fill="url(#bodySoft)" stroke="${p.stroke}" stroke-width="5.5" stroke-linejoin="round"/>
    <path d="M188 263 C226 275 286 275 324 263" fill="none" stroke="url(#accent)" stroke-width="9" stroke-linecap="round"/>
    <path d="M184 279 C224 292 290 292 330 279" fill="none" stroke="url(#shine)" stroke-width="3.5" opacity="0.5" stroke-linecap="round"/>
    <g fill="url(#accent)" stroke="${p.accentStroke}" stroke-width="1.5">
      <circle cx="206" cy="253" r="4.5"/><circle cx="230" cy="258" r="4.5"/><circle cx="256" cy="260" r="5"/>
      <circle cx="282" cy="258" r="4.5"/><circle cx="306" cy="253" r="4.5"/>
    </g>
    ${base(p, 1.0)}
  `;
}

const SHAPES = { K: king, Q: queen, R: rook, B: bishop, N: knight, P: pawn };

function renderPiece(theme, color, kind) {
  const p = PALETTES[theme][color];
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
    ${defs(p)}
    ${SHAPES[kind](p)}
  </svg>`;
  const resvg = new Resvg(svg, { fitTo: { mode: 'width', value: 512 }, background: 'rgba(0,0,0,0)' });
  return resvg.render().asPng();
}

function writeImageset(name, png) {
  const dir = path.join(ASSET_ROOT, `${name}.imageset`);
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, `${name}.png`), png);
  fs.writeFileSync(path.join(dir, 'Contents.json'), JSON.stringify({
    images: [{ filename: `${name}.png`, idiom: 'universal', scale: '1x' }],
    info: { author: 'xcode', version: 1 },
  }, null, 2) + '\n');
}

let count = 0;
for (const theme of Object.keys(PALETTES)) {
  for (const color of ['w', 'b']) {
    for (const kind of ['K', 'Q', 'R', 'B', 'N', 'P']) {
      const png = renderPiece(theme, color, kind);
      const name = `piece_${theme}_${color}${kind}`;
      fs.writeFileSync(path.join(WEB_DIR, `${name}.png`), png);
      writeImageset(name, png);
      count++;
    }
  }
}
// A convenience copy of the classic ivory/ebony set for the browser client.
for (const color of ['w', 'b']) {
  for (const kind of ['K', 'Q', 'R', 'B', 'N', 'P']) {
    fs.copyFileSync(path.join(WEB_DIR, `piece_classic_${color}${kind}.png`), path.join(WEB_DIR, `piece_${color}${kind}.png`));
  }
}
fs.writeFileSync(path.join(ASSET_ROOT, 'Contents.json'), JSON.stringify({
  info: { author: 'xcode', version: 1 },
  properties: { 'provides-namespace': false },
}, null, 2) + '\n');
console.log(`Rendered ${count} piece PNGs.`);
