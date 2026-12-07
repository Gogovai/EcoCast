(() => {
  const ios = /iPhone|iPad|iPod/.test(navigator.userAgent) ||
    (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  const android = /Android/.test(navigator.userAgent);
  if ((!ios && !android) || navigator.standalone ||
      matchMedia('(display-mode: standalone)').matches) return;

  const key = 'ecocast.homeShortcutReminder';
  const week = 7 * 24 * 60 * 60 * 1000;
  function hideUntil(value) {
    try { localStorage.setItem(key, String(value)); } catch (_) {}
  }
  try {
    if (Number(localStorage.getItem(key)) > Date.now()) return;
  } catch (_) {}

  let shown = false;
  let removePanel;
  function show() {
    if (shown) return;
    if (/live-room|callback|reset-password/.test(location.href) ||
        new URLSearchParams(location.search).has('code')) return;
    shown = true;
    const panel = document.createElement('aside');
    panel.setAttribute('aria-label', 'EcoCast home screen shortcut');
    panel.innerHTML = `
      <div class="ec-shortcut-row"><img src="icons/Icon-192.png" width="36" height="36" alt="">
        <strong>Quick access to EcoCast</strong>
        <button type="button" aria-label="Dismiss shortcut reminder">×</button></div>

      <button type="button" class="ec-shortcut-add" aria-expanded="false">＋ Install shortcut</button>
      <div class="ec-shortcut-help" hidden><p></p><button type="button">Already added</button></div>`;
    const style = document.createElement('style');
    style.textContent = `
      .ec-shortcut{box-sizing:border-box;position:fixed;z-index:2147483646;
        top:max(8px,env(safe-area-inset-top));left:50%;transform:translateX(-50%);
        width:min(320px,calc(100% - 24px));padding:12px 14px;border:1px solid #4a4432;
        background:#191919;color:#fff;border-radius:14px;box-shadow:0 4px 20px #0006;
        font:15px/1.4 system-ui,sans-serif}
      .ec-shortcut-row{display:flex;align-items:center;gap:9px}
      .ec-shortcut-row strong{flex:1}.ec-shortcut-row img{border-radius:8px}
      .ec-shortcut p{margin:8px 0}.ec-shortcut button{cursor:pointer;border:0;
        background:transparent;color:#fff;font:inherit;min-height:44px;padding:0 10px}
      .ec-shortcut-row button{font-size:24px}.ec-shortcut .ec-shortcut-add{background:#ffc400;
        color:#171717;border-radius:9px;font-weight:650}.ec-shortcut-help button{text-decoration:underline}`;
    panel.className = 'ec-shortcut';
    const [dismiss, add, done] = panel.querySelectorAll('button');
    const help = panel.querySelector('.ec-shortcut-help');
    help.querySelector('p').textContent = ios
      ? 'In Safari, tap Share, then Add to Home Screen. Turn off “Open as Web App” if shown, then tap Add.'
      : 'In Chrome, open the ⋮ menu and choose Add to Home screen or Install and create shortcut. Choose Create shortcut, then Add.';
    const timer = window.setTimeout(() => removePanel?.(), 20000);
    removePanel = () => {
      window.clearTimeout(timer);
      panel.remove();
      style.remove();
      removePanel = undefined;
    };
    function close(until) { hideUntil(until); removePanel?.(); }
    dismiss.onclick = () => close(Date.now() + week);
    done.onclick = () => close(Number.MAX_SAFE_INTEGER);
    add.onclick = () => {
      window.clearTimeout(timer);
      help.hidden = !help.hidden;
      add.setAttribute('aria-expanded', String(!help.hidden));
    };
    document.head.append(style);
    document.body.append(panel);
  }
  window.addEventListener('ecocast-show-shortcut', show);
  window.addEventListener('ecocast-hide-shortcut', () => removePanel?.());
  if (document.documentElement.dataset.ecocastDiscover === 'true') show();
})();
