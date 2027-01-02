/* ===========================================================================
   STRIDE INTERVALS
   ---------------------------------------------------------------------------
   Intervals and the favourite workout, for every interface but Original, which
   came first and has its own. What to ask, what to say and when to say it live
   here once. What it looks like belongs to each interface: it lends its own
   cards and buttons, and sets the --iv variables and the place of .iv-live in
   its own stylesheet.

   Kotlin owns the programs, the limits and everybody's own numbers. This edits
   a copy and hands it back at BEGIN.

   One call, at the end of an interface's script:

     STRIDE_INTERVALS.attach({
       flow:  the interface's STRIDE.flow,
       card:  class of a big choice,   chosen: class that marks the picked one,
       btn:   class of a small button,
       keep:  class of the favourite button on the summary, when not DONE's own,
       warm:  id of the line under the warm-up clock, when not warmNote,
       meta:  id of a line that counts stretches in the warm-up, if there is one,
       clock: optional (el, text, hot) for an interface that draws its digits
     });

   Chromium 51, on Android 7: no `inset`, no grid, no flexbox `gap`, no `??`.
   =========================================================================== */
(function (global) {
'use strict';
var STRIDE = global.STRIDE, $ = STRIDE.$, tap = STRIDE.tap, mmss = STRIDE.mmss;

var CSS =
'.iv-h{position:absolute;left:0;top:44px;width:1280px;text-align:center;font-size:46px;line-height:54px;font-weight:var(--iv-big,800);color:var(--iv-ink);text-shadow:var(--iv-shadow,none)}' +
'.iv-row{position:absolute;left:36px;width:1208px;display:flex;justify-content:center}' +
'.iv-row>*{flex:1;margin:0 8px;min-width:0}' +
/* which kind */
'#ivKinds{top:176px}' +
'#ivKinds button{height:330px;padding:26px 14px 0;text-align:center}' +
'#ivKinds svg{position:static;display:block;width:150px;height:96px;margin:10px auto 20px}' +
'.iv-n{display:block;font-size:30px;line-height:36px;font-weight:var(--iv-big,800);white-space:nowrap}' +
'.iv-d{display:block;margin-top:10px;font-size:20px;line-height:26px;font-weight:var(--iv-text,500);opacity:.85}' +
/* the top speed, and the tuning */
'.iv-tune{position:absolute;left:20px;width:1240px;display:flex;flex-wrap:wrap;justify-content:center}' +
'.iv-t{width:200px;margin:0 2px 14px;text-align:center;color:var(--iv-ink);text-shadow:var(--iv-shadow,none)}' +
'.iv-t .k{font-size:19px;line-height:24px;font-weight:var(--iv-text,600);color:var(--iv-dim);white-space:nowrap}' +
'.iv-t .v{height:54px;margin:2px 0 6px;font-size:46px;line-height:54px;font-weight:var(--iv-big,800);font-family:var(--iv-num,inherit);font-variant-numeric:tabular-nums;white-space:nowrap}' +
'.iv-t .v small{margin-left:5px;line-height:1;font-size:20px;font-weight:var(--iv-text,600);color:var(--iv-dim)}' +
'.iv-t .b{display:flex;justify-content:center}' +
'.iv-t .b button{flex:none;width:84px;height:68px;margin:0 5px;padding:0;font-size:36px;line-height:60px;text-align:center;text-shadow:none}' +
'#ivTop .iv-tune{top:200px}' +
'#ivTop .iv-t{width:460px}' +
'#ivTop .k{display:none}' +
'#ivTop .v{height:150px;font-size:130px;line-height:150px;margin-bottom:20px}' +
'#ivTop .v small{font-size:36px}' +
'#ivTop .b button{width:150px;height:100px;font-size:50px;line-height:92px;margin:0 12px}' +
'#ivPlans{top:120px}' +
'#ivPlans button{max-width:330px;height:168px;padding:0;text-align:left;overflow:hidden}' +
'#ivPlans .iv-n{position:absolute;left:20px;top:16px;font-size:25px;line-height:30px}' +
'#ivPlans .iv-d{position:absolute;left:20px;top:50px;margin:0;font-size:18px;line-height:23px;white-space:nowrap}' +
'#ivPlans svg{position:absolute;left:20px;right:auto;bottom:16px;top:auto;width:calc(100% - 40px);height:34px;opacity:1}' +
'#ivDrive{top:112px}' +
'#ivDrive button{flex:none;width:230px;height:76px;padding:0;font-size:25px;line-height:72px;text-align:center}' +
'#ivTune{top:318px}' +
'#ivSet.byhand #ivTune{top:200px}' +
'#ivSet.byhand .iv-t{width:380px}' +
'#ivSet.byhand .v{height:110px;font-size:96px;line-height:110px}' +
'#ivSet.byhand .b button{width:120px;height:90px;line-height:82px}' +
'#ivSet.bypulse #ivTune{top:200px}' +
'#ivSet.bypulse .iv-t{width:270px;margin-bottom:10px}' +
'.iv-note{position:absolute;left:80px;top:506px;width:1120px;text-align:center;font-size:22px;line-height:30px;font-weight:var(--iv-text,600);color:var(--iv-ink);text-shadow:var(--iv-shadow,none)}' +
'.iv-note b{color:var(--iv-hot)}' +
'#ivTop .iv-note{top:520px}' +
'#ivSet.byhand .iv-note{top:516px}' +
'#ivSet.bypulse .iv-note{top:544px}' +
'#ivPulse{position:absolute;left:330px;top:694px;width:580px;text-align:center;font-size:27px;line-height:36px;font-weight:var(--iv-big,800);color:var(--iv-hot);text-shadow:var(--iv-shadow,none)}' +
'#ivPulse.ok{color:var(--iv-ok,var(--iv-cool));font-size:44px}' +
'#btnBegin.iv-wait{opacity:.4}' +
/* the favourite: one tap on the first question */
'#ivFav{position:absolute;left:190px;width:900px;height:96px;display:none}' +
'#stControl.fav #ivFav{display:flex}' +
'#ivStar{flex:none;width:100px;height:96px;margin-right:14px;padding:0;font-size:46px;line-height:88px;text-align:center}' +
'#ivFavGo{flex:1;min-width:0;height:96px;padding:0 30px;display:flex;align-items:center;text-align:left}' +
'#ivFavGo .w{flex:1;min-width:0}' +
'#ivFavGo .iv-n,#ivFavGo .iv-d{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}' +
'#ivFavGo .iv-n{font-size:28px;line-height:34px}' +
'#ivFavGo .iv-d{margin-top:2px;font-size:20px;line-height:26px}' +
'#ivFavGo .iv-go{flex:none;margin-left:20px;font-size:22px;letter-spacing:.08em}' +
'#ivFav.off #ivFavGo{opacity:.6}' +
/* live: read at a run, without glasses */
'.iv-live{position:absolute;left:310px;top:64px;width:660px;display:none;text-align:center;color:var(--iv-ink);pointer-events:none;z-index:3;text-shadow:var(--iv-shadow,none)}' +
'body.iv .iv-live{display:block}' +
'.iv-live .p{font-size:54px;line-height:60px;font-weight:var(--iv-big,800);color:var(--iv-cool);white-space:nowrap}' +
'.iv-live .c{font-size:172px;line-height:170px;font-weight:var(--iv-clock,800);font-family:var(--iv-num,inherit);letter-spacing:-.03em;font-variant-numeric:tabular-nums}' +
'.iv-live .r{margin-top:6px;font-size:32px;line-height:38px;font-weight:var(--iv-text,600);color:var(--iv-dim)}' +
'.iv-live .x{margin-top:16px;font-size:40px;line-height:48px;font-weight:var(--iv-big,800)}' +
'.iv-live.work .p{color:var(--iv-hot)}' +
'.iv-live.count .c,.iv-live.count .x{color:var(--iv-cool)}' +
'.iv-live.count.up .c,.iv-live.count.up .x{color:var(--iv-hot)}' +
'.iv-live .keys{display:none;justify-content:center;margin-top:14px;pointer-events:auto;text-shadow:none}' +
'.iv-live.byhand .keys,.iv-live.offer .keys{display:flex}' +
'.iv-live.byhand .x,.iv-live.offer .x{display:none}' +
'.iv-live .keys button{flex:none;width:290px;height:112px;margin:0 9px;padding:0;border-radius:var(--iv-round,20px);border:3px solid var(--iv-dim);background:var(--iv-key,transparent);color:var(--iv-dim);text-align:center;font-size:36px;line-height:42px;font-weight:var(--iv-big,800)}' +
'.iv-live .keys small{display:block;font-size:25px;line-height:30px;font-weight:var(--iv-text,600)}' +
'.iv-live .keys .hot{border-color:var(--iv-hot);background:var(--iv-hot);color:var(--iv-on)}' +
'.iv-live .keys .cool{border-color:var(--iv-cool);background:var(--iv-cool);color:var(--iv-on)}' +
'.iv-live .keys .down{filter:brightness(1.25)}' +
'#ivTry,.iv-live.offer #ivWork,.iv-live.offer #ivEasy{display:none}' +
'.iv-live.offer #ivTry{display:block;width:520px}' +
'body.iv #suggest{display:none}' +
'#ivKeep{display:none}' +
'#ivKeep.show{display:block}';

/* Line drawings in the two colours an interface gives to work and recovery. */
var HOT = 'stroke="var(--iv-hot)"', COOL = 'stroke="var(--iv-cool)"';
function art(d) { return '<svg viewBox="0 0 186 104" fill="none" stroke-width="7" stroke-linecap="round" stroke-linejoin="round">' + d + '</svg>'; }
var KINDS = [
  ['speed', 'Speed', 'the belt changes speed for you',
    '<path d="M43 88A56 56 0 1 1 143 88" ' + COOL + '/><path d="M43 88A56 56 0 0 1 121 14" ' + HOT + '/><path d="M93 62L117 36" ' + HOT + '/>'],
  ['hills', 'Hills', 'the deck climbs, you set the speed',
    '<path d="M10 84H34L58 32H76L100 84H112L136 32H152L176 84" ' + COOL + '/>'],
  ['both', 'Both', 'faster and steeper together',
    '<path d="M10 92H34L58 46H76L100 92H112L136 46H152L176 92" ' + COOL + '/>' +
    '<path d="M54 8L66 18L54 28M70 8L82 18L70 28M131 8L143 18L131 28M147 8L159 18L147 28" ' + HOT + '/>'],
  ['open', 'Open', 'you press for every change',
    '<circle cx="93" cy="52" r="44" ' + HOT + '/><circle cx="93" cy="52" r="24" ' + COOL + '/>'],
  ['heart', 'Heart rate', 'your heart rate sets the effort',
    '<path d="M93 96C60 72 44 54 44 36C44 21 55 11 68 11C79 11 88 17 93 27C98 17 107 11 118 11C131 11 142 21 142 36C142 54 126 72 93 96Z" ' + HOT + '/>' +
    '<path d="M8 52H68L80 34L94 68L106 52H178" ' + COOL + '/>']
];

var PULSE_SAYS = { lost: 'No heart rate. Check your strap.', max: 'Too high. Easing right back.', wait: 'Let your heart rate come down',
  ready: 'You’re ready', keep: 'That pace suits you', climb: 'Heart rate’s climbing', easier: 'This one’s a bit easier',
  enough: 'That might be enough for today', back: 'Got it back' };

var cfg, flow, kind = 'speed', all = null, pick = null, topKph = 8, favState = null, tryKph = 0;

function html(text) { var d = document.createElement('div'); d.innerHTML = text; return d.firstElementChild; }
function put(el, text) { if (el && el.textContent !== text) el.textContent = text; }
function button(cls, inside, fn) {
  var b = document.createElement('button');
  b.className = cls;
  b.innerHTML = inside;
  return tap(b, fn);
}
function kph(v) { return STRIDE.spd(v) + ' ' + STRIDE.spdUnit(); }
function kphHtml(v) { return STRIDE.spd(v) + '<small>' + STRIDE.spdUnit() + '</small>'; }
function mins(sec) { return sec % 60 ? mmss(sec) : sec / 60 + ' min'; }
function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)); }
/* One press is 0.1 in the unit on screen, and the result sits on that grid. */
function stepKph(v, n, lo, hi) {
  var u = STRIDE.speedStep(1);
  return clamp(Math.round((v / u + n * 0.1) * 10) / 10 * u, lo, hi);
}

