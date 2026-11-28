/* billboards.js: the big double-sided boards. Artwork is painted on canvases once and shared; the two JOKACHI logos are real
   images in assets/billboards/. Lamps and faces stay bright at night. Placement is in billboardplan.js. */
/* global THREE */
import { BILLBOARDS } from './billboardplan.js';

const W = 1024, H = 512, NAVY = '#07122e', BLUE = '#0b53d6';
const font = (px, weight = 800, family = 'system-ui, sans-serif') => `${weight} ${px}px ${family}`;
function text(g, t, y, px, colour, weight, family, x = W / 2, max = W - 80) { g.font = font(px, weight, family); g.fillStyle = colour; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(t, x, y, max); }
function fill(g, a, b) { const gr = g.createLinearGradient(0, 0, W, H); gr.addColorStop(0, a); gr.addColorStop(1, b); g.fillStyle = gr; g.fillRect(0, 0, W, H); }
function fit(g, img, x, y, w, h) { if (!img) return; const k = Math.min(w / img.width, h / img.height); g.drawImage(img, x + (w - img.width * k) / 2, y + (h - img.height * k) / 2, img.width * k, img.height * k); }
const stripe = (g, c) => { g.fillStyle = c; g.fillRect(0, H - 26, W, 26); };

const ADS = {
  jokachi: (g, im) => { g.fillStyle = '#fff'; g.fillRect(0, 0, W, H); fit(g, im.jokachi, 20, 14, W - 40, H - 52); stripe(g, BLUE); },
  jkc: (g, im) => { g.fillStyle = '#fff'; g.fillRect(0, 0, W, H); fit(g, im.jkc, 30, 50, 460, 400); text(g, 'JOKACHI', 190, 112, NAVY, 900, undefined, 745, 500); text(g, 'Building a greater tomorrow', 285, 38, BLUE, 600, undefined, 745, 500); text(g, 'josaphatchilokoto.space', 372, 34, '#555d70', 600, undefined, 745, 500); stripe(g, NAVY); },
  web: g => { fill(g, NAVY, '#0a3f9e'); text(g, 'WEBSITES · APPS · BRANDING', 150, 66, '#fff', 900); text(g, 'Got an idea? Let’s build it.', 258, 52, '#9fd0ff', 600); g.fillStyle = '#fff'; g.fillRect(150, 340, 724, 96); text(g, 'josaphatchilokoto.space', 390, 52, BLUE, 800, undefined, W / 2, 680); },
  kopala: g => { fill(g, '#0d3b2e', '#a85a1e'); text(g, 'WELCOME TO', 130, 54, '#ffe7c2', 700); text(g, 'KOPALA', 278, 215, '#fff', 900); text(g, 'The city that never sleeps on its dreams', 432, 38, '#ffe7c2', 600); },
  beach: g => { fill(g, '#0a6fb0', '#17b3b0'); g.fillStyle = '#ffd36a'; g.beginPath(); g.arc(868, 112, 70, 0, 7); g.fill(); g.fillStyle = '#e8d29a'; g.fillRect(0, 400, W, 112); text(g, 'SAMFYA BEACH', 210, 116, '#fff', 900); text(g, 'Sand · Water · Canoes', 316, 54, '#e9fbff', 600); text(g, 'East of the coffee shop', 456, 44, '#5b4415', 700); },
  coffee: g => { fill(g, '#3a2216', '#7a4a2a'); text(g, 'The Daily Cup', 190, 130, '#fbe9cf', 400, '"Great Vibes", cursive'); text(g, 'FRESH COFFEE & PASTRIES', 330, 52, '#fff', 800); text(g, 'Take the coffee road', 430, 40, '#f0c489', 600); },
  mall: g => { fill(g, '#5b1236', '#c0392b'); text(g, 'RIVERDALE MALL', 190, 108, '#fff', 900); text(g, '3 floors of shopping', 316, 58, '#ffd9a0', 700); text(g, 'South-east · free parking', 426, 40, '#fff', 600); },
  grill: g => { fill(g, '#1c1c1c', '#8a2f0d'); text(g, 'KALAMBA GRILL', 200, 112, '#ffb347', 900); text(g, 'Hot off the fire', 326, 62, '#fff', 600, 'Georgia, serif'); text(g, 'Main Street', 430, 42, '#ffd9a0', 700); },
  bakery: g => { fill(g, '#ffe3ec', '#ffd29c'); text(g, 'SWEET BAKERY', 200, 112, '#7a2848', 900); text(g, 'Bread · Cakes · Smiles', 326, 58, '#7a4a2a', 700); text(g, 'Main Street', 430, 42, '#7a2848', 700); },
  grocery: g => { fill(g, '#0f6b3a', '#5fb343'); text(g, 'FRESH GROCERY', 200, 108, '#fff', 900); text(g, 'From the fields to your table', 326, 52, '#f3ffd9', 600); text(g, 'Town centre', 430, 42, '#fff', 700); }
};

