(() => {
  const ios = /iPhone|iPad|iPod/.test(navigator.userAgent) ||
    (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
  const android = /Android/i.test(navigator.userAgent) || navigator.userAgentData?.platform === 'Android';
  if ((!ios && !android) || navigator.standalone ||
      matchMedia('(display-mode: standalone)').matches ||
      matchMedia('(display-mode: minimal-ui)').matches) return;

  const apk = '/downloads/EcoCast.apk';
  let apkReady = false;
  if (android) {
    fetch(apk, {method: 'HEAD', redirect: 'error', cache: 'no-store'})
      .then(response => {
        if (!response.ok || !response.headers.get('Content-Type')?.includes('application/vnd.android.package-archive') ||
            Number(response.headers.get('Content-Length')) < 1000000) return;
        apkReady = true;
        if (visible && removePanel && !prompting) {
          removePanel();
          show(true);
        }
      }).catch(() => {});
  }
  const key = android ? 'ecocast.androidInstall.v3' : 'ecocast.homeShortcutReminder';
  const week = 7 * 24 * 60 * 60 * 1000;
  function hideUntil(value) {
    try { localStorage.setItem(key, String(value)); } catch (_) {}
  }
  function dismissed() {
    try { return Number(localStorage.getItem(key)) > Date.now(); }
    catch (_) { return false; }
  }

  let installPrompt;
  window.addEventListener('beforeinstallprompt', (event) => {
    event.preventDefault();
    installPrompt = event;
    if (android && visible && !removePanel && !prompting) show(true);
  });
  window.addEventListener('appinstalled', () => {
    installPrompt = undefined;
    hideUntil(Number.MAX_SAFE_INTEGER);
    removePanel?.();
  });

  let visible = false;
  let prompting = false;
  let shown = false;
  let removePanel;
  function show(nativeReady = false) {
    if (android && nativeReady && !apkReady) {
      // Chrome only offers installation when the app is no longer installed.
      try {
        if (Number(localStorage.getItem(key)) === Number.MAX_SAFE_INTEGER) localStorage.removeItem(key);
      } catch (_) {}
    }
    if (removePanel || prompting || (shown && !nativeReady) || dismissed()) return;
    if (document.visibilityState === 'hidden') return;
    shown = true;
    const panel = document.createElement('aside');
    panel.setAttribute('aria-label', 'EcoCast home screen shortcut');
    panel.innerHTML = `
      <div class="ec-shortcut-row">
        <img src="icons/Icon-192.png" width="22" height="22" alt="">
        <strong>${apkReady ? 'EcoCast for Android' : 'EcoCast shortcut'}</strong>
        <button type="button" class="ec-shortcut-add" aria-expanded="false">${apkReady ? 'Download APK' : 'Install'}</button>
        <button type="button" class="ec-shortcut-close" aria-label="Dismiss shortcut reminder">×</button>
      </div>
      <div class="ec-shortcut-help" hidden><p></p><button type="button">Already added</button></div>`;
    const style = document.createElement('style');
    style.textContent = `
      .ec-shortcut{box-sizing:border-box;position:fixed;z-index:2147483646;
        top:calc(env(safe-area-inset-top) + 6px);left:50%;transform:translateX(-50%);
        width:max-content;max-width:calc(100% - 24px);border:1px solid #39342a;
        background:#191919;color:#fff;border-radius:10px;box-shadow:0 2px 12px #0005;
        font:12px/1.35 system-ui,sans-serif}
      .ec-shortcut-row{display:flex;align-items:center;gap:7px;padding:0 4px 0 8px}
      .ec-shortcut-row strong{white-space:nowrap}.ec-shortcut-row img{border-radius:5px}
      .ec-shortcut button{cursor:pointer;border:0;background:transparent;color:#fff;
        font:inherit;min-height:44px;padding:0 8px}
      .ec-shortcut .ec-shortcut-close{min-width:36px;font-size:18px;color:#bbb}
      .ec-shortcut-add{color:#35cf71!important;font-weight:700}
      .ec-shortcut-help{max-width:230px;padding:0 10px}
      .ec-shortcut-help p{margin:0}.ec-shortcut-help button{text-decoration:underline}`;
    panel.className = 'ec-shortcut';
    const [add, dismiss, done] = panel.querySelectorAll('button');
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
    dismiss.onclick = () => close(Date.now() + (android ? 86400000 : week));
    done.onclick = () => close(Number.MAX_SAFE_INTEGER);
    add.onclick = async () => {
      if (apkReady) {
        const download = document.createElement('a');
        download.href = apk;
        download.download = 'EcoCast.apk';
        document.body.append(download);
        download.click();
        download.remove();
        close(Date.now() + 86400000);
        return;
      }
      if (installPrompt) {
        const prompt = installPrompt;
        installPrompt = undefined;
        prompting = true;
        try {
          const choice = (await prompt.prompt()) || await prompt.userChoice;
          if (choice.outcome === 'accepted') {
            close(Number.MAX_SAFE_INTEGER);
            return;
          }
          return;
        } catch (_) {
          if (!panel.isConnected) return;
        } finally { prompting = false; }
      }
      window.clearTimeout(timer);
      help.hidden = !help.hidden;
      add.setAttribute('aria-expanded', String(!help.hidden));
    };
    document.head.append(style);
    document.body.append(panel);
  }
  function enterDiscover() {
    if (visible) return;
    visible = true;
    show(Boolean(installPrompt));
  }
  document.addEventListener('visibilitychange', () => { if (visible) show(); });
  window.addEventListener('ecocast-show-shortcut', enterDiscover);
  window.addEventListener('ecocast-hide-shortcut', () => { visible = false; shown = false; removePanel?.(); });
  if (document.documentElement.dataset.ecocastDiscover === 'true') enterDiscover();
})();