/* − and + round a number: `get` for the text, `step` to change it. */
function tuner(label, get, step) {
  var t = html('<div class="iv-t"><div class="k">' + label + '</div><div class="v"></div><div class="b">' +
    '<button class="' + cfg.btn + '">−</button><button class="' + cfg.btn + '">+</button></div></div>');
  var b = t.querySelectorAll('button');
  t.show = function () { t.children[1].innerHTML = get(); };
  STRIDE.stepper(b[0], function (n) { step(-n); t.show(); }, 1, 5);
  STRIDE.stepper(b[1], function (n) { step(n); t.show(); }, 1, 5);
  t.show();
  return t;
}

/* ---- the picker ---------------------------------------------------------- */
function openPrograms() {
  all = JSON.parse(global.Stride.intervalPrograms());
  if (kind !== 'hills' && !(all.top > 0)) { buildTop(); flow.go('ivtop'); return; }
  pick = null;
  buildSet();
  flow.go('ivset');
}

function buildTop() {
  topKph = Math.min(all.maxKph, STRIDE.mi() ? STRIDE.speedStep(5) : 8);
  var box = $('ivTopTune');
  box.innerHTML = '';
  box.appendChild(tuner('', function () { return kphHtml(topKph); },
    function (n) { topKph = stepKph(topKph, n, all.minKph, all.maxKph); }));
  $('ivTopNote').textContent = 'The SPEED buttons can still take you faster.' +
    (STRIDE.people().some(function (p) { return p.name === flow.profile; }) ? ' You can change this later in Settings.' : '');
}

