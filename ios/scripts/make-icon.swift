// Makes the app icon from the Android app's own vector (app/src/main/res/drawable/ic_launcher_foreground.xml)
// on its background green, at 1024 px with no transparency, as the App Store wants it. Run from ios/:
//   swift scripts/make-icon.swift
// (it reads the Android drawable and writes PokerPayout/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png).
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Draws Android's adaptive icon (viewport 1080, foreground group scaled 0.75 about the centre) at 1024 px,
// opaque, on its background green.
let size = 1024
let xml = try! String(contentsOfFile: "../app/src/main/res/drawable/ic_launcher_foreground.xml", encoding: .utf8)
let paths = xml.components(separatedBy: "android:pathData=\"").dropFirst().map { $0.components(separatedBy: "\"")[0] }
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
ctx.setFillColor(CGColor(srgbRed: 0x35/255, green: 0x65/255, blue: 0x4D/255, alpha: 1))
ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
// Android's y runs down; flip, then the viewport, then the group's scale and translate
ctx.translateBy(x: 0, y: CGFloat(size))
// The middle 72 of the icon's 108 units, as Android's launchers and the Play Store icon show it
ctx.scaleBy(x: CGFloat(size) / 720, y: -CGFloat(size) / 720)
ctx.translateBy(x: -180 + 135, y: -180 + 135)
ctx.scaleBy(x: 0.75, y: 0.75)
ctx.setFillColor(CGColor(srgbRed: 0xFE/255, green: 0xFE/255, blue: 0xFE/255, alpha: 1))
for data in paths {
    let path = CGMutablePath()
    let scanner = Scanner(string: String(data))
    scanner.charactersToBeSkipped = CharacterSet(charactersIn: " ,\n")
    var command: Character = "M"
    func number() -> CGFloat { CGFloat(scanner.scanDouble()!) }
    while !scanner.isAtEnd {
        if let c = scanner.scanCharacter(), c.isLetter { command = c } else { scanner.currentIndex = scanner.string.index(before: scanner.currentIndex) }
        switch command {
        case "M": path.move(to: CGPoint(x: number(), y: number())); command = "L"
        case "L": path.addLine(to: CGPoint(x: number(), y: number()))
        case "C":
            let a = CGPoint(x: number(), y: number()), b = CGPoint(x: number(), y: number()), e = CGPoint(x: number(), y: number())
            path.addCurve(to: e, control1: a, control2: b)
        case "Z", "z": path.closeSubpath()
        default: fatalError("command \(command)")
        }
    }
    ctx.addPath(path)
    ctx.fillPath()
}
let image = ctx.makeImage()!
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: "PokerPayout/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
CGImageDestinationFinalize(dest)
