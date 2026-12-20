// Qisqa o'yin tovushlari. Fayl yuklanmaydi — tovush shu yerda hisoblanadi, shuning uchun
// kechikmaydi. Ilova lib/ui/sfx_web.dart orqali chaqiradi: btSfx.play('move', 0.3)
(function (root) {
  'use strict';

  // "Quruq tiq": juda qisqa shitir qattiq sirtning tez so'nadigan rezonanslarini uyg'otadi.
  // MODES: [chastota, kuch, so'nish (s)]; HITS: [boshlanish (s), kuch, balandlik]
  var MODES = [[1650, 1, 0.0045], [2700, 0.7, 0.003], [4300, 0.35, 0.002]];
  var HITS = {
    move: [[0, 1, 1]],
    // Urib olish: ikki dona tegib, keyin taxtaga tushadi
    capture: [[0, 0.6, 1.15], [0.06, 1, 0.86]]
  };
  var LEVEL = { move: 0.7, capture: 0.85 };

  function synth(name, rate) {
    if (!HITS[name]) name = 'move';
    var out = new Float32Array(Math.ceil(rate * 0.32));
    var seed = 11, peak = 0, i;
    HITS[name].forEach(function (h) {
      var first = Math.floor(h[0] * rate);
      var modes = MODES.map(function (m) {
        var w = 2 * Math.PI * m[0] * h[2] / rate, r = Math.exp(-1 / (m[2] * rate));
        return { a: 2 * r * Math.cos(w), b: r * r, g: m[1] * Math.sin(w), y1: 0, y2: 0 };
      });
      var soft = 0;
      for (var i = first; i < out.length; i++) {
        var t = (i - first) / rate;
        seed = seed * 16807 % 2147483647;
        var noise = (seed / 1073741823.5 - 1) * Math.exp(-t / 0.0007) * Math.min(1, t / 0.0002);
        soft += 0.9 * (noise - soft);
        var v = soft * 0.15;
        for (var k = 0; k < modes.length; k++) {
          var q = modes[k], y = q.g * soft + q.a * q.y1 - q.b * q.y2;
          q.y2 = q.y1;
          q.y1 = y;
          v += y;
        }
        out[i] += v * h[1];
      }
    });
    for (i = 0; i < out.length; i++) peak = Math.max(peak, Math.abs(out[i]));
    for (i = 0; i < out.length; i++) out[i] *= LEVEL[name] / peak;
    return out.slice(0, Math.ceil(rate * 0.16)); // qolgani jimlik
  }

  if (typeof module !== 'undefined' && module.exports) {
    module.exports = { synth: synth };
    return;
  }

  var KEY = 'bt-sfx-muted';
  var Ctx = root.AudioContext || root.webkitAudioContext;
  var ctx = null, buffers = {}, muted = false;
  try { muted = root.localStorage.getItem(KEY) === '1'; } catch (e) {}

  // Brauzer tovushga faqat foydalanuvchi ekranga tekkandan keyin ruxsat beradi
  function wake() {
    if (!Ctx || muted) return;
    try {
      if (!ctx) ctx = new Ctx();
      if (ctx.state !== 'running') ctx.resume().catch(function () {});
    } catch (e) {}
  }
  ['pointerdown', 'pointerup', 'touchend', 'click', 'keydown'].forEach(function (type) {
    root.addEventListener(type, wake, { capture: true, passive: true });
  });

  function start(name, delay) {
    var b = buffers[name];
    if (!b) {
      var data = synth(name, ctx.sampleRate);
      b = buffers[name] = ctx.createBuffer(1, data.length, ctx.sampleRate);
      b.getChannelData(0).set(data);
    }
    var src = ctx.createBufferSource();
    src.buffer = b;
    src.connect(ctx.destination);
    src.start(ctx.currentTime + Math.max(0, delay));
  }

  root.btSfx = {
    play: function (name, delay) {
      if (muted || !ctx) return;
      try {
        if (ctx.state === 'running') return start(name, delay);
        // Endi uyg'onyapti: kech qolsa chalmaymiz (eski yurishlar to'planib qolmasin)
        var asked = Date.now();
        ctx.resume().then(function () {
          var late = (Date.now() - asked) / 1000;
          if (!muted && late < 0.5) start(name, delay - late);
        }).catch(function () {});
      } catch (e) {}
    },
    isMuted: function () { return muted; },
    setMuted: function (value) {
      muted = !!value;
      try { root.localStorage.setItem(KEY, muted ? '1' : '0'); } catch (e) {}
      if (!muted) wake();
    }
  };
})(typeof window !== 'undefined' ? window : globalThis);