function blurb(p) {
  var hills = p.kind === 'hills';
  return mins(p.workSec) + (hills ? ' climb, ' : ' work, ') + mins(p.easySec) + (hills ? ' flat' : ' easy') +
    '<br>' + p.rounds + ' rounds' + (p.id === 'fours' ? ' · hard work' : '');
}
function bars(p) {
  var one = p.workSec + p.easySec, px = 300 / (one * p.rounds), out = '';
  for (var i = 0; i < p.rounds; i++) {
    var x = i * one * px, a = p.workSec * px;
    out += '<rect x="' + x.toFixed(1) + '" y="0" width="' + Math.max(1, a - 1.5).toFixed(1) + '" height="34" rx="2" fill="var(--iv-hot)"/>' +
      '<rect x="' + (x + a).toFixed(1) + '" y="20" width="' + Math.max(1, p.easySec * px - 1.5).toFixed(1) + '" height="14" rx="2" fill="var(--iv-cool)"/>';
  }
  return out;
}

function buildSet() {
  var list = all.programs.filter(function (p) { return p.kind === kind; });
  var open = kind === 'open', heart = kind === 'heart';
  if (!pick) pick = list[0];
  /* With a heart rate moving both, the climb starts flat and is only ever added
     on top of the speed, so there is no first climb to ask for. */
  var p = pick, hills = (heart ? p.drive : p.kind) === 'hills', steep = hills || p.kind === 'both';
  var top = all.top > 0 ? Math.min(all.top, all.maxKph) : all.maxKph;

  $('ivSet').className = 'step' + ($('ivSet').classList.contains('gone') ? ' gone' : '') + (open ? ' byhand' : heart ? ' bypulse' : '');
  $('ivAsk').textContent = open ? 'Set your two speeds' : heart ? 'What should your heart rate change?' : 'Pick a program';
  var box = $('ivPlans'), drive = $('ivDrive'), tune = $('ivTune');
  box.innerHTML = drive.innerHTML = tune.innerHTML = '';
  if (!open && !heart) list.forEach(function (q) {
    box.appendChild(button(cfg.card + (q === p ? ' ' + cfg.chosen : ''),
      '<span class="iv-n">' + STRIDE.esc(q.name) + '</span><span class="iv-d">' + blurb(q) + '</span>' +
      '<svg viewBox="0 0 300 34" preserveAspectRatio="none">' + bars(q) + '</svg>',
      function () { pick = q; buildSet(); }));
  });

  /* A last recovery this long is the cool-down: Intervals.EASE_MIN_SEC. */
  function note() {
    var cool = p.easySec >= 120 ? '' : ' and cool-down';
    var moves = 'The belt changes speed ' + (steep || p.drive === 'both' ? 'and the deck climbs ' : '') + 'by itself</b>, up to ';
    var long = Math.round((p.workSec + p.easySec) * p.rounds / 60) + ' min, plus a warm-up' + cool + '. ';
    $('ivNote').innerHTML =
      open ? 'Press WORK and RECOVER whenever you like, for as many rounds as you like.<br>' +
        '<b>The belt goes to these speeds when you press</b>, after a 3, 2, 1 for work.'
      : heart ? 'About ' + long + '<b>' + (hills ? 'The deck climbs by itself.</b> You set the speed.' : moves + kph(top) + '.') +
        (all.hrMax > 0 ? '' : '<br>Add your age in Settings and STRIDE will work out your targets.')
      : long + (hills ? 'The deck moves by itself. You set the speed.' : '<b>' + moves + kph(p.workKph) + '.');
  }
  function redraw() {
    var card = !heart && box.children[list.indexOf(p)];
    if (card) { card.children[1].innerHTML = blurb(p); card.children[2].innerHTML = bars(p); }
    note();
  }

  if (heart) {
    [['speed', 'Speed'], ['hills', 'Incline'], ['both', 'Both']].forEach(function (d) {
      drive.appendChild(button(cfg.card + (p.drive === d[0] ? ' ' + cfg.chosen : ''), d[1], function () {
        p.drive = d[0];
        if (p.drive === 'hills' && !(p.workGrade > 0)) p.workGrade = 3;
        buildSet();
      }));
    });
    var bpm = function (v) { return v + '<small>bpm</small>'; };
    var soft = tuner('Recovery heart rate', function () { return bpm(p.easyBpm); },
      function (n) { p.easyBpm = clamp(p.easyBpm + n, 80, p.workBpm - 10); });
    tune.appendChild(tuner('Work heart rate', function () { return bpm(p.workBpm); }, function (n) {
      p.workBpm = clamp(p.workBpm + n, 90, 200);
      if (p.easyBpm > p.workBpm - 10) { p.easyBpm = p.workBpm - 10; soft.show(); }
    }));
    tune.appendChild(soft);
  }
  if (!hills) {
    var easy = tuner(heart ? 'Recovery speed' : 'Recover', function () { return kphHtml(p.easyKph); },
      function (n) { p.easyKph = stepKph(p.easyKph, n, all.minKph, p.workKph); });
    tune.appendChild(tuner(heart ? 'First work speed' : 'Work', function () { return kphHtml(p.workKph); }, function (n) {
      p.workKph = stepKph(p.workKph, n, all.minKph, top);
      if (p.easyKph > p.workKph) { p.easyKph = p.workKph; easy.show(); }
      note();
    }));
    tune.appendChild(easy);
  }
  if (steep) tune.appendChild(tuner(heart ? 'First climb' : 'Climb', function () { return p.workGrade.toFixed(1) + '<small>%</small>'; },
    function (n) { p.workGrade = clamp(p.workGrade + n * 0.5, 1, all.maxGrade); }));
  if (p.custom) {
    var lo = steep || heart ? all.hillMinSec : 30;
    [[hills && !heart ? 'Climb time' : 'Work time', 'workSec'], ['Recovery time', 'easySec']].forEach(function (q) {
      tune.appendChild(tuner(q[0], function () { return mmss(p[q[1]]); },
        function (n) { p[q[1]] = clamp(p[q[1]] + n * 15, lo, 600); redraw(); }));
    });
    tune.appendChild(tuner('Rounds', function () { return String(p.rounds); },
      function (n) { p.rounds = clamp(p.rounds + (n > 0 ? 1 : -1), 1, 20); redraw(); }));
  }
  note();
}

