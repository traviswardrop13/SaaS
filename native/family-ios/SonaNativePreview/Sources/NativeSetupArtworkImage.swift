#if canImport(UIKit)
import SwiftUI
import UIKit

/// Canonical authored artwork only. The global bundle preserves paths below
/// /assets directly (crafted/..., books/..., adventure/...). The two setup
/// originals outside those directories have dedicated, collision-free names.
enum NativeSetupArtworkLoader {
    private static let cache = NSCache<NSString, UIImage>()
    static func image(path: String, crop: CGRect? = nil) -> UIImage? {
        let key = (path + (crop.map { "#\($0)" } ?? "")) as NSString
        if let held = cache.object(forKey: key) { return held }
        let special = ["/assets/rachel-wardrop-profile.jpg": "setup-rachel", "/icon-192.png": "setup-app-icon"]
        var original: UIImage?
        if let name = special[path] { original = UIImage(named: name) }
        else if path.hasPrefix("/assets/") {
            let relative = String(path.dropFirst("/assets/".count))
            let pieces = relative.split(separator: "/", omittingEmptySubsequences: false)
            guard !pieces.isEmpty, pieces.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }),
                  relative.range(of: "%|:|\\\\", options: .regularExpression) == nil else { return nil }
            if let bundle = Bundle.main.resourceURL {
                original = UIImage(contentsOfFile: bundle.appendingPathComponent(relative).path)
            }
            if original == nil { original = UIImage(named: URL(fileURLWithPath: relative).deletingPathExtension().lastPathComponent) }
        }
        guard let original else { return nil }
        let result: UIImage
        if let crop {
            guard let cg = original.cgImage?.cropping(to: crop) else { return nil }
            result = UIImage(cgImage: cg, scale: original.scale, orientation: original.imageOrientation)
        } else { result = original }
        cache.setObject(result, forKey: key)
        return result
    }
}

struct NativeSetupArtworkImage: View {
    let path: String
    var contentMode: ContentMode = .fit
    var body: some View {
        Group {
            if let image = NativeSetupArtworkLoader.image(path: path) {
                Image(uiImage: image).resizable().aspectRatio(contentMode: contentMode)
            } else {
                // The shipping page leaves failed artwork empty; it does not
                // substitute a new illustration or move the parent's controls.
                Color.clear
            }
        }
    }
}

enum NativeSetupArtworkStyle {
    static let ink = color(0x3d342e), muted = color(0x786959), coral = color(0xbe533e)
    static func color(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

struct NativeSetupRachelView: View {
    let compact: Bool
    @Environment(\.setupZoom) private var zoom
    var body: some View {
        VStack(spacing: 0) {
            SetupTitle(text: "Built with Rachel,", compact: compact)
            Text("a pediatric speech-language pathologist")
                .font(.system(compact ? .title3 : .title2, design: .rounded).weight(.bold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 300 * zoom)
            GeometryReader { area in
                let width = min(area.size.width * 0.8, area.size.height * 0.72, 320 * zoom)
                let frame = ArchShape()
                Color.clear
                    .overlay(NativeSetupArtworkImage(path: "/assets/rachel-wardrop-profile.jpg", contentMode: .fill))
                    .clipShape(frame)
                    .padding(9)
                    .background(frame.fill(Color.white).shadow(color: SetupStage.color(0x6e4600).opacity(0.3), radius: 11, y: 9))
                    .frame(width: width, height: min(width * 1.36, area.size.height))
                    .overlay(alignment: .bottomLeading) {
                        SetupPicture(name: "echo-welcome").frame(width: width * 0.56).offset(x: -width * 0.24, y: width * 0.1)
                    }
                    .frame(width: area.size.width, height: area.size.height)
            }
            .padding(.vertical, compact ? 10 : 18)
            .accessibilityHidden(true)
            Text("Rachel Wardrop, MS, CF-SLP")
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.bottom, 8)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("setup-rachel")
    }

    private struct ArchShape: Shape {
        func path(in rect: CGRect) -> Path {
            let top = rect.width / 2
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.minY + top))
            path.addArc(center: CGPoint(x: rect.midX, y: rect.minY + top), radius: top,
                        startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - 24))
            path.addQuadCurve(to: CGPoint(x: rect.maxX - 24, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + 24, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - 24), control: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
            return path
        }
    }
}
#endif
