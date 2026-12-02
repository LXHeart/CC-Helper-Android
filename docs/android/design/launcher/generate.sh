#!/usr/bin/env bash
set -euo pipefail

# Reproducible launcher icon generator for CC Helper Android (Direction B「清透钴蓝」)
# Rasterizes ic_launcher.svg via macOS WebKit HTML5 2D Canvas (exact sRGB 8-bit RGBA, zero color-profile shift,
# zero QuickLook thumbnail border/padding) into all 5 Android mipmap densities + preview-grid.png.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SVG_FILE="${SCRIPT_DIR}/ic_launcher.svg"

if [[ ! -f "${SVG_FILE}" ]]; then
  echo "ERROR: Missing source SVG at ${SVG_FILE}" >&2
  exit 1
fi

TMP_SWIFT="$(mktemp /tmp/cc_launcher_render.XXXXXX.swift)"
trap 'rm -f "${TMP_SWIFT}"' EXIT

cat << 'SWIFT_EOF' > "${TMP_SWIFT}"
import AppKit
import Foundation
import WebKit

let svgPath = CommandLine.arguments[1]
let outDir = CommandLine.arguments[2]

let svgBytes = try Data(contentsOf: URL(fileURLWithPath: svgPath))
let svgB64 = svgBytes.base64EncodedString()

let targets: [(String, Int)] = [
    ("mdpi-48.png", 48),
    ("hdpi-72.png", 72),
    ("xhdpi-96.png", 96),
    ("xxhdpi-144.png", 144),
    ("xxxhdpi-192.png", 192),
]

let targetsJSON = try String(
    data: JSONSerialization.data(withJSONObject: targets.map { ["file": $0.0, "size": $0.1] }),
    encoding: .utf8
)!

