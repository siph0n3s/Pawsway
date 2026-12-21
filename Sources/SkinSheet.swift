import AppKit
import ImageIO

// Custom skins use action folders or the original single-sheet format.
struct SkinSheet {
    static let folder = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("Skins")
    static let clips = Array(animationClips.prefix(8))
    static let offsets = clips.reduce(into:[0]) { $0.append($0.last! + legacyCounts[$1]!) }
    let url: URL
    let pages: [CGImage]
    let dangle: CGImage?

    static func files(in directory: URL = folder) -> [URL] {
        let files = try? FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:nil,options:.skipsHiddenFiles)
        return (files ?? []).filter { $0.hasDirectoryPath || $0.pathExtension.lowercased() == "png" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    init?(_ url: URL) {
        self.url = url
        if url.hasDirectoryPath {
            var images: [CGImage] = []
            for (i,mode) in Self.clips.enumerated() {
                let file = url.appendingPathComponent(clipFiles[i]+".png")
                guard let page = Self.read(file,columns:sheetColumns,count:legacyCounts[mode]!) else { return nil }
                images.append(page)
            }
            let extra = url.appendingPathComponent("Dangle.png")
            if FileManager.default.fileExists(atPath:extra.path) {
                guard let image = Self.read(extra,columns:sheetColumns,count:animationFrameCount) else { return nil }
                dangle = image
            } else { dangle = nil }
            pages = images
        } else {
            guard let page = Self.read(url,columns:18,count:Self.offsets.last!) else { return nil }
            pages = [page]
            dangle = nil
        }
    }

    static func read(_ url:URL,columns:Int,count:Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL,nil),
              CGImageSourceGetType(source) as String? == "public.png",
              let properties = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              properties[kCGImagePropertyPixelWidth] as? Int == columns*tileSize,
              properties[kCGImagePropertyPixelHeight] as? Int == ((count+columns-1)/columns)*tileSize,
              let image = CGImageSourceCreateImageAtIndex(source,0,
                  [kCGImageSourceShouldCacheImmediately:true] as CFDictionary) else { return nil }
        return image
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
        let slot = Self.slot(m)
        let page = pages.count == 1 ? 0 : Self.offsets.lastIndex(where:{ $0 <= slot })!
        let columns = pages.count == 1 ? 18 : sheetColumns
        let extra = m.dangling ? dangle : nil
        let index = extra == nil ? slot-Self.offsets[page] : m.outing.frame
        let rect = CGRect(x:index%columns*tileSize,y:index/columns*tileSize,width:tileSize,height:tileSize)
        guard let frame = (extra ?? pages[page]).cropping(to:rect) else { return }
        c.saveGState()
        c.translateBy(x:60,y:60)
        c.rotate(by:m.tilt)
        c.scaleBy(x:m.direction,y:1)
        c.draw(frame,in:CGRect(x:-60,y:-60,width:120,height:120))
        c.restoreGState()
    }
}
