#if DEBUG || SONA_STUDIO
import SwiftUI

/// Original coloring pages share the same local, closed regions as the editor
/// and the child's finished vehicle. No paths or artwork come from chat.
struct StudioArtLayer: Identifiable, Decodable {
    let id, label, path: String
    let ink: Int
}

enum StudioArt {
    private static let pages: [String: [StudioArtLayer]] = {
        let bundle = Bundle.main
        let file = bundle.url(forResource: "StudioArt", withExtension: "json", subdirectory: "Content")
            ?? bundle.url(forResource: "StudioArt", withExtension: "json")
        guard let file, let data = try? Data(contentsOf: file) else { return [:] }
        return (try? JSONDecoder().decode([String:[StudioArtLayer]].self, from: data)) ?? [:]
    }()
    static func layers(_ picture: String) -> [StudioArtLayer] { pages[picture] ?? [] }

    // Decode the bundled paths once. This deliberately accepts only the tiny
    // geometry vocabulary in StudioArt.json, with a fixed 320 by 240 artboard.
    static func parse(_ text: String) -> Path? {
        var tokens = text.split(separator: " ").makeIterator()
        func point() -> CGPoint? {
            guard let a = tokens.next(), let b = tokens.next(),
                  let x = Double(a), let y = Double(b),
                  (0...340).contains(x), (0...260).contains(y) else { return nil }
            return CGPoint(x: x, y: y)
        }
        guard tokens.next() == "M", let origin = point() else { return nil }
        var path = Path()
        path.move(to: origin)
        while let command = tokens.next() {
            if command == "Z" {
                guard tokens.next() == nil else { return nil }
                path.closeSubpath()
                return path
            }
            guard let p = point() else { return nil }
            switch command {
            case "L": path.addLine(to: p)
            case "Q":
                guard let end = point() else { return nil }
                path.addQuadCurve(to: end, control: p)
            case "C":
                guard let q = point(), let end = point() else { return nil }
                path.addCurve(to: end, control1: p, control2: q)
            default: return nil
            }
        }
        return nil
    }

    private static let paths = pages.mapValues { layers in
        layers.compactMap { layer in parse(layer.path).map { (layer, $0) } }
    }
    static func regions(_ picture: String) -> [(StudioArtLayer, Path)] { paths[picture] ?? [] }

    static func hit(_ picture: String, at point: CGPoint, size: CGSize) -> StudioArtLayer? {
        guard size.width > 0, size.height > 0 else { return nil }
        let touch = CGPoint(x: point.x * 320 / size.width, y: point.y * 240 / size.height)
        return regions(picture).last(where: { $0.1.contains(touch) })?.0
    }

    static func color(_ palette: [String], _ index: Int) -> Color {
        guard palette.indices.contains(index), let rgb = UInt32(palette[index], radix: 16) else { return .white }
        return Color(red: Double(rgb >> 16 & 255)/255, green: Double(rgb >> 8 & 255)/255, blue: Double(rgb & 255)/255)
    }

    static func name(_ palette: [String], _ index: Int) -> String {
        guard palette.indices.contains(index) else { return "Eraser" }
        let names: [String: String] = [
            "FF7354":"Coral", "2BBAC3":"Teal", "FFAD4B":"Apricot", "A775EB":"Purple",
            "9CE8F4":"Sky", "FFDD62":"Yellow", "34466C":"Navy", "FFF8E6":"Cream",
            "2EABEE":"Blue", "2BD4BB":"Turquoise", "506DE4":"Indigo", "FF8860":"Peach",
            "98F1F1":"Light blue", "FFDA4F":"Gold", "253C74":"Midnight blue", "F4FFFA":"Snow",
            "F05892":"Pink", "9273ED":"Violet", "54CEE0":"Aqua", "FF9873":"Peach",
            "F5BBE9":"Lilac", "FFDF74":"Yellow", "4D356F":"Plum", "FFF6FA":"Blush",
            "2EC49B":"Jade", "54ABEE":"Blue", "FA8456":"Coral", "9AC846":"Lime",
            "B9F5C9":"Mint", "FFDC59":"Gold", "225167":"Deep blue", "F9FFF3":"Ivory"
        ]
        return names[palette[index].uppercased()] ?? "Color \(index + 1)"
    }
}

