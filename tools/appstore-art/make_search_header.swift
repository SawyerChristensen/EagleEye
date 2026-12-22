// Renders Politica's App Store creative assets: the app's brand gradient, the
// embossed white Capitol logo, and a bold serif "Politica" title to its right.
//
//   swift tools/appstore-art/make_search_header.swift [output.png] [--header] [--guides]
//
// Default is the search results image; --header makes the product page header.
// Specs (App Store Connect › Creative assets and GET /v1/appAssetLibraryRefData,
// checked 2026-12-21), no alpha in either:
// - Search results (APP_STORE_SEARCH_RESULTS_ASSET): 3:2, up to 3840×2560, JPEG or PNG.
//   Key art inside the 2168×1030 safe area at (836, 765).
// - Product page header (PRODUCT_PAGE_HEADER_ASSET): 21:9, exactly 3840×1646, PNG.
//   Key art inside the 1646×661 safe area at (1097, 493).
// --guides draws the safe area in red so the layout can be checked; never upload that version.

import AppKit
import CoreText

let args = CommandLine.arguments.dropFirst()
let showGuides = args.contains("--guides")
let isHeader = args.contains("--header")
let output = args.first { !$0.hasPrefix("--") } ?? (isHeader ? "product-page-header.png" : "search-header.png")

let repo = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let logoURL = repo.appendingPathComponent("EagleEye/PoliticaAppIcon.icon/Assets/CongressIconEmbossed 2.png")

let W = 3840, H = isHeader ? 1646 : 2560
let safe = isHeader                                           // top-left origin
    ? CGRect(x: 1097, y: 493, width: 1646, height: 661)
    : CGRect(x: 836, y: 765, width: 2168, height: 1030)

// Layout, in pixels. The lockup fills the same share of each safe area's width.
let fontSize: CGFloat = 320 * safe.width / 2168
let logoToCapHeight: CGFloat = 2.4    // logo height as a multiple of the title's cap height
let gapToCapHeight: CGFloat = 0.5     // space between logo and title, same unit
// The system serif picks New York's high-contrast display cut at this size, and its
// hairlines vanish when the App Store shows the image small. Use the sturdier text cut
// (installed with Apple's New York download).
let titleFontName = ProcessInfo.processInfo.environment["TITLE_FONT"] ?? "NewYorkSmall-Bold"

let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
guard let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
                          space: srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
    fatalError("no context")
}

// CoreGraphics is bottom-left; convert a top-left y.
func flipY(_ y: CGFloat) -> CGFloat { CGFloat(H) - y }

// Background: ContentView.brandGradient (topLeading → bottomTrailing).
func hsb(_ h: CGFloat, _ s: CGFloat, _ b: CGFloat) -> CGColor {
    NSColor(colorSpace: .sRGB, hue: h / 360, saturation: s, brightness: b, alpha: 1).cgColor
}
let gradient = CGGradient(colorsSpace: srgb,
                          colors: [hsb(207, 1, 0.9), hsb(213, 1, 0.25)] as CFArray,
                          locations: [0, 1])!
ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: H), end: CGPoint(x: W, y: 0), options: [])

// Title: New York Bold, the app's .serif design.
guard let font = NSFont(name: titleFontName, size: fontSize) else { fatalError("font \(titleFontName) is not installed") }
let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Politica", attributes: [
    .font: font, .foregroundColor: NSColor.white,
]))
let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds) // relative to the baseline origin
let capHeight = font.capHeight

// Logo, trimmed to its visible pixels.
guard let src = CGImageSourceCreateWithURL(logoURL as CFURL, nil),
      let logoFull = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("no logo at \(logoURL.path)") }
func opaqueBounds(_ image: CGImage) -> CGRect {
    let w = image.width, h = image.height
    var px = [UInt8](repeating: 0, count: w * h * 4)
    let c = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    var minX = w, minY = h, maxX = -1, maxY = -1
    for y in 0..<h { for x in 0..<w where px[(y * w + x) * 4 + 3] > 8 {
        minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
    } }
    // Bitmap rows run top-down in memory.
    return CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
}
let logo = logoFull.cropping(to: opaqueBounds(logoFull))!
let logoH = capHeight * logoToCapHeight
let logoW = logoH * CGFloat(logo.width) / CGFloat(logo.height)
let gap = capHeight * gapToCapHeight

// Center the lockup on the canvas; the safe area is centered too.
let lockupW = logoW + gap + ink.width
let left = (CGFloat(W) - lockupW) / 2
let midY = safe.midY                               // top-left space
// Logo and title share one vertical center: the middle of the title's ink.
let logoRect0Y = midY - logoH / 2                  // top-left space
let baselineY = midY + (ink.minY + ink.maxY) / 2   // ink.maxY is above the baseline
let logoRect = CGRect(x: left, y: logoRect0Y, width: logoW, height: logoH)
let textX = left + logoW + gap - ink.minX

let shadow = NSColor.black.withAlphaComponent(0.25).cgColor

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 60, color: shadow)
ctx.textPosition = CGPoint(x: textX, y: flipY(baselineY))
CTLineDraw(line, ctx)
ctx.restoreGState()

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 60, color: shadow)
ctx.interpolationQuality = .high
ctx.draw(logo, in: CGRect(x: logoRect.minX, y: flipY(logoRect.maxY), width: logoW, height: logoH))
ctx.restoreGState()

if showGuides {
    ctx.setStrokeColor(NSColor.red.cgColor)
    ctx.setLineWidth(6)
    ctx.stroke(CGRect(x: safe.minX, y: flipY(safe.maxY), width: safe.width, height: safe.height))
}

let lockup = CGRect(x: left, y: midY - max(logoH, ink.height) / 2, width: lockupW, height: max(logoH, ink.height))
print("lockup \(Int(lockup.minX)),\(Int(lockup.minY)) \(Int(lockup.width))×\(Int(lockup.height)); inside safe area: \(safe.contains(lockup))")

let image = ctx.makeImage()!
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: output) as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
guard CGImageDestinationFinalize(dest) else { fatalError("could not write \(output)") }
print("wrote \(output) (\(W)×\(H))")
