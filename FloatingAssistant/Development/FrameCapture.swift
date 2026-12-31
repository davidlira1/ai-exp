import AppKit
import Metal
import simd

enum FrameCapture {
    static var requestedPath: String? {
        ProcessInfo.processInfo.environment["FLOATING_ASSISTANT_CAPTURE"]
    }

    static var requestedFrameCount: Int {
        requestedPath == nil ? 0 : 4
    }

    /// Capture around 1s, 4s, 8s, and 11s so rotation and breathing can be compared.
    /// The face demo cycle captures orb, face, speech, and the return morph.
    static func shouldCapture(renderedFrames: Int, capturedFrameCount: Int) -> Bool {
        let demo = ProcessInfo.processInfo.environment["FLOATING_ASSISTANT_DEMO"] == "cycle"
        let targets = demo ? [30, 180, 300, 540] : [60, 240, 480, 660]
        guard capturedFrameCount < targets.count else { return false }
        return renderedFrames >= targets[capturedFrameCount]
    }

    static func path(forCaptureIndex index: Int) -> String {
        guard let requestedPath else { return "" }
        if index == 0 {
            return requestedPath
        }
        let nsPath = requestedPath as NSString
        let base = nsPath.deletingPathExtension
        let ext = nsPath.pathExtension.isEmpty ? "png" : nsPath.pathExtension
        return "\(base)-t\(index).\(ext)"
    }

    static func writePNG(texture: MTLTexture, to path: String) {
        let width = texture.width
        let height = texture.height
        let bytesPerRow = width * 4
        var bytes = [UInt8](repeating: 0, count: height * bytesPerRow)
        texture.getBytes(
            &bytes,
            bytesPerRow: bytesPerRow,
            from: MTLRegionMake2D(0, 0, width, height),
            mipmapLevel: 0
        )

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: bytesPerRow,
            bitsPerPixel: 32
        ) else {
            return
        }

        for y in 0..<height {
            for x in 0..<width {
                let i = y * bytesPerRow + x * 4
                let b = CGFloat(bytes[i]) / 255
                let g = CGFloat(bytes[i + 1]) / 255
                let r = CGFloat(bytes[i + 2]) / 255
                let a = CGFloat(bytes[i + 3]) / 255
                rep.setColor(NSColor(calibratedRed: r, green: g, blue: b, alpha: a), atX: x, y: y)
            }
        }

        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
        }
    }
}
