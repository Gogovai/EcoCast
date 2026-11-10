"""Serve the release build locally with clean-route fallback for browser QA."""

import argparse
import http.server
import pathlib
import urllib.parse


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument(
        "--directory",
        type=pathlib.Path,
        default=pathlib.Path(__file__).resolve().parents[1] / "flutter/build/web",
    )
    args = parser.parse_args()
    directory = args.directory.resolve()
    if not (directory / "index.html").is_file():
        parser.error("Build the Flutter web release first (index.html is missing)")

    class Handler(http.server.SimpleHTTPRequestHandler):
        def __init__(self, *positional, **keyword):
            super().__init__(*positional, directory=str(directory), **keyword)

        def do_GET(self):
            requested = urllib.parse.urlsplit(self.path).path
            target = pathlib.Path(self.translate_path(self.path))
            if not target.exists() and not pathlib.PurePosixPath(requested).suffix:
                self.path = "/index.html"
            super().do_GET()

        def end_headers(self):
            self.send_header("Cache-Control", "no-store")
            super().end_headers()

    server = http.server.ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    print(f"Serving {directory} at http://127.0.0.1:{args.port}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