#if !STUDIO_ART_GEOMETRY_ONLY
struct StudioVehicle: View {
    let picture: String
    let paints: [String:Int]
    let palette: [String]
    let filled: Bool
    var decals: [String] = []

    private var badge: CGPoint {
        switch picture {
        case "rocket": return CGPoint(x: 120, y: 125)
        case "rover": return CGPoint(x: 166, y: 142)
        case "sub": return CGPoint(x: 133, y: 118)
        case "boat": return CGPoint(x: 196, y: 103)
        case "plane": return CGPoint(x: 72, y: 79)
        case "train": return CGPoint(x: 90, y: 147)
        default: return CGPoint(x: 277, y: 195)
        }
    }

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 320, y: size.height / 240)
            for (layer, path) in StudioArt.regions(picture) {
                let color = paints[layer.id] ?? (filled ? layer.ink : -1)
                context.fill(path, with: .color(StudioArt.color(palette, color)))
                context.stroke(path, with: .color(Color(red: 0.141, green: 0.212, blue: 0.333)),
                               style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }
            if let index = paints["decal"], decals.indices.contains(index) {
                let frame = CGRect(x: badge.x-21, y: badge.y-21, width: 42, height: 42)
                let ring = Path(ellipseIn: frame)
                context.fill(ring, with: .color(.white))
                context.stroke(ring, with: .color(StudioArt.color(palette,6)), lineWidth: 3)
                context.draw(Text(decals[index]).font(.system(size:28)), at:badge)
            }
        }
        .aspectRatio(4/3 as CGFloat, contentMode: .fit)
        .accessibilityLabel(Text(picture.capitalized))
    }
}

/// All changes stay within this activity's child-scoped binding. Only the
/// enclosing game may advance a turn, and only the speech gate counts reps.
struct StudioColorCanvas: View {
    let picture: String
    @Binding var paints: [String:Int]
    let palette: [String]
    let minimum: Int
    let onReady: (Bool) -> Void
    var decals: [String] = []
    @State private var tool = 0
    @State private var undo: [[String:Int]] = []
    @State private var redo: [[String:Int]] = []
    @State private var status = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var layers: [StudioArtLayer] { StudioArt.layers(picture) }
    private var count: Int { layers.filter { palette.indices.contains(paints[$0.id] ?? -1) }.count }
    private var threshold: Int { max(1, min(minimum, layers.count)) }
    private var ink: Color { StudioArt.color(palette, 6) }
    private var colorName: String { StudioArt.name(palette, tool) }
    private var prompt: String {
        if count >= threshold { return status.isEmpty ? "Keep coloring or move on" : status }
        let remaining = threshold - count
        if tool == -1 { return "Tap to erase" }
        if count == 0 { return remaining == 1 ? "Tap a part to color it" : "Tap to color \(remaining) parts" }
        return remaining == 1 ? "Color one more part" : "Color \(remaining) more parts"
    }

