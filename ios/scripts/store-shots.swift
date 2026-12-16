// Puts each App Store caption above its screen, on the app's felt, at the 6.9-inch size (1320 x 2868, no
// transparency). Run from ios/:
//   swift scripts/store-shots.swift
// It reads the plain simulator pictures in store/screenshots/raw/ and writes store/screenshots/<name>.png.
// How the plain pictures are taken is in store/screenshots/README.md.
import AppKit

let canvas = CGSize(width: 1320, height: 2868)
let shots: [(name: String, caption: String)] = [
    ("1-clock", "Blinds that rise on time"),
    ("2-table", "Big digits for the whole table"),
    ("3-bank", "Who paid, who's out"),
    ("4-payouts", "Adds up to the cent"),
    ("5-settle-up", "The fewest payments, everyone square"),
    ("6-lock-screen", "Keeps time with the phone locked"),
    ("7-odds", "Who's ahead, and by how much"),
    ("8-chip-set", "Stacks from the chips you own"),
]

func color(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}
let feltDeep = color(0x072A20), darkGreen = color(0x0D4F3C), feltEdge = color(0x5AA88C), cardWhite = color(0xF5F5F5)

let fontFile = URL(fileURLWithPath: "PokerPayout/Fonts/barlow_condensed_bold.ttf") as CFURL
guard let descriptor = (CTFontManagerCreateFontDescriptorsFromURL(fontFile) as? [CTFontDescriptor])?.first else { fatalError("no caption font") }
let font = CTFontCreateWithFontDescriptor(descriptor, 132, nil) as NSFont

let raw = URL(fileURLWithPath: "store/screenshots/raw")
let out = URL(fileURLWithPath: "store/screenshots")
var missing = 0

for shot in shots {
    guard let data = try? Data(contentsOf: raw.appendingPathComponent(shot.name + ".png")),
          let screen = NSBitmapImageRep(data: data)?.cgImage else {
        print("missing raw/\(shot.name).png"); missing += 1; continue
    }
    let context = CGContext(data: nil, width: Int(canvas.width), height: Int(canvas.height), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    NSGradient(starting: feltDeep, ending: darkGreen)!.draw(in: NSRect(origin: .zero, size: canvas), angle: 90)

    // The caption: centred in the top band, on one line or two
    let band: CGFloat = 440
    let style = NSMutableParagraphStyle()
    style.alignment = .center
    style.lineHeightMultiple = 0.95
    let text = NSAttributedString(string: shot.caption, attributes: [.font: font, .foregroundColor: cardWhite, .paragraphStyle: style])
    let width = canvas.width - 160
    let height = ceil(text.boundingRect(with: CGSize(width: width, height: band), options: [.usesLineFragmentOrigin]).height)
    precondition(height <= band - 80, "\(shot.name): the caption doesn't fit")
    text.draw(with: CGRect(x: 80, y: canvas.height - 40 - (band - 40 + height) / 2, width: width, height: height), options: [.usesLineFragmentOrigin])

    // The screen below it, whole. A sideways one is turned to stand upright, so it stays large.
    let sideways = screen.width > screen.height
    let shape = sideways ? CGSize(width: screen.height, height: screen.width) : CGSize(width: screen.width, height: screen.height)
    let scale = min((canvas.width - 160) / shape.width, (canvas.height - band - 80) / shape.height)
    let size = CGSize(width: shape.width * scale, height: shape.height * scale)
    let frame = CGRect(x: (canvas.width - size.width) / 2, y: canvas.height - band - size.height, width: size.width, height: size.height)
    let rounded = CGPath(roundedRect: frame, cornerWidth: 110, cornerHeight: 110, transform: nil)
    context.saveGState()
    context.addPath(rounded)
    context.clip()
    context.interpolationQuality = .high
    if sideways {
        context.translateBy(x: frame.minX, y: frame.maxY)
        context.rotate(by: -.pi / 2)
        context.draw(screen, in: CGRect(x: 0, y: 0, width: frame.height, height: frame.width))
    } else {
        context.draw(screen, in: frame)
    }
    context.restoreGState()
    context.addPath(rounded)
    context.setStrokeColor(feltEdge.cgColor)
    context.setLineWidth(6)
    context.strokePath()

    let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
    try png.write(to: out.appendingPathComponent(shot.name + ".png"))
    print("\(shot.name).png")
}
exit(missing == 0 ? 0 : 1)
