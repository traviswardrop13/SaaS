import SwiftUI
enum SonaPalette {
    static let paper = Color(red: 1, green: 0.972, blue: 0.927)
    static let ink = Color(red: 0.12, green: 0.20, blue: 0.20)
    static let muted = Color(red: 0.31, green: 0.37, blue: 0.34)
    static let teal = Color(red: 0.01, green: 0.38, blue: 0.38)
    static let mint = Color(red: 0.81, green: 0.91, blue: 0.82)
    static let lavender = Color(red: 0.90, green: 0.86, blue: 0.99)
    static let yellow = Color(red: 1, green: 0.88, blue: 0.56)
}
struct SonaPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.83 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.13), value: configuration.isPressed)
    }
}

// The review target reads the same originals Xcode compiles on iOS.
struct NativeSetupArtworkImage: View {
    let path: String
    var contentMode: ContentMode = .fit
    var body: some View {
        let name = String(path.dropFirst("/assets/".count))
        return art(name).resizable().aspectRatio(contentMode:contentMode)
    }
}

@MainActor func art(_ name:String) -> Image {
    if let picture = NSImage(named:NSImage.Name(name)) { return Image(nsImage:picture) }
    if let file = Bundle.main.resourceURL?.appendingPathComponent(name),
       let picture = NSImage(contentsOf:file) {
        picture.setName(name)
        return Image(nsImage:picture)
    }
    return Image(systemName:"photo")
}
