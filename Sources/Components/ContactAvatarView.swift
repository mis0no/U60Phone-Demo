import CoreMotion
import Observation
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
/// 共享轻量化陀螺仪倾斜监听，为 225pt 零雾度晶莹镜片头像提供随手机微倾流动的真实边缘高光
@MainActor
@Observable
final class CrystalLensTiltMonitor {
    static let shared = CrystalLensTiltMonitor()

    var rollDegrees: Double = 0
    private let motionManager = CMMotionManager()
    private var activeObservers = 0

    func retain() {
        activeObservers += 1
        guard activeObservers == 1, motionManager.isDeviceMotionAvailable else { return }
        motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let motion else { return }
            let gx = motion.gravity.x
            Task { @MainActor [weak self] in
                guard let self else { return }
                let rawDeg = max(-1.0, min(1.0, gx)) * 24.0
                self.rollDegrees = self.rollDegrees * 0.78 + rawDeg * 0.22
            }
        }
    }

    func release() {
        activeObservers = max(0, activeObservers - 1)
        if activeObservers == 0 {
            motionManager.stopDeviceMotionUpdates()
            rollDegrees = 0
        }
    }
}

/// 方案 B：100% 零雾度晶莹透明大圆形镜片容器（仅用于联系人名片 / 通话详情 / 通话中名片 210-225pt 无照片大头像）
/// 圆心 0% 磨砂完全透出背后 MeshGradient 海报，外圈以 12 点 / 6 点柔和光学亮弧 + 极细外边 + 陀螺仪微倾光影还原系统级晶莹镜片质感
struct CrystalLensAvatarCircle<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let size: CGFloat
    @ViewBuilder let content: () -> Content

    private var tiltAngle: Angle {
        .degrees(CrystalLensTiltMonitor.shared.rollDegrees)
    }

    private var softRimGradient: AngularGradient {
        AngularGradient(
            stops: [
                .init(color: .white.opacity(0.00), location: 0.00),
                .init(color: .white.opacity(0.06), location: 0.13),
                .init(color: .white.opacity(0.76), location: 0.25),
                .init(color: .white.opacity(0.06), location: 0.37),
                .init(color: .white.opacity(0.00), location: 0.50),
                .init(color: .white.opacity(0.08), location: 0.63),
                .init(color: .white.opacity(0.88), location: 0.75),
                .init(color: .white.opacity(0.08), location: 0.87),
                .init(color: .white.opacity(0.00), location: 1.00)
            ],
            center: .center,
            angle: tiltAngle
        )
    }

    private var sharpSpecularGradient: AngularGradient {
        AngularGradient(
            stops: [
                .init(color: .white.opacity(0.00), location: 0.00),
                .init(color: .white.opacity(0.08), location: 0.16),
                .init(color: .white.opacity(0.92), location: 0.25),
                .init(color: .white.opacity(0.08), location: 0.34),
                .init(color: .white.opacity(0.00), location: 0.50),
                .init(color: .white.opacity(0.10), location: 0.66),
                .init(color: .white.opacity(0.98), location: 0.75),
                .init(color: .white.opacity(0.10), location: 0.84),
                .init(color: .white.opacity(0.00), location: 1.00)
            ],
            center: .center,
            angle: tiltAngle
        )
    }

    var body: some View {
        ZStack {
            // 1. 圆心 100% 纯透明（0% 雾度），只呈现居中文字或白色剪影
            content()

            // 2. 极细柔和暗边，确保 3 点与 9 点钟方向轮廓与原生 Lina Fan 一致清晰
            Circle()
                .strokeBorder(
                    Color.black.opacity(colorScheme == .dark ? 0.28 : 0.18),
                    lineWidth: 1.0
                )

            // 3. 镜片外缘柔和折射光晕（严格限制在圆周最外侧 ~6pt，圆心绝对零雾度）
            Circle()
                .strokeBorder(softRimGradient, lineWidth: 4.5)
                .blur(radius: 2.2)
                .clipShape(Circle())

            // 4. 12 点 / 6 点锐利玻璃边沿高光脊线
            Circle()
                .strokeBorder(sharpSpecularGradient, lineWidth: 1.25)
        }
        .frame(width: size, height: size)
        .onAppear {
            CrystalLensTiltMonitor.shared.retain()
        }
        .onDisappear {
            CrystalLensTiltMonitor.shared.release()
        }
    }
}

