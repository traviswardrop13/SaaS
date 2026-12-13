import SwiftUI

@main enum StudioArtChecks {
    static func main() {
        let pictures = ["rocket", "rover", "sub", "train", "plane", "boat", "dino", "cat", "castle", "flower", "fish", "robot", "puppy", "soccer", "unicorn", "butterfly", "pizza", "guitar"]
        var total = 0
        let bounds = CGRect(x: 2, y: 2, width: 316, height: 236)
        for key in pictures {
            let layers = StudioArt.layers(key)
            let regions = StudioArt.regions(key)
            precondition((8...32).contains(layers.count), "Missing page: \(key)")
            precondition(layers.count == regions.count)
            precondition(Set(layers.map(\.id)).count == layers.count)
            for (layer,path) in regions {
                precondition(!layer.id.isEmpty && !layer.label.isEmpty && (0...7).contains(layer.ink))
                precondition(bounds.contains(path.boundingRect), "Clipped drawing: \(key)/\(layer.label)")
                let area = path.boundingRect
                var visible = false
                search: for y in stride(from: area.minY + 1, to: area.maxY, by: 3) {
                    for x in stride(from: area.minX + 1, to: area.maxX, by: 3) {
                        let point = CGPoint(x: x * 0.75, y: y * 0.75)
                        if StudioArt.hit(key, at: point, size: CGSize(width: 240, height: 180))?.id == layer.id {
                            visible = true
                            break search
                        }
                    }
                }
                precondition(visible, "Unreachable part: \(key)/\(layer.label)")
                total += 1
            }
        }
        precondition(StudioArt.layers("../").isEmpty)
        precondition(StudioArt.hit("rocket", at: .zero, size: .zero) == nil)
        for malformed in ["", "M 0 0 A 20 20 Z", "M 0 0 L NaN 0 Z", "M 0 0 Q 1 Z", "M 0 0 C 5 Z", "M 0 0 Z L 0 0", "M 0 0 L 1 1"] {
            precondition(StudioArt.parse(malformed) == nil)
        }
        print("PASS. \(pictures.count) original pictures, \(total) reachable regions, bounds and malformed paths")
    }
}
