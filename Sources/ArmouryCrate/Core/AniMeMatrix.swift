import Foundation

/// One animation from the official ASUS AniMe Vision content library.
struct OfficialAniMeAnimation: Identifiable, Equatable {
    let id: String
    let title: String
    let blurb: String
    let fps: Double
    let posterFrame: Int
}

/// ROG STRIX FLARE II ANIMATE AniMe Matrix (312 LEDs).
/// Real geometry (PolyWollyWin renderer / Armoury Crate mask): 37 columns × 12 rows;
/// row r begins at column r×2 and extends to the right edge. The 312 LEDs are sent
/// in row-major order over the active cells only. Safe frame format per
/// NicRoss512/ASUS-ROG-Strix-Flare-II-Animate-AniMe-Matrix-Protocol.
enum AniMeMatrix {
    static let ledCount = 312
    static let columns = 37
    static let rows = 12

    /// raw index → (row, column), row-major over active cells.
    static let coordinateByIndex: [(row: Int, column: Int)] = {
        var result: [(row: Int, column: Int)] = []
        for row in 0..<rows {
            for col in (row * 2)..<columns {
                result.append((row: row, column: col))
            }
        }
        return result
    }()

    /// (row, column 0...36) → raw framebuffer index, or -1 when there is no LED.
    static let rawIndexByCell: [[Int]] = {
        var grid = Array(repeating: Array(repeating: -1, count: columns), count: rows)
        for (index, point) in coordinateByIndex.enumerated() {
            grid[point.row][point.column] = index
        }
        return grid
    }()

    static func rawIndex(row: Int, globalColumn: Int) -> Int? {
        guard row >= 0, row < rows, globalColumn >= 0, globalColumn < columns else { return nil }
        let index = rawIndexByCell[row][globalColumn]
        return index >= 0 ? index : nil
    }

    static func blankPixels() -> [UInt8] { [UInt8](repeating: 0, count: ledCount) }
    static func filledPixels() -> [UInt8] { [UInt8](repeating: 255, count: ledCount) }

    /// 画板预设：3 个 5×5 像素字 ROG，按真实 37×12 交错点阵摆放。
    static func rogPattern() -> [UInt8] {
        let glyphs: [[String]] = [
            ["11110", "10001", "11110", "10100", "10010"],
            ["01110", "10001", "10001", "10001", "01110"],
            ["01110", "10001", "10000", "10011", "01111"],
        ]
        var pixels = blankPixels()
        let top = 0
        let start = 8
        for (letter, glyph) in glyphs.enumerated() {
            for (dy, line) in glyph.enumerated() {
                for (dx, char) in line.enumerated() where char == "1" {
                    let gcol = start + letter * 6 + dx
                    if let index = rawIndex(row: top + dy, globalColumn: gcol) {
                        pixels[index] = 255
                    }
                }
            }
        }
        return pixels
    }

    static func wavePixels(phase: Double) -> [UInt8] {
        var pixels = blankPixels()
        for (index, point) in coordinateByIndex.enumerated() {
            let gcol = Double(point.column)
            let value = sin(gcol * 0.55 - phase + Double(point.row) * 0.16)
            let level = max(0, (value + 1) / 2)
            pixels[index] = UInt8(max(0, min(255, pow(level, 2.2) * 255)))
        }
        return pixels
    }

    /// 1024-byte interrupt OUT frame: 60 81 00 00 + 312 brightness bytes + zero padding.
    static func frame(levels: [UInt8], brightness: Double) -> [UInt8] {
        var frame = [UInt8](repeating: 0, count: 1024)
        frame[0] = 0x60
        frame[1] = 0x81
        let scale = max(0, min(1, brightness))
        for index in 0..<ledCount where index < levels.count {
            frame[4 + index] = UInt8((Double(levels[index]) * scale).rounded())
        }
        return frame
    }

    /// The seven public AniMe Vision content-library GIFs published by ASUS,
    /// plus the stock Armoury Crate ROG-eye logo animation.
    /// Source: https://rog.asus.com.cn/content/anime-vision-pixel-editor/
    static let officialAnimations: [OfficialAniMeAnimation] = [
        OfficialAniMeAnimation(id: "ROGLogo", title: "ROG Logo",
                               blurb: L("Armoury Crate 自带的 ROG 之眼 Logo 动画，适配到 312 LED。"), fps: 33, posterFrame: 21),
        OfficialAniMeAnimation(id: "ROGLogoGlitch", title: "ROG Logo · Glitch",
                               blurb: L("另一段 Armoury Crate 自带的 ROG 之眼 Logo 动画：故障闪烁版。"), fps: 3.3, posterFrame: 28),
        OfficialAniMeAnimation(id: "HalloweenII", title: "Halloween II",
                               blurb: L("不给糖就捣蛋！南瓜篮里装的可不是糖果……"), fps: 25, posterFrame: 24),
        OfficialAniMeAnimation(id: "Love", title: "Love",
                               blurb: L("爱心让你一整天都有好心情。"), fps: 25, posterFrame: 37),
        OfficialAniMeAnimation(id: "Meta", title: "Meta",
                               blurb: L("随着不断变化的节奏一起向前！"), fps: 25, posterFrame: 300),
        OfficialAniMeAnimation(id: "FightingGames2022", title: "Fighting Games 2022",
                               blurb: L("让战斗开始吧，玩家们！"), fps: 25, posterFrame: 216),
        OfficialAniMeAnimation(id: "PlayWithMe", title: "Play with me",
                               blurb: L("等你来玩，加入这场惊悚的游戏旅程。"), fps: 33, posterFrame: 199),
        OfficialAniMeAnimation(id: "Sagittarius", title: "Sagittarius",
                               blurb: L("弓箭穿过重重阻碍，射向夜空。"), fps: 25, posterFrame: 491),
        OfficialAniMeAnimation(id: "ElectronicMusic", title: "Electronic music",
                               blurb: L("跟着霓虹节拍舞动的文字。"), fps: 25, posterFrame: 151),
    ]

    private static func officialURL(_ id: String) -> URL? {
        Bundle.main.url(forResource: "ROGAnime_\(id)", withExtension: "bin")
    }

    static func officialFrames(for animation: OfficialAniMeAnimation) -> [[UInt8]]? {
        guard let url = officialURL(animation.id), let data = try? Data(contentsOf: url),
              data.count >= ledCount, data.count % ledCount == 0 else { return nil }
        var frames: [[UInt8]] = []
        var start = 0
        while start + ledCount <= data.count {
            frames.append(Array(data[start..<(start + ledCount)]))
            start += ledCount
        }
        return frames
    }

    static let officialPosters: [String: [UInt8]] = {
        var result: [String: [UInt8]] = [:]
        for animation in officialAnimations {
            guard let url = officialURL(animation.id), let data = try? Data(contentsOf: url) else { continue }
            let start = animation.posterFrame * ledCount
            guard start >= 0, start + ledCount <= data.count else { continue }
            result[animation.id] = Array(data[start..<(start + ledCount)])
        }
        return result
    }()
}
