{
const $ = s => document.querySelector(s), alle = s => [...document.querySelectorAll(s)];
const klemm = (x, a = 0, b = 1) => Math.min(b, Math.max(a, x));
const de = x => x.toFixed(1).replace('.', ',');
const ruhe = matchMedia('(prefers-reduced-motion:reduce)').matches;

// ---------- Handy oben: Gigabyte zählen hoch
const gb = $('#gb'), los = $('#los'), kartons = alle('.stapel img'), balken = alle('.balken i');
const zeilen = alle('.liste li').map(li => ({ von: +li.dataset.von, bis: +li.dataset.bis, b: li.querySelector('b') }));
function zeigen(a) {
  gb.textContent = de(3.1 + 28 * a);
  zeilen.forEach((z, i) => { const w = z.von + (z.bis - z.von) * a; z.b.textContent = w < .05 ? 'leer' : `${de(w)} GB`; z.b.classList.toggle('leer', w < .05); balken[i].style.width = `${w / 1.28}%`; });
  kartons.forEach((k, i) => k.classList.toggle('weg', a < [.12, .45, .78][i]));
  los.textContent = a >= 1 ? '28 GB ausgezogen' : a > 0 ? 'Zieht um …' : '28 GB rüberspielen'; los.classList.toggle('fertig', a >= 1);
}
let laeuft = false;
function abspielen() {
  if (laeuft) return; laeuft = true; let beginn = 0;
  const schritt = ms => { beginn ||= ms; const t = klemm((ms - beginn) / 2600); zeigen(t < 1 ? 1 - (1 - t) ** 2.4 : 1); if (t < 1) requestAnimationFrame(schritt); else laeuft = false; };
  requestAnimationFrame(schritt);
}
if (ruhe) zeigen(1); else { zeigen(0); new IntersectionObserver((l, o) => { if (l[0].isIntersecting) { o.disconnect(); setTimeout(abspielen, 700); } }, { threshold: .6 }).observe($('.liste')); los.addEventListener('click', abspielen); }

// ---------- Welches Gerät schaut gerade zu?
const ua = navigator.userAgent, os = /iPhone|iPad/.test(ua) ? 'iphone' : /Windows/.test(ua) ? 'windows' : /Macintosh/.test(ua) ? 'mac' : '';
const passend = os && $(`.ger[data-os=${os}]`);
if (passend) { passend.classList.add('meins'); passend.querySelector('h3').insertAdjacentHTML('beforeend', '<small>Dieses Gerät</small>'); }

// ---------- Bilder aus der App
const BILDER = [['start', 'Startseite', 'Was Platz braucht, steht oben. Reintippen und aussuchen.'], ['liste', 'Nach Größe', 'Oder nach Name und Datum. Ein Tipp aufs Bild spielt das Video ab.'], ['ziel', 'Wohin damit?', 'Stick oder Computer. Unbearbeitete Originale kommen auf Wunsch mit.'], ['laeuft', 'Rüberspielen', 'Du siehst bei jeder Datei, wie weit sie ist.'], ['verlauf', 'Verlauf', 'Mit Bildern, damit du später weißt, was wo liegt.']];
const reihe = $('#reihe');
reihe.innerHTML = BILDER.map(([d, t, u]) => `<figure><div class="g"><img src="b/${d}.jpg" alt="App-Seite ${t}" decoding="async"></div><figcaption><b>${t}</b>${u}</figcaption></figure>`).join('');
const figuren = [...reihe.children]; let orte = [], halb = 1, geplant = false;
const messen = () => { halb = reihe.clientWidth / 2; orte = figuren.map(f => f.offsetLeft + f.offsetWidth / 2); };
function kippen() {
  geplant = false; const x = reihe.scrollLeft + halb;
  figuren.forEach((f, i) => { const d = klemm((orte[i] - x) / halb, -1.2, 1.2); if (!ruhe) f.style.transform = `rotateY(${(-d * 26).toFixed(2)}deg) translateZ(${(-Math.abs(d) * 110).toFixed(1)}px)`; f.style.setProperty('--l', klemm(1 - Math.abs(d) * 2.2).toFixed(2)); });
}
const mitte = () => orte.reduce((a, o, i) => { const d = Math.abs(o - reihe.scrollLeft - halb); return d < a[0] ? [d, i] : a; }, [1e9, 0])[1];
const hin = i => reihe.scrollTo({ left: orte[klemm(i, 0, figuren.length - 1)] - halb, behavior: ruhe ? 'auto' : 'smooth' });
messen(); reihe.scrollLeft = innerWidth > 820 ? orte[1] - halb : 0; kippen();
reihe.addEventListener('scroll', () => { if (!geplant) { geplant = true; requestAnimationFrame(kippen); } }, { passive: true });
addEventListener('resize', () => { messen(); kippen(); });
figuren.forEach((f, i) => f.addEventListener('click', () => hin(i)));
$('#vor').onclick = () => hin(mitte() + 1); $('#zur').onclick = () => hin(mitte() - 1);
reihe.addEventListener('keydown', e => { const n = { ArrowRight: 1, ArrowLeft: -1 }[e.key]; if (n) { e.preventDefault(); hin(mitte() + n); } });

// ---------- Licht folgt der Maus
alle('.karte').forEach(k => k.addEventListener('pointermove', e => { const r = k.getBoundingClientRect(); k.style.setProperty('--mx', `${e.clientX - r.left}px`); k.style.setProperty('--my', `${e.clientY - r.top}px`); }));
}