/// 原生 3×3 MeshGradient 联系人海报背景（严格跟随日间 / 夜间模式，支持有头像时真实九宫格取色与高清照片居中高斯模糊）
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
        if blurPhotoForCallScreen, let imageData, let uiImage = PosterPaletteExtractor.cachedImage(for: imageData) {
            let pixelW = uiImage.cgImage?.width ?? Int(uiImage.size.width * uiImage.scale)
            let pixelH = uiImage.cgImage?.height ?? Int(uiImage.size.height * uiImage.scale)
            let isHighResPhoto = min(pixelW, pixelH) >= 512

            if isHighResPhoto {
                // 高分辨率真实照片：使用 GeometryReader 严格锁死屏幕尺寸居中裁切并平滑高斯模糊，杜绝偏移裁角
                GeometryReader { geo in
                    ZStack {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                            .blur(radius: 32)
                            .scaleEffect(1.06)

                        Color.black
                            .opacity(colorScheme == .dark ? 0.28 : 0.16)
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                }
                .ignoresSafeArea()
            } else {
                // 小尺寸头像 / 缩略图 / Logo：采用真实 3×3 九宫格空间色彩采样渲染丝滑 MeshGradient，彻底杜绝放大像素块与裁角
                let spatialColors = PosterPaletteExtractor.spatialCallMeshColors(for: imageData, colorScheme: colorScheme)
                ZStack {
                    MeshGradient(
                        width: 3,
                        height: 3,
                        points: Self.meshPoints,
                        colors: spatialColors
                    )

                    Color.black
                        .opacity(colorScheme == .dark ? 0.22 : 0.10)
                }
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
    private static var spatialCallCache: [CacheKey: [Color]] = [:]
    private static let imageCache: NSCache<NSNumber, UIImage> = {
        let cache = NSCache<NSNumber, UIImage>()
        cache.countLimit = 48
        return cache
    }()

    static func cachedImage(for imageData: Data) -> UIImage? {
        let key = NSNumber(value: imageData.hashValue)
        if let hit = imageCache.object(forKey: key) {
            return hit
        }
        guard let decoded = UIImage(data: imageData) else { return nil }
        imageCache.setObject(decoded, forKey: key)
        return decoded
    }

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

    /// 专为通话页小尺寸头像 / Logo 设计的真实 3×3 九宫格空间采样：保留照片各区域自然色调过渡且零像素块
    static func spatialCallMeshColors(for imageData: Data, colorScheme: ColorScheme) -> [Color] {
        let isDark = (colorScheme == .dark)
        let key = CacheKey(hash: imageData.hashValue, isDark: isDark)
        if let cached = spatialCallCache[key] {
            return cached
        }
        guard let uiImage = UIImage(data: imageData), let cgImage = uiImage.cgImage else {
            return isDark ? defaultNoPhotoDarkMesh : defaultNoPhotoLightMesh
        }
        let extracted = extractSpatialGridMesh(from: cgImage, isDark: isDark)
        spatialCallCache[key] = extracted
        return extracted
    }

    private static func extractSpatialGridMesh(from cgImage: CGImage, isDark: Bool) -> [Color] {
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

        ctx.interpolationQuality = .high
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: dim, height: dim))

        // 先计算全图加权主色（作为柔和融合基调，避免高对比纯白文字块在单格里刺眼）
        var totalR: Double = 0, totalG: Double = 0, totalB: Double = 0, totalW: Double = 0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let a = Double(pixels[i + 3]) / 255.0
            guard a > 0.25 else { continue }
            let r = Double(pixels[i]) / 255.0
            let g = Double(pixels[i + 1]) / 255.0
            let b = Double(pixels[i + 2]) / 255.0
            totalR += r * a; totalG += g * a; totalB += b * a; totalW += a
        }
        guard totalW > 0 else {
            return isDark ? defaultNoPhotoDarkMesh : defaultNoPhotoLightMesh
        }
        let gR = totalR / totalW, gG = totalG / totalW, gB = totalB / totalW

        let cellSize = dim / 3 // 8×8 pixels per spatial zone
        var result: [Color] = []
        result.reserveCapacity(9)

        for row in 0..<3 {
            for col in 0..<3 {
                var rSum: Double = 0, gSum: Double = 0, bSum: Double = 0, wSum: Double = 0
                for y in (row * cellSize)..<((row + 1) * cellSize) {
                    for x in (col * cellSize)..<((col + 1) * cellSize) {
                        let idx = (y * dim + x) * 4
                        let a = Double(pixels[idx + 3]) / 255.0
                        guard a > 0.2 else { continue }
                        let r = Double(pixels[idx]) / 255.0
                        let g = Double(pixels[idx + 1]) / 255.0
                        let b = Double(pixels[idx + 2]) / 255.0
                        // 给有色彩像素稍高权重，让 Logo / 照片背景色自然扩散
                        let maxC = max(r, max(g, b))
                        let minC = min(r, min(g, b))
                        let sat = maxC > 0 ? (maxC - minC) / maxC : 0
                        let w = a * (0.65 + sat * 1.1)
                        rSum += r * w; gSum += g * w; bSum += b * w; wSum += w
                    }
                }

                let rawR = wSum > 0 ? (rSum / wSum) : gR
                let rawG = wSum > 0 ? (gSum / wSum) : gG
                let rawB = wSum > 0 ? (bSum / wSum) : gB

                // 与全局主色按 68% / 32% 柔化融合，呈现出真实光学大光圈虚化般的顺滑色彩场
                let mixR = rawR * 0.68 + gR * 0.32
                let mixG = rawG * 0.68 + gG * 0.32
                let mixB = rawB * 0.68 + gB * 0.32

                let uiColor = UIColor(red: mixR, green: mixG, blue: mixB, alpha: 1.0)
                var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0, a: CGFloat = 0
                uiColor.getHue(&h, saturation: &s, brightness: &v, alpha: &a)

                // 上亮下沉的微妙光影层次，确保顶部白字与底部液态玻璃按键始终高可读
                let verticalShade = row == 0 ? 1.02 : (row == 1 ? 0.86 : 0.72)
                let adjustedB = isDark
                    ? min(max(Double(v) * 0.62 * verticalShade, 0.16), 0.56)
                    : min(max(Double(v) * 0.76 * verticalShade, 0.24), 0.72)
                let adjustedS = min(Double(s) * 1.08, 0.88)

                result.append(Color(hue: Double(h), saturation: adjustedS, brightness: adjustedB))
            }
        }
        return result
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