let html = """
<!doctype html>
<html>
<head><meta charset="utf-8"></head>
<body style="margin:0;padding:0;background:transparent;">
<script>
const targets = \(targetsJSON);
const svgDataUrl = 'data:image/svg+xml;base64,\(svgB64)';

function renderTarget(img, size) {
  const c = document.createElement('canvas');
  c.width = size;
  c.height = size;
  const ctx = c.getContext('2d', { colorSpace: 'srgb' });
  ctx.imageSmoothingEnabled = true;
  ctx.imageSmoothingQuality = 'high';
  ctx.clearRect(0, 0, size, size);
  ctx.drawImage(img, 0, 0, size, size);
  return c.toDataURL('image/png');
}

function drawRoundedClip(ctx, img, x, y, s, r) {
  ctx.save();
  ctx.beginPath();
  ctx.roundRect(x, y, s, s, r);
  ctx.clip();
  ctx.drawImage(img, x, y, s, s);
  ctx.restore();
}

function drawCircleClip(ctx, img, x, y, s) {
  ctx.save();
  ctx.beginPath();
  ctx.arc(x + s / 2, y + s / 2, s / 2, 0, Math.PI * 2);
  ctx.clip();
  ctx.drawImage(img, x, y, s, s);
  ctx.restore();
}

function drawSquircleClip(ctx, img, x, y, s) {
  // Superellipse-like MIUI / HyperOS / One UI adaptive squircle approximation
  const k = s * 0.27;
  ctx.save();
  ctx.beginPath();
  ctx.moveTo(x + s / 2, y);
  ctx.bezierCurveTo(x + s - k * 0.35, y, x + s, y + k * 0.35, x + s, y + s / 2);
  ctx.bezierCurveTo(x + s, y + s - k * 0.35, x + s - k * 0.35, y + s, x + s / 2, y + s);
  ctx.bezierCurveTo(x + k * 0.35, y + s, x, y + s - k * 0.35, x, y + s / 2);
  ctx.bezierCurveTo(x, y + k * 0.35, x + k * 0.35, y, x + s / 2, y);
  ctx.closePath();
  ctx.clip();
  ctx.drawImage(img, x, y, s, s);
  ctx.restore();
}

function renderPreviewGrid(img) {
  const W = 1120, H = 790;
  const c = document.createElement('canvas');
  c.width = W;
  c.height = H;
  const ctx = c.getContext('2d', { colorSpace: 'srgb' });
  ctx.imageSmoothingEnabled = true;
  ctx.imageSmoothingQuality = 'high';

  // Light section background (bg light #FBFCFE)
  ctx.fillStyle = '#FBFCFE';
  ctx.fillRect(0, 0, W, 544);

  // Dark section background (bg dark #12141A)
  ctx.fillStyle = '#12141A';
  ctx.fillRect(0, 544, W, H - 544);

  // Subtle divider line (line light #C5CCDA)
  ctx.fillStyle = '#C5CCDA';
  ctx.fillRect(0, 543, W, 1);

  // Title header
  ctx.fillStyle = '#151922';
  ctx.font = '700 22px -apple-system, BlinkMacSystemFont, sans-serif';
  ctx.fillText('CC Helper Android — Direction B「清透钴蓝」Launcher Icon Preview', 40, 44);
  ctx.fillStyle = '#4A5262';
  ctx.font = '400 13px -apple-system, BlinkMacSystemFont, sans-serif';
  ctx.fillText('Full-bleed cobalt canvas · Core Twin-C emblem inside 61.9% safe circle · 100% registered android-design-tokens.md colors', 40, 66);

  // Row 1: 192px Full-bleed + Safe-zone guide + Launcher Mask Simulations
  const r1Y = 104;
  ctx.fillStyle = '#4A5262';
  ctx.font = '600 12px -apple-system, BlinkMacSystemFont, sans-serif';

  // 1) Full-bleed 192px
  ctx.fillText('192px Full-Bleed (xxxhdpi)', 40, r1Y - 10);
  ctx.drawImage(img, 40, r1Y, 192, 192);

  // 2) Safe-Zone Guide (61.9% emblem + 66% adaptive safe circle)
  ctx.fillText('192px Safe-Zone Guide (62% / 66%)', 268, r1Y - 10);
  ctx.drawImage(img, 268, r1Y, 192, 192);
  ctx.save();
  ctx.strokeStyle = 'rgba(255,255,255,0.65)';
  ctx.lineWidth = 1.5;
  ctx.setLineDash([5, 4]);
  ctx.beginPath();
  ctx.arc(268 + 96, r1Y + 96, 192 * 0.33, 0, Math.PI * 2); // 66% diameter
  ctx.stroke();
  ctx.strokeStyle = 'rgba(220,230,251,0.5)';
  ctx.setLineDash([2, 3]);
  ctx.beginPath();
  ctx.arc(268 + 96, r1Y + 96, 192 * 0.31, 0, Math.PI * 2); // 62% diameter
  ctx.stroke();
  ctx.restore();

  // 3) Circle Mask (Pixel / Stock Android)
  ctx.fillText('Circle Mask (Pixel / AOSP)', 496, r1Y - 10);
  drawCircleClip(ctx, img, 496, r1Y, 192);

  // 4) Rounded Square Mask (MIUI / HyperOS ~22% radius)
  ctx.fillText('Rounded Square (MIUI / HyperOS)', 724, r1Y - 10);
  drawRoundedClip(ctx, img, 724, r1Y, 192, 44);

  // 5) Squircle Mask (Samsung One UI / modern OEM)
  ctx.fillText('Squircle Mask (OEM)', 952, r1Y - 10);
  drawSquircleClip(ctx, img, 952, r1Y + 32, 128);

  // Row 2: Exact 1:1 Multi-Density Ladder (144 / 96 / 72 / 48) on light surface card
  ctx.fillStyle = '#ECF1FA';
  ctx.beginPath();
  ctx.roundRect(40, 320, 1040, 204, 20);
  ctx.fill();

  ctx.fillStyle = '#151922';
  ctx.font = '600 13px -apple-system, BlinkMacSystemFont, sans-serif';
  ctx.fillText('1:1 Pixel Density Ladder (Light Surface #ECF1FA)', 60, 346);

  const exactItems = [
    { label: 'xxhdpi 144px', s: 144, x: 64, mode: 'full' },
    { label: 'xhdpi 96px', s: 96, x: 244, mode: 'full' },
    { label: '96px rounded', s: 96, x: 374, mode: 'round' },
    { label: '96px circle', s: 96, x: 504, mode: 'circle' },
    { label: 'hdpi 72px', s: 72, x: 638, mode: 'full' },
    { label: 'mdpi 48px', s: 48, x: 748, mode: 'full' },
    { label: '48px rounded', s: 48, x: 838, mode: 'round' },
    { label: '48px circle', s: 48, x: 944, mode: 'circle' },
  ];
  exactItems.forEach(it => {
    const y = 502 - it.s;
    if (it.mode === 'full') ctx.drawImage(img, it.x, y, it.s, it.s);
    else if (it.mode === 'round') drawRoundedClip(ctx, img, it.x, y, it.s, Math.round(it.s * 0.23));
    else drawCircleClip(ctx, img, it.x, y, it.s);

    ctx.fillStyle = '#4A5262';
    ctx.font = '500 11px -apple-system, BlinkMacSystemFont, sans-serif';
    ctx.fillText(it.label, it.x, 517);
  });

  // Row 3: Dark Wallpaper Preview (bg dark #12141A) + Token Swatches
  ctx.fillStyle = '#EEF1F6';
  ctx.font = '600 13px -apple-system, BlinkMacSystemFont, sans-serif';
  ctx.fillText('Dark Wallpaper Context (#12141A) — Multi-Mask & Multi-Density', 40, 576);

  const darkItems = [
    { label: '144px Rounded', s: 144, x: 40, mode: 'round' },
    { label: '144px Circle', s: 144, x: 214, mode: 'circle' },
    { label: '96px Squircle', s: 96, x: 392, mode: 'squircle' },
    { label: '96px Circle', s: 96, x: 518, mode: 'circle' },
    { label: '48px Rounded', s: 48, x: 646, mode: 'round' },
    { label: '48px Circle', s: 48, x: 728, mode: 'circle' },
  ];
  darkItems.forEach(it => {
    const y = 596 + Math.round((144 - it.s) / 2);
    if (it.mode === 'round') drawRoundedClip(ctx, img, it.x, y, it.s, Math.round(it.s * 0.23));
    else if (it.mode === 'circle') drawCircleClip(ctx, img, it.x, y, it.s);
    else drawSquircleClip(ctx, img, it.x, y, it.s);

    ctx.fillStyle = '#AFB6C3';
    ctx.font = '500 11px -apple-system, BlinkMacSystemFont, sans-serif';
    ctx.fillText(it.label, it.x, 762);
  });

  // Token Swatch Legend (right side of dark section)
  ctx.fillStyle = '#EEF1F6';
  ctx.font = '600 12px -apple-system, BlinkMacSystemFont, sans-serif';
  ctx.fillText('Registered Tokens Used', 830, 592);

  const swatches = [
    { name: 'primary (light)', hex: '#2563EB' },
    { name: 'primary (dark)', hex: '#3D6DED' },
    { name: 'primary-deep (light)', hex: '#1E40AF' },
    { name: 'primary-deep (dark)', hex: '#9FBCFF' },
    { name: 'tag-bg (light)', hex: '#DCE6FB' },
    { name: 'chart-text', hex: '#FFFFFF' },
  ];
  swatches.forEach((sw, idx) => {
    const sy = 608 + idx * 26;
    ctx.fillStyle = sw.hex;
    ctx.beginPath();
    ctx.roundRect(830, sy, 18, 18, 5);
    ctx.fill();
    ctx.fillStyle = '#EEF1F6';
    ctx.font = '500 12px -apple-system, BlinkMacSystemFont, sans-serif';
    ctx.fillText(`${sw.hex}  ${sw.name}`, 858, sy + 13);
  });

  return c.toDataURL('image/png');
}

const img = new Image();
img.onload = () => {
  const results = {};
  for (const t of targets) {
    results[t.file] = renderTarget(img, t.size);
  }
  results['preview-grid.png'] = renderPreviewGrid(img);
  window.webkit.messageHandlers.done.postMessage(results);
};
img.onerror = (e) => {
  window.webkit.messageHandlers.done.postMessage({ error: String(e) });
};
img.src = svgDataUrl;
</script>
</body>
</html>
"""