export function createBillboards({ scene, terrainH, colliders }) {
  const group = new THREE.Group(); group.name = 'billboards'; scene.add(group);
  const im = {}, painted = {};
  const make = id => {
    if (painted[id]) return painted[id];
    const c = document.createElement('canvas'); c.width = W; c.height = H;
    const t = new THREE.CanvasTexture(c); t.encoding = THREE.sRGBEncoding; t.anisotropy = 8;
    const draw = () => { const g = c.getContext('2d'); g.clearRect(0, 0, W, H); ADS[id](g, im); t.needsUpdate = true; };
    draw();
    return (painted[id] = { draw, mat: new THREE.MeshBasicMaterial({ map: t }) });
  };
  const steel = new THREE.MeshLambertMaterial({ color: 0x2b303a }), lamp = new THREE.MeshBasicMaterial({ color: 0x777468 });
  const boards = BILLBOARDS.map(([x, z, rot, w, front, backAd]) => {
    const h = w / 2, lift = w >= 11 ? 5 : 3.6, b = new THREE.Group(), c = Math.cos(rot), s = Math.sin(rot);
    /* the posts reach down to the lowest ground under the board */
    const half = w * 0.32, ends = [-half, half].map(lx => terrainH(x + lx * c, z - lx * s)), y = Math.max(terrainH(x, z), ...ends);
    b.position.set(x, y, z); b.rotation.y = rot; group.add(b);
    const box = (m, bw, bh, bd, px, py, pz) => { const o = new THREE.Mesh(new THREE.BoxGeometry(bw, bh, bd), m); o.position.set(px, py, pz); o.castShadow = true; b.add(o); return o; };
    [-half, half].forEach((lx, i) => {
      const drop = y - ends[i] + 0.3;
      box(steel, 0.35, lift + drop, 0.35, lx, (lift - drop) / 2, 0);
      colliders.push({ x0: x + lx * c - 0.25, x1: x + lx * c + 0.25, z0: z - lx * s - 0.25, z1: z - lx * s + 0.25 });
    });
    box(steel, w + 0.35, h + 0.35, 0.3, 0, lift + h / 2, 0);
    [[front, 1], [backAd, -1]].forEach(([id, side]) => {
      const face = new THREE.Mesh(new THREE.PlaneGeometry(w, h), make(id).mat);
      face.position.set(0, lift + h / 2, side * 0.17); if (side < 0) face.rotation.y = Math.PI; b.add(face);
      [-0.3, 0, 0.3].forEach(k => { box(steel, 0.06, 0.06, 0.7, k * w, lift + h + 0.24, side * 0.45); box(lamp, 0.45, 0.14, 0.22, k * w, lift + h + 0.24, side * 0.82); });
    });
    return b;
  });
  /* the logos arrive a moment later; repaint the boards that use them */
  ['jokachi', 'jkc'].forEach(k => { const i = new Image(); i.onload = () => { im[k] = i; Object.keys(painted).forEach(id => painted[id].draw()); }; i.src = 'assets/billboards/' + k + '.webp'; });

  return {
    group,
    setNight(n) { Object.values(painted).forEach(p => p.mat.color.setScalar(1 - 0.08 * n)); lamp.color.setRGB(0.47 + 0.53 * n, 0.45 + 0.5 * n, 0.4 + 0.3 * n); },
    update(cam) { for (const b of boards) b.visible = Math.hypot(cam.x - b.position.x, cam.z - b.position.z) < 300; }
  };
}
