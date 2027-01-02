/* ===========================================================================
   STRIDE UPDATES
   ---------------------------------------------------------------------------
   "STRIDE 1.2.0 is out", on the screen that asks who is working out. Nowhere
   else, and never during a workout. Tap it for how to update, or the cross to
   put it away until the release after that one.

   Kotlin does the asking and decides whether there is anything to say. Each
   interface sets the --up colours and, where the corner is taken, #upBar's
   place. Chromium 51, on Android 7: no grid, no flexbox `gap`, no `??`.
   =========================================================================== */
(function (global) {
'use strict';
var STRIDE = global.STRIDE, $ = STRIDE.$, tap = STRIDE.tap;

var CSS =
'#upBar{position:absolute;left:36px;top:676px;height:84px;display:none;z-index:4;border-radius:var(--up-round,16px);background:var(--up-bg);border:2px solid var(--up-hot);color:var(--up-ink);overflow:hidden;text-align:left;font-family:inherit;text-shadow:none}' +
'#upBar.on{display:flex}' +
/* Original styles every button on the page, so its width and glow are undone here. */
'#upBar button,#upPanel button{flex:none;height:auto;max-width:none;box-shadow:none;border-radius:0;margin:0;padding:0;border:0;background:none;color:inherit;font-family:inherit;text-align:left;letter-spacing:0;text-transform:none}' +
'#upGo{padding:0 22px 0 24px !important}' +
'#upGo b{display:block;font-size:23px;line-height:30px;font-weight:600;white-space:nowrap}' +
'#upGo span{display:block;font-size:18px;line-height:24px;font-weight:400;opacity:.85;white-space:nowrap}' +
'#upBar #upNo{width:76px;text-align:center;font-size:32px;line-height:80px;border-left:1px solid var(--up-line)}' +
'#upPanel{position:fixed;left:0;top:0;width:100%;height:100%;display:none;z-index:60;background:rgba(0,0,0,.6)}' +
'#upPanel.on{display:block}' +
'#upPanel .up-box{position:absolute;left:50%;top:50%;width:860px;margin-left:-430px;transform:translateY(-50%);box-sizing:border-box;padding:48px 56px;border-radius:var(--up-round,16px);background:var(--up-bg);border:2px solid var(--up-hot);color:var(--up-ink);text-align:left;text-shadow:none}' +
'#upPanel h2{margin:0;font-size:44px;line-height:54px;font-weight:600;letter-spacing:0}' +
'#upPanel p{margin:16px 0 0;font-size:25px;line-height:36px;font-weight:400}' +
'#upPanel p b{font-weight:600;color:var(--up-hot)}' +
'#upPanel .up-b{display:flex;margin-top:38px}' +
'#upPanel .up-b button{flex:1;height:88px;border-radius:var(--up-round,16px);border:2px solid var(--up-hot);font-size:23px;font-weight:600;text-align:center}' +
'#upPanel #upOk{margin-right:20px;background:var(--up-hot);color:var(--up-on)}';

var style = document.createElement('style');
style.textContent = CSS;
document.head.insertBefore(style, document.head.firstChild);

function add(parent, id, inside) {
  var e = document.createElement('div');
  e.id = id;
  e.innerHTML = inside;
  parent.appendChild(e);
  return e;
}

var people = $('people'), now = null;
var bar = add(people.parentNode, 'upBar',
  '<button id="upGo"><b></b><span>Tap to see how to update</span></button><button id="upNo" aria-label="Dismiss">&times;</button>');
var panel = add(document.body, 'upPanel',
  '<div class="up-box"><h2></h2><p id="upHave"></p>' +
  '<p>On your computer, go to <b>github.com/keranm/strideApp/releases</b> to see what&rsquo;s new and how to update. Your settings and history stay where they are.</p>' +
  '<div class="up-b"><button id="upOk">GOT IT</button><button id="upHide">DON&rsquo;T SHOW THIS AGAIN</button></div></div>');

function look() {
  /* Not on screen, so there is nobody to tell and no reason to ask. */
  if (!people.offsetParent) { panel.classList.remove('on'); return; }
  var s = null;
  try { s = JSON.parse(global.Stride.updateState() || 'null'); } catch (e) {}
  now = s;
  bar.classList.toggle('on', !!s);
  if (!s) { panel.classList.remove('on'); return; }
  $('upGo').querySelector('b').textContent = 'STRIDE ' + s.version + ' is out';
  panel.querySelector('h2').textContent = 'STRIDE ' + s.version + ' is out';
  $('upHave').textContent = 'This treadmill has ' + s.current + '.';
}

function hide() {
  if (now) global.Stride.dismissUpdate(now.version);
  panel.classList.remove('on');
  look();
}

tap($('upGo'), function () { panel.classList.add('on'); });
tap($('upNo'), hide);
tap($('upHide'), hide);
tap($('upOk'), function () { panel.classList.remove('on'); });
look();
setInterval(look, 1000);
})(window);
