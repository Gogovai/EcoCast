import 'package:web/web.dart' as web;

void setShortcutVisible(bool visible) {
  web.document.documentElement?.setAttribute('data-ecocast-discover', '$visible');
  web.window.dispatchEvent(
    web.Event(visible ? 'ecocast-show-shortcut' : 'ecocast-hide-shortcut'),
  );
}
