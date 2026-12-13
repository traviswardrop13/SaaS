#if DEBUG || SONA_STUDIO
import Foundation

/// Three small, original instruments. Mono PCM only, computed in memory.
enum StudioQuestSynth {
    static func wave(voice: Int, key: Int) -> Data {
        let rate = 22_050
        let frames = Int(Double(rate) * [0.52,0.67,0.38][min(2,max(0,voice))])
        let pitch = [261.626,293.665,329.628,391.995,440.0][min(4,max(0,key))]
        var bytes = Data(capacity:44+frames*2)
        func append<T: FixedWidthInteger>(_ value: T) {
            var copy = value.littleEndian
            withUnsafeBytes(of:&copy) { bytes.append(contentsOf:$0) }
        }
        bytes.append(contentsOf:"RIFF".utf8)
        append(UInt32(36+frames*2))
        bytes.append(contentsOf:"WAVEfmt ".utf8)
        append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(rate)); append(UInt32(rate*2)); append(UInt16(2)); append(UInt16(16))
        bytes.append(contentsOf:"data".utf8)
        append(UInt32(frames*2))
        let omega = 2 * Double.pi * pitch
        for i in 0..<frames {
            let t = Double(i) / Double(rate)
            let phase = omega * t
            let sample: Double
            switch voice {
            case 1:
                // A glass bottle has a smooth attack and a little breath.
                let body = sin(phase + 0.09*sin(32*t)) + 0.11*sin(2*phase)
                sample = (1-exp(-55*t)) * exp(-3.5*t) * body
            case 2:
                // Tension settles after the drumhead is struck.
                let tone = sin(phase * 0.46 + 4.2*(1-exp(-65*t)))
                sample = exp(-13*t) * (tone + 0.32*sin(phase*1.24)*exp(-28*t))
            default:
                // Short wooden strike plus two decaying inharmonic partials.
                let partial = 0.33*sin(phase*3.87) + 0.12*sin(phase*6.4)
                sample = exp(-7*t) * (sin(phase) + exp(-24*t)*partial)
            }
            let edge = min(1,Double(i)/55,Double(frames-i-1)/680)
            append(Int16(13_000 * sample * edge))
        }
        return bytes
    }
}
#endif