class Handler: NSObject, WKScriptMessageHandler {
    let outDir: String
    init(outDir: String) { self.outDir = outDir }
    func userContentController(_ ucc: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let dict = message.body as? [String: String] else {
            fputs("ERROR: Invalid response from renderer\n", stderr)
            exit(1)
        }
        if let err = dict["error"] {
            fputs("ERROR: SVG load failed: \(err)\n", stderr)
            exit(1)
        }
        for (filename, dataUrl) in dict {
            guard dataUrl.hasPrefix("data:image/png;base64,") else {
                fputs("ERROR: Unexpected data URL for \(filename)\n", stderr)
                exit(1)
            }
            let b64 = String(dataUrl.dropFirst("data:image/png;base64,".count))
            guard let bytes = Data(base64Encoded: b64) else {
                fputs("ERROR: Base64 decode failed for \(filename)\n", stderr)
                exit(1)
            }
            let outPath = "\(outDir)/\(filename)"
            do {
                try bytes.write(to: URL(fileURLWithPath: outPath))
            } catch {
                fputs("ERROR: Write failed for \(outPath): \(error)\n", stderr)
                exit(1)
            }
        }
        exit(0)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let cfg = WKWebViewConfiguration()
let handler = Handler(outDir: outDir)
cfg.userContentController.add(handler, name: "done")
let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 1200, height: 800), configuration: cfg)
webView.loadHTMLString(html, baseURL: nil)
app.run()
SWIFT_EOF

