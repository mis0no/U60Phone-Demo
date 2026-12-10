import SwiftUI
import UIKit

/// 全局统一联系人与陌生人头像：
/// - 有照片联系人（系统通讯录或演示头像）：展示真实照片
/// - 无照片联系人与陌生来电：严格随 iOS 日间 / 夜间模式实时切换动态纵向渐变
///   · 日间：#A5B7D8 -> #8FA1CF -> #7F8EC1
///   · 夜间：#555066 -> #463D5A -> #352C4E
struct ContactAvatarView: View {
    @Environment(\.colorScheme) private var colorScheme

    let initials: String
    var symbol: String? = nil
    var imageData: Data? = nil
    var style: AvatarStyle = .slate
    var size: CGFloat = 44
    var roundedSquare: Bool = false
    var isUnknownCaller: Bool = false
    var useUnifiedFlatContactStyle: Bool = false

    /// 便捷构造：与联系人名片 100% 同步的统一头像（有图展示原图，无图展示日/夜自适应动态纵向渐变 + 英文双首字母/中文姓氏单字）
    init(contact: PhoneContact, size: CGFloat = 44, forceCircle: Bool = false) {
        self.initials = contact.resolvedMonogram
        self.symbol = nil
        self.imageData = contact.avatarImageData
        self.style = .slate
        self.size = size
        self.roundedSquare = forceCircle ? false : (contact.avatarImageData != nil)
        self.isUnknownCaller = false
        self.useUnifiedFlatContactStyle = true
    }

    init(
        initials: String,
        symbol: String? = nil,
        imageData: Data? = nil,
        style: AvatarStyle = .slate,
        size: CGFloat = 44,
        roundedSquare: Bool = false,
        isUnknownCaller: Bool = false,
        useUnifiedFlatContactStyle: Bool = false
    ) {
        self.initials = initials
        self.symbol = symbol
        self.imageData = imageData
        self.style = style
        self.size = size
        self.roundedSquare = roundedSquare
        self.isUnknownCaller = isUnknownCaller
        self.useUnifiedFlatContactStyle = useUnifiedFlatContactStyle
    }

