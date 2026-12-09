import SwiftUI

/// 严格仿照 iOS 原生「信息」App 的带圆角弯尾气泡形状
struct MessageBubbleShape: Shape {
    let isFromMe: Bool
    let showsTail: Bool

    func path(in rect: CGRect) -> Path {
        let radius: CGFloat = 18
        let tailWidth: CGFloat = showsTail ? 6 : 0

        if !showsTail {
            return Path(roundedRect: rect, cornerRadius: radius)
        }

        var path = Path()
        if isFromMe {
            let maxX = rect.maxX - tailWidth
            path.move(to: CGPoint(x: rect.minX + radius, y: rect.minY))
            path.addLine(to: CGPoint(x: maxX - radius, y: rect.minY))
            path.addArc(
                center: CGPoint(x: maxX - radius, y: rect.minY + radius),
                radius: radius,
                startAngle: .degrees(-90),
                endAngle: .degrees(0),
                clockwise: false
            )
            path.addLine(to: CGPoint(x: maxX, y: rect.maxY - 12))
            path.addQuadCurve(
                to: CGPoint(x: rect.maxX, y: rect.maxY),
                control: CGPoint(x: maxX, y: rect.maxY - 2)
            )
            path.addQuadCurve(
                to: CGPoint(x: maxX - 12, y: rect.maxY - 2),
                control: CGPoint(x: maxX - 3, y: rect.maxY)
            )
            path.addQuadCurve(
                to: CGPoint(x: maxX - radius, y: rect.maxY),
                control: CGPoint(x: maxX - 15, y: rect.maxY)
            )
            path.addLine(to: CGPoint(x: rect.minX + radius, y: rect.maxY))
            path.addArc(
                center: CGPoint(x: rect.minX + radius, y: rect.maxY - radius),
                radius: radius,
                startAngle: .degrees(90),
                endAngle: .degrees(180),
                clockwise: false
            )
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
            path.addArc(
                center: CGPoint(x: rect.minX + radius, y: rect.minY + radius),
                radius: radius,
                startAngle: .degrees(180),
                endAngle: .degrees(270),
                clockwise: false
            )
        } else {
            let minX = rect.minX + tailWidth
            path.move(to: CGPoint(x: minX + radius, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
            path.addArc(
                center: CGPoint(x: rect.maxX - radius, y: rect.minY + radius),
                radius: radius,
                startAngle: .degrees(-90),
                endAngle: .degrees(0),
                clockwise: false
            )
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
            path.addArc(
                center: CGPoint(x: rect.maxX - radius, y: rect.maxY - radius),
                radius: radius,
                startAngle: .degrees(0),
                endAngle: .degrees(90),
                clockwise: false
            )
            path.addLine(to: CGPoint(x: minX + radius, y: rect.maxY))
            path.addQuadCurve(
                to: CGPoint(x: minX + 12, y: rect.maxY - 2),
                control: CGPoint(x: minX + 15, y: rect.maxY)
            )
            path.addQuadCurve(
                to: CGPoint(x: rect.minX, y: rect.maxY),
                control: CGPoint(x: minX + 3, y: rect.maxY)
            )
            path.addQuadCurve(
                to: CGPoint(x: minX, y: rect.maxY - 12),
                control: CGPoint(x: minX, y: rect.maxY - 2)
            )
            path.addLine(to: CGPoint(x: minX, y: rect.minY + radius))
            path.addArc(
                center: CGPoint(x: minX + radius, y: rect.minY + radius),
                radius: radius,
                startAngle: .degrees(180),
                endAngle: .degrees(270),
                clockwise: false
            )
        }
        path.closeSubpath()
        return path
    }
}