/usr/bin/swift "${TMP_SWIFT}" "${SVG_FILE}" "${SCRIPT_DIR}"

echo "=== Verification: Dimensions, Alpha, Format, and Corner Full-Bleed Check ==="
for spec in "mdpi-48.png:48" "hdpi-72.png:72" "xhdpi-96.png:96" "xxhdpi-144.png:144" "xxxhdpi-192.png:192"; do
  name="${spec%%:*}"
  expected="${spec##*:}"
  fpath="${SCRIPT_DIR}/${name}"
  file "${fpath}"
  w="$(sips -g pixelWidth "${fpath}" | awk '/pixelWidth/{print $2}')"
  h="$(sips -g pixelHeight "${fpath}" | awk '/pixelHeight/{print $2}')"
  a="$(sips -g hasAlpha "${fpath}" | awk '/hasAlpha/{print $2}')"
  if [[ "${w}" != "${expected}" || "${h}" != "${expected}" || "${a}" != "yes" ]]; then
    echo "ERROR: ${name} mismatch (got ${w}x${h} hasAlpha=${a}, expected ${expected}x${expected} yes)" >&2
    exit 1
  fi
done

file "${SCRIPT_DIR}/preview-grid.png"

# Verify opaque full-bleed corners (no transparent fringe or white thumbnail border)
/usr/bin/swift - "${SCRIPT_DIR}" << 'VERIFY_EOF'
import AppKit
import Foundation

let dir = CommandLine.arguments[1]
let files = ["mdpi-48.png", "hdpi-72.png", "xhdpi-96.png", "xxhdpi-144.png", "xxxhdpi-192.png"]
for f in files {
    let url = URL(fileURLWithPath: "\(dir)/\(f)")
    let rep = NSBitmapImageRep(data: try! Data(contentsOf: url))!
    let w = rep.pixelsWide, h = rep.pixelsHigh
    let corners = [(0,0), (w-1,0), (0,h-1), (w-1,h-1)]
    var desc: [String] = []
    for (x, y) in corners {
        let c = rep.colorAt(x: x, y: y)!
        let r = Int(round(c.redComponent * 255))
        let g = Int(round(c.greenComponent * 255))
        let b = Int(round(c.blueComponent * 255))
        let a = c.alphaComponent
        if a < 0.99 || b < 150 || (r > 240 && g > 240 && b > 240) {
            fputs("ERROR: \(f) corner (\(x),\(y)) looks invalid: #\(String(format: "%02X%02X%02X", r, g, b)) a=\(a)\n", stderr)
            exit(1)
        }
        desc.append(String(format: "#%02X%02X%02X(a=%.0f%%)", r, g, b, a * 100))
    }
    print("OK \(f) [\(w)x\(h), \(rep.bitsPerSample)-bit, \(rep.samplesPerPixel)ch RGBA] corners: \(desc.joined(separator: " "))")
}
VERIFY_EOF

echo "Done. All assets generated cleanly in ${SCRIPT_DIR}."
