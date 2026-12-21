import AppKit
import ImageIO

// Optional sheets use the single-file layout produced by --export.
struct SkinSheet {
    static let folder = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("Skins")
    static let clips = Array(animationClips.prefix(8))
    static let offsets = clips.reduce(into:[0]) { $0.append($0.last! + legacyCounts[$1]!) }
    let url: URL
    let image: CGImage

    static func files(in directory: URL = folder) -> [URL] {
        let files = try? FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:nil,options:.skipsHiddenFiles)
        return (files ?? []).filter { $0.pathExtension.lowercased() == "png" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    init?(_ url: URL) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL,nil),
              CGImageSourceGetType(source) as String? == "public.png",
              let properties = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              properties[kCGImagePropertyPixelWidth] as? Int == 2592,
              properties[kCGImagePropertyPixelHeight] as? Int == 4320,
              let image = CGImageSourceCreateImageAtIndex(source,0,
                  [kCGImageSourceShouldCacheImmediately:true] as CFDictionary) else { return nil }
        self.url = url
        self.image = image
    }

    static func slot(_ m: Motion) -> Int {
        let mode = m.mode == .angry ? Motion.Mode.grabbed : m.mode
        guard let i = clips.firstIndex(of:mode), let count = legacyCounts[mode] else { return 0 }
        let progress: Double
        switch mode {
        case .run,.carry: progress = m.phase/(2 * .pi)
        case .grabbed,.dance: progress = m.actionTime
        case .drink: progress = min(m.actionTime/8,0.999999)
        default: progress = m.time*(mode == .sleep ? 2 : 3)/(2 * .pi)
        }
        return offsets[i] + min(count-1, Int((progress-floor(progress))*Double(count)+1e-8))
    }

    func draw(_ m: Motion, in c: CGContext) {
        let index = Self.slot(m)
        guard let frame = image.cropping(to:CGRect(x:index%18*144,y:index/18*144,width:144,height:144)) else { return }
        c.saveGState()
        c.translateBy(x:60,y:60)
        c.rotate(by:m.tilt)
        c.scaleBy(x:m.direction,y:1)
        c.draw(frame,in:CGRect(x:-60,y:-60,width:120,height:120))
        c.restoreGState()
    }
}