/* Heart rate intervals wait here until there is a heart rate. */
function needsPulse() { return flow.step === 'ivset' && kind === 'heart'; }
function showPulse() {
  var on = needsPulse(), now = on ? global.Stride.pulse() : 0;
  $('ivPulse').style.display = on ? 'block' : 'none';
  $('ivPulse').className = now > 0 ? 'ok' : '';
  put($('ivPulse'), now > 0 ? '♥ ' + now : 'Put your heart rate strap on to begin');
  $('btnBegin').classList.toggle('iv-wait', on && !(now > 0));
}

/* ---- the favourite ------------------------------------------------------- */
function favKept(on) {
  $('ivFav').classList.toggle('off', !on);
  $('ivStar').innerHTML = on ? '&#9733;' : '&#9734;';
}
function showFavourite() {
  var f = STRIDE.favourite();
  $('stControl').classList.toggle('fav', !!f);
  favKept(true);
  if (f) { $('ivFavName').textContent = f.name; $('ivFavWhat').textContent = f.what; }
}
/* Asked for once as the summary comes up, not five times a second. */
function showKeep(st) {
  favState = st;
  $('ivKeep').classList.toggle('show', !!st);
  ($('ivKeep').querySelector('.lab') || $('ivKeep')).innerHTML = st === 'on' ? '&#9733; MY FAVOURITE' : '&#9734; FAVOURITE';
}

