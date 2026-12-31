"""用本地 HTTP 服务验证 CMake 下载和离线检查，不访问上游或开发机缓存。"""

import hashlib
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
import subprocess
import tempfile
import threading
import unittest


class NativeCacheTest(unittest.TestCase):
    def test_recovery_and_integrity(self):
        data = b"native fixture"
        replies = [b"truncated", b"wrong checksum", data]

        class Server(BaseHTTPRequestHandler):
            def do_GET(self):
                content = replies.pop(0)
                self.send_response(200)
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(content)

        with tempfile.TemporaryDirectory() as root, HTTPServer(("127.0.0.1", 0), Server) as server:
            threading.Thread(target=server.serve_forever, daemon=True).start()
            self.addCleanup(server.shutdown)
            native = Path(__file__).resolve().parents[2] / "android/app/src/main/cpp"
            script = Path(root) / "test.cmake"
            cache = Path(root) / "cache"
            script.write_text(
                'cmake_minimum_required(VERSION 3.22)\n'
                f'include("{native}/pinned_file.cmake")\n'
                f'pinned_file(source http://127.0.0.1:{server.server_port}/source '
                f'{hashlib.sha256(data).hexdigest()})\n'
            )

            def check(offline, expected_error=None):
                result = subprocess.run(
                    ["cmake", f"-DCC_SOURCE_CACHE={cache}", f"-DCC_NATIVE_OFFLINE={offline}", "-P", script],
                    text=True, capture_output=True, timeout=10,
                )
                if expected_error:
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn(expected_error, result.stderr)
                else:
                    self.assertEqual(result.returncode, 0, result.stderr)

            check(True, "Native cache missing")
            check(False, "Native download failed")
            self.assertEqual(list(cache.iterdir()), [])
            check(False, "Native download checksum mismatch")
            self.assertEqual(list(cache.iterdir()), [])
            check(False)
            source = cache / "source"
            self.assertEqual(source.read_bytes(), data)
            check(True)
            source.write_bytes(b"broken")
            check(True, "Native cache checksum mismatch")
            check(False, "Native cache checksum mismatch")
            self.assertEqual(source.read_bytes(), b"broken")
            self.assertEqual(replies, [])


if __name__ == "__main__":
    unittest.main()
