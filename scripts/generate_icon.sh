#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
RES_DIR="$ROOT_DIR/Resources"
ICONSET_DIR="$RES_DIR/AppIcon.iconset"
BASE_PNG="$RES_DIR/AppIcon-1024.png"
ICNS_PATH="$RES_DIR/AppIcon.icns"

mkdir -p "$RES_DIR"

TMP_DIR="$(mktemp -d /tmp/picpi-icon.XXXXXX)"
TMP_SWIFT="$TMP_DIR/render.swift"
trap 'rm -rf "$TMP_DIR"' EXIT

cat > "$TMP_SWIFT" <<'SWIFT'
import AppKit
import Foundation

guard CommandLine.arguments.count > 1 else {
    fputs("Missing output png path\n", stderr)
    exit(1)
}

let outputPath = CommandLine.arguments[1]
let size = CGFloat(1024)
let canvas = NSRect(x: 0, y: 0, width: size, height: size)
let insetRect = canvas.insetBy(dx: 36, dy: 36)

let image = NSImage(size: canvas.size)
image.lockFocus()

// Rounded square app icon background.
let rounded = NSBezierPath(roundedRect: insetRect, xRadius: 220, yRadius: 220)
rounded.addClip()

let gradient = NSGradient(colors: [
    NSColor(calibratedRed: 0.15, green: 0.28, blue: 0.86, alpha: 1.0),
    NSColor(calibratedRed: 0.12, green: 0.56, blue: 0.90, alpha: 1.0),
    NSColor(calibratedRed: 0.06, green: 0.73, blue: 0.67, alpha: 1.0)
])
gradient?.draw(in: rounded, angle: 38)

let glow = NSBezierPath(ovalIn: NSRect(x: 170, y: 590, width: 680, height: 300))
NSColor.white.withAlphaComponent(0.11).setFill()
glow.fill()

let strokeColor = NSColor.white.withAlphaComponent(0.96)
strokeColor.setStroke()

// Main photo frame.
let photoRect = NSRect(x: 186, y: 214, width: 586, height: 530)
let photoFrame = NSBezierPath(roundedRect: photoRect, xRadius: 86, yRadius: 86)
photoFrame.lineWidth = 34
photoFrame.lineCapStyle = .round
photoFrame.lineJoinStyle = .round
photoFrame.stroke()

// Sun circle.
let sun = NSBezierPath(ovalIn: NSRect(x: photoRect.minX + 72, y: photoRect.maxY - 130, width: 72, height: 72))
NSColor.white.setFill()
sun.fill()

// Mountains line.
let mountains = NSBezierPath()
mountains.move(to: NSPoint(x: photoRect.minX + 26, y: photoRect.minY + 110))
mountains.line(to: NSPoint(x: photoRect.minX + 170, y: photoRect.minY + 258))
mountains.line(to: NSPoint(x: photoRect.minX + 292, y: photoRect.minY + 136))
mountains.line(to: NSPoint(x: photoRect.minX + 430, y: photoRect.minY + 286))
mountains.line(to: NSPoint(x: photoRect.maxX - 22, y: photoRect.minY + 120))
mountains.lineWidth = 34
mountains.lineCapStyle = .round
mountains.lineJoinStyle = .round
mountains.stroke()

// Top-right pi mark (replacing plus) in the same line style.
let piTopY = photoRect.maxY + 118
let piLeftX = photoRect.maxX - 12
let piWidth: CGFloat = 130
let piBottomY = piTopY - 122

let piMark = NSBezierPath()
piMark.lineWidth = 30
piMark.lineCapStyle = .round
piMark.lineJoinStyle = .round
piMark.move(to: NSPoint(x: piLeftX, y: piTopY))
piMark.line(to: NSPoint(x: piLeftX + piWidth, y: piTopY))
piMark.move(to: NSPoint(x: piLeftX + 18, y: piTopY))
piMark.line(to: NSPoint(x: piLeftX + 18, y: piBottomY + 20))
piMark.move(to: NSPoint(x: piLeftX + piWidth - 18, y: piTopY))
piMark.line(to: NSPoint(x: piLeftX + piWidth - 18, y: piBottomY))
piMark.line(to: NSPoint(x: piLeftX + piWidth + 8, y: piBottomY - 10))
piMark.stroke()

image.unlockFocus()

guard
    let tiff = image.tiffRepresentation,
    let rep = NSBitmapImageRep(data: tiff),
    let pngData = rep.representation(using: .png, properties: [:])
else {
    fputs("Failed to render icon image\n", stderr)
    exit(1)
}

do {
    try pngData.write(to: URL(fileURLWithPath: outputPath))
} catch {
    fputs("Failed to write icon png: \(error)\n", stderr)
    exit(1)
}
SWIFT

swift "$TMP_SWIFT" "$BASE_PNG"

rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

render_size() {
  local size="$1"
  local filename="$2"
  sips -z "$size" "$size" "$BASE_PNG" --out "$ICONSET_DIR/$filename" >/dev/null
}

render_size 16  "icon_16x16.png"
render_size 32  "icon_16x16@2x.png"
render_size 32  "icon_32x32.png"
render_size 64  "icon_32x32@2x.png"
render_size 128 "icon_128x128.png"
render_size 256 "icon_128x128@2x.png"
render_size 256 "icon_256x256.png"
render_size 512 "icon_256x256@2x.png"
render_size 512 "icon_512x512.png"
render_size 1024 "icon_512x512@2x.png"

iconutil -c icns "$ICONSET_DIR" -o "$ICNS_PATH"

echo "Generated: $ICNS_PATH"