/* ---- live ---------------------------------------------------------------- */
/* "work 6.0 km/h", "climb 6%": what the next change goes to. */
function goal(s) {
  var k = s.intervalKind === 'heart' ? s.intervalDrive : s.intervalKind, hills = k === 'hills';
  var pc = function (v) { return +(v || 0).toFixed(1) + '%'; };
  if (hills) return s.nextIsWork ? 'climb ' + pc(s.nextGoal) : 'flat';
  return (s.nextIsWork ? 'work ' : 'recover ') + (k === 'both' && s.nextIsWork && s.nextGrade > 0 ? pc(s.nextGrade) + ', ' : '') + kph(s.nextGoal);
}
function roundOf(s) { return 'Round ' + s.round + (s.rounds ? ' of ' + s.rounds : ''); }

function live(s) {
  var mode = (s.mode || 'welcome').toLowerCase();
  if (mode === 'summary') { if (favState === null) showKeep(global.Stride.favouriteState()); }
  else favState = null;

  var on = !!s.interval && mode === 'running';
  document.body.classList.toggle('iv', on);
  tryKph = 0;
  if (!s.interval) return;
  if (mode === 'warmup') {
    var open0 = s.intervalKind === 'open';
    put($(cfg.warm || 'warmNote'), open0 ? 'Then press WORK when you’re ready' : s.rounds + ' rounds · first up: ' + goal(s));
    if (!open0) put($(cfg.meta), (s.plan + ' · ' + s.rounds + ' rounds').toUpperCase());
  }
  if (mode === 'paused') put($('pausedWhere'), (s.ramping === 'stopping' ? 'The belt is slowing · ' : '') + roundOf(s));
  if (!on) return;

  var open = s.intervalKind === 'open', heart = s.intervalKind === 'heart', n = s.countdown || 0, ready = s.interval === 'ready';
  var offer = heart && s.pulseNote === 'try' && s.suggestPace > 0 && !n;
  var phase, clock, round, next = '';
  if (open) {
    var go = !s.nextIsWork;
    phase = ready ? 'Get ready' : go ? 'Work' : s.round ? 'Recover' : 'Easy';
    clock = n > 0 ? '' + n : mmss(s.intervalSec || 0);
    round = ready ? 'Round ' + (s.round + 1) : s.round ? roundOf(s) : 'Press WORK when you’re ready';
    // While it counts down, RECOVER is the one that does something: it calls it off.
    key($('ivWork'), !go && !ready ? 'hot' : '', 'WORK', go || ready ? '' : kph(s.nextGoal));
    key($('ivEasy'), go || ready ? 'cool' : '', ready ? 'NOT YET' : 'RECOVER', go && !ready ? kph(s.nextGoal) : '');
  } else {
    phase = ready ? 'Get ready' : s.segmentLabel || '';
    clock = n > 0 ? '' + n : mmss(s.segmentLeft || 0);
    round = roundOf(s);
    next = 'Next: ' + (!s.nextIsWork && s.interval === 'easy' ? 'cool down' : goal(s));
  }
  if (s.beltStarting && !n) phase = 'Belt starting';
  if (heart && !n) {
    var beat = '♥ ' + (s.pulse > 0 ? s.pulse : '--') + ' · aim for ' + s.goalPulse, says = PULSE_SAYS[s.pulseNote];
    if (s.pulseNote === 'lost' || s.pulseNote === 'max') phase = 'Recover';
    if (s.pulseNote === 'lost') clock = '--';
    if (says || offer) round = beat;
    next = says || beat;
    if (offer) { tryKph = s.suggestPace; key($('ivTry'), 'hot', 'Ease to ' + kph(s.suggestPace), ''); }
  }
  var work = s.interval === 'work', box = $('ivLive');
  var cls = 'iv-live' + (work ? ' work' : '') + (n > 0 ? ' count' : '') + (s.nextIsWork ? ' up' : '') + (open ? ' byhand' : '') + (offer ? ' offer' : '');
  if (box.className !== cls) box.className = cls;
  put($('ivPhase'), phase);
  if (cfg.clock) cfg.clock($('ivClock'), clock, n > 0 ? !!s.nextIsWork : work); else put($('ivClock'), clock);
  put($('ivRound'), round);
  put($('ivNext'), next);
}
/* Only written when it changes, so a finger is never on a button being rebuilt. */
function key(el, lit, label, under) {
  var say = lit + label + under;
  if (el.__say === say) return;
  el.__say = say;
  el.className = lit;
  el.innerHTML = label + (under ? '<small>' + under + '</small>' : '');
}

