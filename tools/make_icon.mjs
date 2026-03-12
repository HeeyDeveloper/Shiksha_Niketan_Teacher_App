// Creates padded adaptive icon foreground and splash image from logo1.jpg
// Uses jimp (pure-JS, no native bindings needed)

import { Jimp } from 'jimp';
import path from 'path';
import { fileURLToPath } from 'url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const BASE      = path.join(__dirname, '..');
const SRC       = path.join(BASE, 'assets', 'logo1.jpg');

// ── Adaptive icon foreground ─────────────────────────────────────────────
// Android clips the foreground with a 66% safe-zone mask.
// We place the logo at 60% of a 1024×1024 canvas (dark bg) so no shape ever clips it.
const CANVAS = 1024;
const LOGO_SIZE = Math.round(CANVAS * 0.60); // 614 px
const OFFSET    = Math.round((CANVAS - LOGO_SIZE) / 2);

const logo = await Jimp.read(SRC);
logo.resize({ w: LOGO_SIZE, h: LOGO_SIZE });

const iconCanvas = new Jimp({ width: CANVAS, height: CANVAS, color: 0x0F0A09FF });
iconCanvas.composite(logo, OFFSET, OFFSET);
await iconCanvas.write(path.join(BASE, 'assets', 'icon_fg.png'));
console.log('✅  Saved assets/icon_fg.png  (1024×1024, logo at 60% safe zone)');

// ── Splash image ─────────────────────────────────────────────────────────
// flutter_native_splash recommended size is 200-288 px
const splash = await Jimp.read(SRC);
splash.resize({ w: 288, h: 288 });
await splash.write(path.join(BASE, 'assets', 'logo_splash.png'));
console.log('✅  Saved assets/logo_splash.png  (288×288)');
