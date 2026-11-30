// Dependency-free static file server for the Flutter web build.
// Serves flutter/build/web with an SPA fallback to index.html.
const http = require('http');
const fs = require('fs');
const path = require('path');

const ROOT = path.join(__dirname, '..', 'flutter', 'build', 'web');
const PORT = process.env.PORT ? parseInt(process.env.PORT, 10) : 8080;

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.otf': 'font/otf',
  '.ttf': 'font/ttf',
  '.woff': 'font/woff',
  '.woff2': 'font/woff2',
  '.wasm': 'application/wasm',

  '.webp': 'image/webp',
  '.mp3': 'audio/mpeg',
};

function isInside(root, candidate) {
  const relative = path.relative(root, candidate);
  return relative !== '..' && !relative.startsWith('..' + path.sep) && !path.isAbsolute(relative);
}

async function createPreviewServer(directory) {
  const { privateFileName } = await import('../flutter/scripts/check_web_release.mjs');
  const root = await fs.promises.realpath(directory);

  async function publishedFile(candidate) {
    const real = await fs.promises.realpath(candidate);
    if (!isInside(root, real) || path.relative(root, real).split(path.sep).some(privateFileName)) {
      throw new Error('Unpublished file');
    }
    return real;
  }

  return http.createServer(async (req, res) => {
    if (!['GET', 'HEAD'].includes(req.method)) {
      res.writeHead(405, { Allow: 'GET, HEAD' }).end();
      return;
    }
    let urlPath;
    try {
      urlPath = decodeURIComponent(req.url.split('?')[0]);
    } catch {
      res.writeHead(400).end();
      return;
    }
    const parts = urlPath.split('/').filter(Boolean);
    if (!urlPath.startsWith('/') || /[\\:\x00-\x1f]/.test(urlPath) || parts.some(privateFileName)) {
      res.writeHead(404).end();
      return;
    }
    let handle;
    try {
      let candidate = path.resolve(root, ...parts);
      if (!isInside(root, candidate)) throw new Error('Unpublished file');
      try {
        candidate = await publishedFile(candidate);
        if ((await fs.promises.stat(candidate)).isDirectory()) {
          candidate = await publishedFile(path.join(candidate, 'index.html'));
        }
      } catch (error) {
        if (error.code !== 'ENOENT' && error.code !== 'ENOTDIR') throw error;
        candidate = await publishedFile(path.join(root, 'index.html'));
      }
      handle = await fs.promises.open(candidate, 'r');
      const stat = await handle.stat();
      if (!stat.isFile()) throw new Error('Unpublished file');
      res.writeHead(200, {
        'Content-Type': MIME[path.extname(candidate).toLowerCase()] || 'application/octet-stream',
        'Content-Length': stat.size,
        'Cache-Control': 'no-store',
        'X-Content-Type-Options': 'nosniff',
        'Cross-Origin-Opener-Policy': 'same-origin',
        'Cross-Origin-Embedder-Policy': 'credentialless',
      });
      if (req.method === 'HEAD') {
        await handle.close();
        res.end();
      } else {
        const stream = handle.createReadStream();
        stream.on('error', () => res.destroy());
        res.on('close', () => stream.destroy());
        stream.pipe(res);
      }
    } catch {
      if (handle) await handle.close().catch(() => {});
      if (res.headersSent) res.destroy();
      else res.writeHead(404).end();
    }
  });
}

if (require.main === module) {
  const host = process.env.HOST || '127.0.0.1';
  createPreviewServer(ROOT).then(server => {
    server.listen(PORT, host, () => console.log('Serving EcoCast preview on ' + host + ':' + PORT));
  }).catch(() => {
    console.error('The Flutter web output directory could not be opened.');
    process.exitCode = 1;
  });
}

module.exports = { createPreviewServer };
