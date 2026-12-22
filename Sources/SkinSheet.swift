import AppKit
import ImageIO

// Custom skins use action folders or the original single-sheet format.
struct SkinSheet {
    static let folder = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("Skins")
    static let clips = Array(animationClips.prefix(8))
    static let offsets = clips.reduce(into:[0]) { $0.append($0.last! + legacyCounts[$1]!) }
    let url: URL
    let pages: [CGImage]
    private var optional = [String:CGImage]()
    var hasExtras: Bool { optional["ExtraA"] != nil && optional["ExtraB"] != nil }
    func supports(_ action:BodyAction) -> Bool { optional[action.rawValue] != nil }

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
                guard let page = Self.read(file,columns:sheetColumns,count:animationFrameCount) ?? Self.read(file,columns:sheetColumns,count:legacyCounts[mode]!) else { return nil }
                images.append(page)
            }
            for name in ["Dangle","ExtraA","ExtraB"] + BodyAction.allCases.map({ $0.rawValue }) {
                let file = url.appendingPathComponent(name+".png")
                if FileManager.default.fileExists(atPath:file.path) {
                    guard let image = Self.read(file,columns:sheetColumns,count:animationFrameCount) else { return nil }
                    optional[name] = image
                }
            }
            pages = images
        } else {
            guard let page = Self.read(url,columns:18,count:Self.offsets.last!) else { return nil }
            pages = [page]
        }
    }

    static func read(_ url:URL,columns:Int,count:Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL,nil),
              CGImageSourceGetType(source) as String? == "public.png",
              let properties = CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              properties[kCGImagePropertyPixelWidth] as? Int == columns*tileSize,
              properties[kCGImagePropertyPixelHeight] as? Int == ((count+columns-1)/columns)*tileSize,
              let image = CGImageSourceCreateImageAtIndex(source,0,
                  [kCGImageSourceShouldCacheImmediately:false] as CFDictionary) else { return nil }
        return image
    }

    private static func frame(_ m:Motion, count:Int) -> Int {
        let progress: Double
        switch m.mode {
        case .run,.carry: progress = m.phase/(2 * .pi)
        case .grabbed,.angry,.dance: progress = m.actionTime
        case .drink,.extraA,.extraB: progress = min(m.actionTime/cycleSeconds(m.mode,femme:false),0.999999)
        default: progress = m.time*(m.mode == .sleep ? 2 : 3)/(2 * .pi)
        }
        return min(count-1, Int((progress-floor(progress))*Double(count)+1e-8))
    }

    static func slot(_ m:Motion) -> Int {
        let mode = m.mode == .angry ? Motion.Mode.grabbed : m.mode
        guard let i = clips.firstIndex(of:mode), let count = legacyCounts[mode] else { return 0 }
        return offsets[i]+frame(m,count:count)
    }

    func draw(_ m: Motion, in c: CGContext) {
        let columns = pages.count == 1 ? 18 : sheetColumns
        let atlas: CGImage
        let index: Int
        if let (action,frame) = m.performance, let page = optional[action.rawValue] {
            atlas = page
            index = frame
        } else if m.dangling, let page = optional["Dangle"] {
            atlas = page
            index = m.outing.frame
        } else if pages.count == 1 {
            atlas = pages[0]
            index = Self.slot(m)
        } else {
            let mode = m.mode == .angry ? Motion.Mode.grabbed : m.mode
            if let i = Self.clips.firstIndex(of:mode) { atlas = pages[i] }
            else { atlas = optional[mode == .extraA ? "ExtraA" : "ExtraB"] ?? pages[0] }
            let count = atlas.height == tileSize*sheetColumns ? animationFrameCount : legacyCounts[mode]!
            index = Self.frame(m,count:count)
        }
        let rect = CGRect(x:index%columns*tileSize,y:index/columns*tileSize,width:tileSize,height:tileSize)
        guard let frame = atlas.cropping(to:rect) else { return }
        c.saveGState()
        c.translateBy(x:60,y:60)
        c.rotate(by:m.tilt)
        c.scaleBy(x:m.direction,y:1)
        c.draw(frame,in:CGRect(x:-60,y:-60,width:120,height:120))
        c.restoreGState()
    }
}