    private var adaptiveAvatarGradient: LinearGradient {
        if colorScheme == .dark {
            return LinearGradient(
                colors: [
                    Color(red: 0.333, green: 0.314, blue: 0.400),
                    Color(red: 0.275, green: 0.239, blue: 0.353),
                    Color(red: 0.208, green: 0.173, blue: 0.306)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            return LinearGradient(
                colors: [
                    Color(red: 0.647, green: 0.718, blue: 0.847),
                    Color(red: 0.561, green: 0.631, blue: 0.812),
                    Color(red: 0.498, green: 0.557, blue: 0.757)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    var body: some View {
        let clipShape = AnyShape(
            roundedSquare
                ? AnyShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
                : AnyShape(Circle())
        )

        Group {
            if isUnknownCaller {
                // 不在通讯录的陌生来电：原生 SF Symbol person.crop.circle.fill + 日/夜实时动态纵向渐变
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, adaptiveAvatarGradient)
                    .frame(width: size, height: size)
            } else if let imageData, let uiImage = UIImage(data: imageData) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(clipShape)
            } else if useUnifiedFlatContactStyle || symbol == nil {
                // 无照片联系人 / 普通对话：全局统一日/夜自适应动态纵向渐变 + 白色首字母或姓氏单字
                ZStack {
                    Circle()
                        .fill(adaptiveAvatarGradient)

                    if initials.isEmpty {
                        Image(systemName: "person.crop.circle.fill")
                            .resizable()
                            .scaledToFit()
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, adaptiveAvatarGradient)
                    } else {
                        Text(initials)
                            .font(.system(size: initials.count >= 2 ? size * 0.38 : size * 0.43, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.96))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                }
                .frame(width: size, height: size)
            } else {
                // 官方服务号带专属符号（无图时同样采用动态纵向渐变保持全应用视觉统一）
                ZStack {
                    Circle()
                        .fill(adaptiveAvatarGradient)

                    if let symbol {
                        Image(systemName: symbol)
                            .font(.system(size: size * 0.42, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }
}

/// 原生 3×3 MeshGradient 海报背景（日/夜动态切换）+ 通话页有联系人照片时的全屏高斯模糊背景：
/// 为上层原生 .glassEffect(.clear) 提供真实的二维明暗渐变与光学折射源
struct PosterMeshBackgroundView: View {
    @Environment(\.colorScheme) private var colorScheme
    let imageData: Data?
    var blurPhotoForCallScreen: Bool = false

    private static let meshPoints: [SIMD2<Float>] = [
        [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
        [0.0, 0.48], [0.5, 0.48], [1.0, 0.48],
        [0.0, 1.0], [0.5, 1.0], [1.0, 1.0]
    ]

    var body: some View {
        if blurPhotoForCallScreen, let imageData, let uiImage = UIImage(data: imageData) {
            ZStack {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .scaleEffect(1.22)
                    .blur(radius: 44, opaque: true)
                    .ignoresSafeArea()

                Color.black
                    .opacity(colorScheme == .dark ? 0.28 : 0.16)
                    .ignoresSafeArea()
            }
        } else {
            let colors = PosterPaletteExtractor.meshColors(for: imageData, colorScheme: colorScheme)
            MeshGradient(
                width: 3,
                height: 3,
                points: Self.meshPoints,
                colors: colors
            )
            .ignoresSafeArea()
        }
    }
}

/// 从联系人真实头像动态提取 3×3 网格海报渐变色，并在无头像时严格跟随系统日间 / 夜间模式
@MainActor
enum PosterPaletteExtractor {
    private struct CacheKey: Hashable {
        let hash: Int
        let isDark: Bool
    }

    private static var meshCache: [CacheKey: [Color]] = [:]

    /// 无头像默认日间 3×3 网格海报（按 iPhone 18 Pro Lina Fan 日间实测采样）
    static let defaultNoPhotoLightMesh: [Color] = [
        Color(red: 0.576, green: 0.620, blue: 0.737), // #939EBC top-left
        Color(red: 0.561, green: 0.627, blue: 0.733), // #8FA0BB top-mid
        Color(red: 0.549, green: 0.635, blue: 0.725), // #8CA2B9 top-right
        Color(red: 0.482, green: 0.518, blue: 0.671), // #7B84AB mid-left
        Color(red: 0.467, green: 0.525, blue: 0.682), // #7786AE mid-center
        Color(red: 0.447, green: 0.541, blue: 0.690), // #728AB0 mid-right
        Color(red: 0.365, green: 0.431, blue: 0.737), // #5D6EBC bot-left
        Color(red: 0.431, green: 0.451, blue: 0.808), // #6E73CE bot-mid
        Color(red: 0.498, green: 0.522, blue: 0.906)  // #7F85E7 bot-right
    ]

    /// 无头像默认夜间 3×3 网格海报（按 iPhone 18 Pro Lina Fan 夜间实测采样）
    static let defaultNoPhotoDarkMesh: [Color] = [
        Color(red: 0.388, green: 0.408, blue: 0.522), // #636885 top-left
        Color(red: 0.404, green: 0.431, blue: 0.541), // #676E8A top-mid
        Color(red: 0.420, green: 0.459, blue: 0.557), // #6B758E top-right
        Color(red: 0.286, green: 0.231, blue: 0.439), // #493B70 mid-left
        Color(red: 0.263, green: 0.227, blue: 0.424), // #433A6C mid-center
        Color(red: 0.239, green: 0.227, blue: 0.404), // #3D3A67 mid-right
        Color(red: 0.220, green: 0.169, blue: 0.349), // #382B59 bot-left
        Color(red: 0.220, green: 0.173, blue: 0.357), // #382C5B bot-mid
        Color(red: 0.216, green: 0.180, blue: 0.349)  // #372E59 bot-right
    ]

    static func meshColors(for imageData: Data?, colorScheme: ColorScheme) -> [Color] {
        let isDark = (colorScheme == .dark)
        guard let imageData else {
            return isDark ? defaultNoPhotoDarkMesh : defaultNoPhotoLightMesh
        }
        let key = CacheKey(hash: imageData.hashValue, isDark: isDark)
        if let cached = meshCache[key] {
            return cached
        }
        guard let uiImage = UIImage(data: imageData), let cgImage = uiImage.cgImage else {
            return isDark ? defaultNoPhotoDarkMesh : defaultNoPhotoLightMesh
        }
        let extracted = extractMesh(from: cgImage, isDark: isDark)
        meshCache[key] = extracted
        return extracted
    }

    private static func extractMesh(from cgImage: CGImage, isDark: Bool) -> [Color] {
        let dim = 24
        var pixels = [UInt8](repeating: 0, count: dim * dim * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        guard let ctx = CGContext(
            data: &pixels,
            width: dim,
            height: dim,
            bitsPerComponent: 8,
            bytesPerRow: dim * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return isDark ? defaultNoPhotoDarkMesh : defaultNoPhotoLightMesh
        }

        ctx.interpolationQuality = .medium
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: dim, height: dim))

        var satWeightSum: Double = 0
        var weightedR: Double = 0, weightedG: Double = 0, weightedB: Double = 0
        var allCount: Double = 0
        var avgR: Double = 0, avgG: Double = 0, avgB: Double = 0

        for i in stride(from: 0, to: pixels.count, by: 4) {
            let a = Double(pixels[i + 3]) / 255.0
            guard a > 0.35 else { continue }
            let r = Double(pixels[i]) / 255.0
            let g = Double(pixels[i + 1]) / 255.0
            let b = Double(pixels[i + 2]) / 255.0

            allCount += 1
            avgR += r; avgG += g; avgB += b

            let maxC = max(r, max(g, b))
            let minC = min(r, min(g, b))
            let sat = maxC > 0 ? (maxC - minC) / maxC : 0
            if sat > 0.22 && maxC > 0.16 && !(minC > 0.88) {
                let weight = sat * sat * (0.4 + maxC * 0.6)
                satWeightSum += weight
                weightedR += r * weight
                weightedG += g * weight
                weightedB += b * weight
            }
        }

        guard allCount > 0 else {
            return isDark ? defaultNoPhotoDarkMesh : defaultNoPhotoLightMesh
        }

        let isMonochrome = satWeightSum <= allCount * 0.04
        let chosenRGB = isMonochrome
            ? (avgR / allCount, avgG / allCount, avgB / allCount)
            : (weightedR / satWeightSum, weightedG / satWeightSum, weightedB / satWeightSum)

        if isMonochrome {
            let base = isDark ? 0.42 : 0.62
            let cTopL = Color(red: base + 0.06, green: base + 0.06, blue: base + 0.07)
            let cTopR = Color(red: base + 0.09, green: base + 0.09, blue: base + 0.10)
            let cMidL = Color(red: base - 0.04, green: base - 0.04, blue: base - 0.03)
            let cMidR = Color(red: base - 0.02, green: base - 0.02, blue: base - 0.01)
            let cBotL = Color(red: base - 0.14, green: base - 0.14, blue: base - 0.13)
            let cBotR = Color(red: base - 0.10, green: base - 0.10, blue: base - 0.09)
            return [cTopL, cTopL, cTopR, cMidL, cMidL, cMidR, cBotL, cBotL, cBotR]
        } else {
            let uiColor = UIColor(red: chosenRGB.0, green: chosenRGB.1, blue: chosenRGB.2, alpha: 1.0)
            var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
            uiColor.getHue(&h, saturation: &s, brightness: &v, alpha: &a)

            let sat = Double(min(max(s, 0.42), 0.85))
            let topB = isDark ? Double(min(max(v * 0.78, 0.48), 0.70)) : Double(min(max(v * 0.90, 0.64), 0.84))
            let midB = isDark ? max(topB * 0.68, 0.32) : max(topB * 0.80, 0.48)
            let botB = isDark ? max(topB * 0.40, 0.18) : max(topB * 0.62, 0.34)
            let hueShift = (Double(h) + 0.03).truncatingRemainder(dividingBy: 1.0)

            let tL = Color(hue: Double(h), saturation: sat * 0.82, brightness: topB)
            let tR = Color(hue: hueShift, saturation: sat * 0.76, brightness: min(topB + 0.06, 0.90))
            let mL = Color(hue: Double(h), saturation: sat * 0.94, brightness: midB)
            let mR = Color(hue: hueShift, saturation: sat * 0.90, brightness: midB + 0.03)
            let bL = Color(hue: Double(h), saturation: min(sat * 1.04, 0.95), brightness: botB)
            let bR = Color(hue: hueShift, saturation: min(sat * 1.02, 0.95), brightness: botB + 0.04)
            return [tL, tL, tR, mL, mL, mR, bL, bL, bR]
        }
    }
}
