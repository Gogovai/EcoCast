const http = require('http');
const { execSync } = require('child_process');

// Connect to Chrome DevTools Protocol
async function takeScreenshot() {
  try {
    // Get the list of tabs
    const tabsJson = execSync('curl -s http://localhost:9222/json', { encoding: 'utf-8' });
    const tabs = JSON.parse(tabsJson);
    const target = tabs.find(t => t.url.includes('localhost:8080'));
    if (!target) {
      console.log('No tab found with localhost:8080');
      return;
    }
    console.log('Found tab:', target.title);
    console.log('WebSocket URL:', target.webSocketDebuggerUrl);
  } catch (e) {
    console.log('Chrome DevTools not available:', e.message);
  }
}

takeScreenshot();
