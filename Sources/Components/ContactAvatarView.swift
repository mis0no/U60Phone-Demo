import SwiftUI
import UIKit

struct ContactAvatarView: View {
    let initials: String
    var symbol: String? = nil
    var imageData: Data? = nil
    var style: AvatarStyle = .slate
    var size: CGFloat = 44
    var roundedSquare: Bool = false
    var isUnknownCaller: Bool = false
    var useUnifiedFlatContactStyle: Bool = false

    /// 便捷构造：与联系人名片 100% 同步的统一头像（有图展示原图，无图展示统一扁平灰紫圆盘 + 标准英文双首字母/中文姓氏单字）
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

    var body: some View {
        let clipShape = AnyShape(
            roundedSquare
                ? AnyShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
                : AnyShape(Circle())
        )

        Group {
            if isUnknownCaller {
                // 不在通讯录的陌生来电：直接调用苹果原生 SF Symbol person.crop.circle.fill（palette 模式 + 实测灰紫底色）
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(
                        .white,
                        LinearGradient(
                            colors: [
                                Color(red: 0.341, green: 0.333, blue: 0.376),
                                Color(red: 0.235, green: 0.208, blue: 0.329)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: size, height: size)
            } else if let imageData, let uiImage = UIImage(data: imageData) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(clipShape)
            } else if useUnifiedFlatContactStyle {
                // 通讯录无头像联系人：统一纯扁平灰紫圆盘（与联系人名片页一致）
                ZStack {
                    Circle()
                        .fill(Color(red: 0.349, green: 0.357, blue: 0.451))

                    Text(initials)
                        .font(.system(size: initials.count >= 2 ? size * 0.38 : size * 0.43, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.95))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(width: size, height: size)
            } else {
                ZStack {
                    clipShape
                        .fill(
                            LinearGradient(
                                colors: style.gradientColors,
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )

                    if let symbol {
                        Image(systemName: symbol)
                            .font(.system(size: size * 0.42, weight: .semibold))
                            .foregroundStyle(.white)
                    } else if initials.isEmpty {
                        Image(systemName: "person.crop.circle.fill")
                            .resizable()
                            .scaledToFit()
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(
                                .white,
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.341, green: 0.333, blue: 0.376),
                                        Color(red: 0.235, green: 0.208, blue: 0.329)
                                    ],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                    } else {
                        Text(initials)
                            .font(.system(size: size * 0.40, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }
}

/// 从联系人真实头像（CNContact.thumbnailImageData / Demo 图片）动态提取名片海报渐变色，并做内存缓存
@MainActor
enum PosterPaletteExtractor {
    private static var cache: [Int: [Color]] = [:]

    /// 默认无头像样式（复刻 Sitong Dong 深紫灰海报渐变）
    static let defaultNoPhotoGradient: [Color] = [
        Color(red: 0.353, green: 0.365, blue: 0.463),
        Color(red: 0.263, green: 0.231, blue: 0.404),
        Color(red: 0.141, green: 0.098, blue: 0.259)
    ]

    static func gradientColors(for imageData: Data?) -> [Color] {
        guard let imageData else { return defaultNoPhotoGradient }
        let key = imageData.hashValue
        if let cached = cache[key] {
            return cached
        }
        guard let uiImage = UIImage(data: imageData), let cgImage = uiImage.cgImage else {
            return defaultNoPhotoGradient
        }

        let extracted = extractColors(from: cgImage)
        cache[key] = extracted
        return extracted
    }

    private static func extractColors(from cgImage: CGImage) -> [Color] {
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
            return defaultNoPhotoGradient
        }

        ctx.interpolationQuality = .medium
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: dim, height: dim))

        // 分别累积「彩色显著像素」和「全图平均灰度」，自动区分彩色品牌头像（如阿里云橙）与灰白单色头像（如 Apple）
        var satWeightSum: Double = 0
        var weightedR: Double = 0
        var weightedG: Double = 0
        var weightedB: Double = 0

        var allCount: Double = 0
        var avgR: Double = 0
        var avgG: Double = 0
        var avgB: Double = 0

        for i in stride(from: 0, to: pixels.count, by: 4) {
            let a = Double(pixels[i + 3]) / 255.0
            guard a > 0.35 else { continue }
            let r = Double(pixels[i]) / 255.0
            let g = Double(pixels[i + 1]) / 255.0
            let b = Double(pixels[i + 2]) / 255.0

            allCount += 1
            avgR += r
            avgG += g
            avgB += b

            let maxC = max(r, max(g, b))
            let minC = min(r, min(g, b))
            let sat = maxC > 0 ? (maxC - minC) / maxC : 0
            // 排除纯白高光与极暗黑点，聚焦有色主调
            if sat > 0.22 && maxC > 0.16 && !(minC > 0.88) {
                let weight = sat * sat * (0.4 + maxC * 0.6)
                satWeightSum += weight
                weightedR += r * weight
                weightedG += g * weight
                weightedB += b * weight
            }
        }

        guard allCount > 0 else { return defaultNoPhotoGradient }

        // 判断是否为有显著色彩的头像 vs 灰白单色头像
        let chosenRGB: (Double, Double, Double)
        let isMonochrome: Bool
        if satWeightSum > allCount * 0.04 {
            chosenRGB = (weightedR / satWeightSum, weightedG / satWeightSum, weightedB / satWeightSum)
            isMonochrome = false
        } else {
            chosenRGB = (avgR / allCount, avgG / allCount, avgB / allCount)
            isMonochrome = true
        }

        if isMonochrome {
            // 复刻 Apple 灰白头像的中性炭灰渐变，确保白色文字清晰可读
            let lum = min(max(0.299 * chosenRGB.0 + 0.587 * chosenRGB.1 + 0.114 * chosenRGB.2, 0.28), 0.54)
            let top = min(lum + 0.08, 0.54)
            let mid = max(lum - 0.04, 0.34)
            let bot = max(lum - 0.14, 0.24)
            return [
                Color(red: top, green: top, blue: top + 0.008),
                Color(red: mid, green: mid, blue: mid + 0.008),
                Color(red: bot, green: bot, blue: bot + 0.008)
            ]
        } else {
            // 将提取到的主色转换为 HSB，压入 iOS Contact Poster 高对比度明度区间
            let uiColor = UIColor(red: chosenRGB.0, green: chosenRGB.1, blue: chosenRGB.2, alpha: 1.0)
            var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
            uiColor.getHue(&h, saturation: &s, brightness: &v, alpha: &a)

            let clampedSat = min(max(s, 0.42), 0.88)
            let topB = min(max(v * 0.86, 0.56), 0.78)
            let midB = max(topB * 0.74, 0.38)
            let botB = max(topB * 0.44, 0.20)

            return [
                Color(hue: Double(h), saturation: Double(clampedSat * 0.92), brightness: Double(topB)),
                Color(hue: Double(h), saturation: Double(clampedSat), brightness: Double(midB)),
                Color(hue: Double(h), saturation: Double(min(clampedSat * 1.05, 0.95)), brightness: Double(botB))
            ]
        }
    }
}