    var body: some View {
        VStack(spacing: 9) {
            HStack {
                Text(prompt)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                if count >= threshold { Image(systemName: "checkmark.seal.fill").accessibilityHidden(true) }
                Text("\(count) / \(layers.count)")
                    .font(.system(.callout, design: .rounded).weight(.heavy))
                    .accessibilityLabel("\(count) of \(layers.count) parts colored")
            }
            .foregroundStyle(ink)
            .accessibilityElement(children: .combine)
            StudioVehicle(picture: picture, paints: paints, palette: palette, filled: false, decals: decals)
                .background(.white, in: RoundedRectangle(cornerRadius: 24))
                .overlay {
                    GeometryReader { proxy in
                        Color.clear.contentShape(Rectangle())
                            .simultaneousGesture(DragGesture(minimumDistance: 0).onEnded { touch in
                                guard abs(touch.translation.width) < 12, abs(touch.translation.height) < 12,
                                      let layer = StudioArt.hit(picture, at: touch.location, size: proxy.size) else { return }
                                paint(layer)
                            })
                    }
                }
                .accessibilityHidden(true)
                .accessibilityIdentifier("studio-color-art")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 4) {
                ForEach(palette.indices, id: \.self) { index in swatch(index) }
            }
            HStack(spacing: 4) {
                actionButton("Undo", "arrow.uturn.backward", undo.isEmpty) {
                    guard let last = undo.popLast() else { return }
                    redo.append(paints)
                    paints = last
                    status = "Undone"
                }
                actionButton("Redo", "arrow.uturn.forward", redo.isEmpty) {
                    guard let next = redo.popLast() else { return }
                    undo.append(paints)
                    paints = next
                    status = "Restored"
                }
                actionButton("Eraser", "pencil.slash", false) {
                    tool = -1
                    status = "Tap to erase"
                }
                .background(tool == -1 ? ink.opacity(0.15) : Color.clear, in: Circle())
                actionButton("Clear picture", "trash", paints.isEmpty) {
                    record()
                    paints = [:]
                    status = "Cleared"
                }
                Spacer(minLength: 0)
                Menu {
                    ForEach(layers) { layer in
                        Button {
                            paint(layer)
                        } label: {
                            Text(layer.label + " · " + (paints[layer.id].map { StudioArt.name(palette, $0) } ?? "Blank"))
                        }
                    }
                } label: {
                    Image(systemName: "list.bullet").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Choose a part to " + (tool == -1 ? "erase" : "paint " + colorName))
                .accessibilityIdentifier("studio-color-parts")
            }
            .foregroundStyle(ink).tint(ink)
            if !decals.isEmpty { stickerTray }
        }
        .buttonStyle(.plain)
        .onAppear { onReady(count >= threshold) }
        .onChange(of: paints) { _ in onReady(count >= threshold) }
        .onChange(of: picture) { _ in
            tool = 0
            undo = []
            redo = []
            status = ""
            onReady(count >= threshold)
        }
    }

    private var stickerTray: some View {
        VStack(spacing: 6) {
            Text("Choose a sticker").font(.system(.subheadline, design: .rounded).weight(.bold))
            HStack(spacing: 5) {
                ForEach(decals.indices, id: \.self) { i in
                    let selected = paints["decal"] == i
                    Button {
                        record()
                        paints["decal"] = selected ? nil : i
                        status = selected ? "Sticker removed" : "Sticker added"
                    } label: {
                        Text(decals[i]).font(.system(size: 25))
                            .frame(width:44,height:44).background(.white, in: Circle())
                            .overlay(Circle().strokeBorder(ink.opacity(selected ? 1.0 : 0.12), lineWidth:selected ? 3 : 1))
                    }
                    .accessibilityLabel((selected ? "Remove " : "Add ") + decals[i] + " sticker")
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("studio-sticker-\(i)")
                }
            }
        }
    }

    private func swatch(_ index: Int) -> some View {
        let selected = tool == index
        return Button {
            tool = index
            status = StudioArt.name(palette, index)
        } label: {
            Capsule().fill(StudioArt.color(palette, index))
                .overlay(Capsule().strokeBorder(ink.opacity(0.25), lineWidth: 1))
                .overlay {
                    if selected {
                        Image(systemName: "checkmark").font(.caption.bold())
                            .foregroundStyle(ink).frame(width: 21, height: 21).background(.white, in: Circle())
                    }
                }
                .frame(height: 36)
                .padding(.horizontal, 4)
                .frame(height: 44)
                .contentShape(Rectangle())
                .overlay(Capsule().strokeBorder(selected ? ink : .clear, lineWidth: 2))
        }
        .accessibilityLabel(StudioArt.name(palette, index))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("studio-ink-\(index)")
    }

    private func actionButton(_ label: String, _ glyph: String, _ disabled: Bool,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: glyph).font(.headline).frame(width: 44, height: 44)
                .opacity(disabled ? 0.34 : 1)
        }
        .disabled(disabled)
        .accessibilityLabel(label)
    }

    private func record() {
        if undo.count >= 80 { undo.removeFirst() }
        undo.append(paints)
        redo.removeAll()
    }

    private func paint(_ layer: StudioArtLayer) {
        let value = palette.indices.contains(tool) ? tool : nil
        guard paints[layer.id] != value else { return }
        record()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) {
            paints[layer.id] = value
        }
        status = layer.label + (value == nil ? " erased" : " · " + colorName)
    }
}
#endif
#endif