/* ---- joining an interface ------------------------------------------------ */
function attach(c) {
  cfg = c; flow = c.flow;
  var style = document.createElement('style');
  style.textContent = CSS;
  // First, so that an interface's own stylesheet has the last word.
  document.head.insertBefore(style, document.head.firstChild);

  var setup = $('scSetup'), back = $('btnBack');
  function step(id, inside) { var d = html('<div class="step gone" id="' + id + '">' + inside + '</div>'); setup.insertBefore(d, back); return d; }
  step('ivKind', '<div class="iv-h">What should change?</div><div class="iv-row" id="ivKinds"></div>');
  step('ivTop', '<div class="iv-h">What’s the fastest you want the belt to go by itself?</div>' +
    '<div class="iv-tune" id="ivTopTune"></div><div class="iv-note" id="ivTopNote"></div>');
  step('ivSet', '<div class="iv-h" id="ivAsk"></div><div class="iv-row" id="ivPlans"></div><div class="iv-row" id="ivDrive"></div>' +
    '<div class="iv-tune" id="ivTune"></div><div class="iv-note" id="ivNote"></div><div id="ivPulse"></div>');
  KINDS.forEach(function (k) {
    $('ivKinds').appendChild(button(cfg.card, art(k[3]) + '<span class="iv-n">' + k[1] + '</span><span class="iv-d">' + k[2] + '</span>',
      function () { kind = k[0]; openPrograms(); }));
  });

  var fav = html('<div id="ivFav"></div>');
  fav.appendChild(button(cfg.btn, '', function () {
    var on = $('ivFav').classList.contains('off');
    global.Stride.keepFavourite(on);
    if (on) showFavourite();
    else { favKept(false); $('ivFavWhat').textContent = 'No longer your favourite. Tap the star to put it back'; }
  })).id = 'ivStar';
  fav.firstChild.setAttribute('aria-label', 'My favourite');
  fav.appendChild(button(cfg.card + ' ' + cfg.chosen, '<span class="w"><span class="iv-n" id="ivFavName"></span><span class="iv-d" id="ivFavWhat"></span></span><span class="iv-go">BEGIN</span>', function () {
    if ($('ivFav').classList.contains('off')) return;
    var f = STRIDE.favourite();
    if (f && f.heart && !(global.Stride.pulse() > 0)) { $('ivFavWhat').textContent = 'Put your heart rate strap on, then tap again'; return; }
    global.Stride.startFavourite();
  })).id = 'ivFavGo';
  $('stControl').appendChild(fav);

  $('scLive').insertBefore(html('<div class="iv-live" id="ivLive"><div class="p" id="ivPhase"></div><div class="c" id="ivClock"></div>' +
    '<div class="r" id="ivRound"></div><div class="x" id="ivNext"></div>' +
    '<div class="keys"><button id="ivEasy"></button><button id="ivWork"></button><button id="ivTry"></button></div></div>'), $('coach'));
  tap($('ivWork'), function () { global.Stride.intervalWork(); });
  tap($('ivEasy'), function () { global.Stride.intervalRecover(); });
  tap($('ivTry'), function () { if (tryKph > 0) global.Stride.setSpeed(tryKph); });

  /* Beside DONE, as another of the same. */
  var done = $('btnDone'), keep = done.cloneNode(true);
  keep.id = 'ivKeep';
  keep.className = cfg.keep || done.className;
  done.parentNode.insertBefore(keep, done);
  tap(keep, function () { showKeep(global.Stride.toggleFavourite()); });

  /* The interface's own flow knows profile, control and plan. Three more steps. */
  var own = { go: flow.go, back: flow.back, commit: flow.commit }, begin = $('btnBegin');
  flow.go = function (at) {
    own.go(at);
    ['ivKind', 'ivTop', 'ivSet'].forEach(function (id) { $(id).classList.toggle('gone', id.toLowerCase() !== at); });
    begin.classList.toggle('gone', at !== 'plan' && at !== 'ivtop' && at !== 'ivset');
    (begin.querySelector('.lab') || begin).textContent = at === 'ivtop' ? 'NEXT' : 'BEGIN';
    if (at === 'control') { showFavourite(); put($('controlAsk'), 'What are we doing today?'); }
    showPulse();
    return flow;
  };
  flow.back = function () {
    if (flow.step === 'ivkind') return flow.go('control');
    if (flow.step === 'ivtop' || flow.step === 'ivset') return flow.go('ivkind');
    return own.back();
  };
  flow.commit = function () {
    if (flow.step === 'ivtop') { global.Stride.setTopSpeed(topKph); openPrograms(); return flow; }
    if (flow.step === 'ivset') {
      if (!needsPulse() || global.Stride.pulse() > 0) global.Stride.chooseIntervals(JSON.stringify(pick));
      return flow;
    }
    return own.commit();
  };
  tap($('pickIntervals'), function () { flow.go('ivkind'); });
  setInterval(function () { if (needsPulse()) showPulse(); }, 1000);

  var draw = global.render;
  global.render = function (s) { draw(s); live(s || {}); };
}

global.STRIDE_INTERVALS = { attach: attach };
})(window);
