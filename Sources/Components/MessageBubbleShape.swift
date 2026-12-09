import SwiftUI

/// 精修版 iOS 27 原生「信息」App 带弯尾气泡形状（对齐参考图 2 比例与贴底弯尾）
struct MessageBubbleShape: Shape {
    let isFromMe: Bool
    let showsTail: Bool

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let r = min(19, min(w, h) / 2)

        if !showsTail {
            return Path(roundedRect: rect, cornerRadius: r)
        }

        let tailW: CGFloat = 5.5
        var p = Path()

        if isFromMe {
            let right = w - tailW
            p.move(to: CGPoint(x: r, y: 0))
            p.addLine(to: CGPoint(x: right - r, y: 0))
            p.addCurve(
                to: CGPoint(x: right, y: r),
                control1: CGPoint(x: right - r * 0.45, y: 0),
                control2: CGPoint(x: right, y: r * 0.45)
            )
            p.addLine(to: CGPoint(x: right, y: h - 13))
            // 精致贴底右下弯尾
            p.addCurve(
                to: CGPoint(x: w, y: h),
                control1: CGPoint(x: right, y: h - 4),
                control2: CGPoint(x: right + 2.5, y: h - 0.5)
            )
            p.addCurve(
                to: CGPoint(x: right - 10, y: h - 2.5),
                control1: CGPoint(x: right + 1, y: h + 0.5),
                control2: CGPoint(x: right - 4.5, y: h - 0.2)
            )
            p.addCurve(
                to: CGPoint(x: right - r, y: h),
                control1: CGPoint(x: right - 13, y: h - 0.4),
                control2: CGPoint(x: right - 15.5, y: h)
            )
            p.addLine(to: CGPoint(x: r, y: h))
            p.addCurve(
                to: CGPoint(x: 0, y: h - r),
                control1: CGPoint(x: r * 0.45, y: h),
                control2: CGPoint(x: 0, y: h - r * 0.45)
            )
            p.addLine(to: CGPoint(x: 0, y: r))
            p.addCurve(
                to: CGPoint(x: r, y: 0),
                control1: CGPoint(x: 0, y: r * 0.45),
                control2: CGPoint(x: r * 0.45, y: 0)
            )
        } else {
            let left = tailW
            p.move(to: CGPoint(x: left + r, y: 0))
            p.addLine(to: CGPoint(x: w - r, y: 0))
            p.addCurve(
                to: CGPoint(x: w, y: r),
                control1: CGPoint(x: w - r * 0.45, y: 0),
                control2: CGPoint(x: w, y: r * 0.45)
            )
            p.addLine(to: CGPoint(x: w, y: h - r))
            p.addCurve(
                to: CGPoint(x: w - r, y: h),
                control1: CGPoint(x: w, y: h - r * 0.45),
                control2: CGPoint(x: w - r * 0.45, y: h)
            )
            p.addLine(to: CGPoint(x: left + r, y: h))
            p.addCurve(
                to: CGPoint(x: left + 10, y: h - 2.5),
                control1: CGPoint(x: left + 15.5, y: h),
                control2: CGPoint(x: left + 13, y: h - 0.4)
            )
            // 精致贴底左下弯尾
            p.addCurve(
                to: CGPoint(x: 0, y: h),
                control1: CGPoint(x: left + 4.5, y: h - 0.2),
                control2: CGPoint(x: left - 1, y: h + 0.5)
            )
            p.addCurve(
                to: CGPoint(x: left, y: h - 13),
                control1: CGPoint(x: left - 2.5, y: h - 0.5),
                control2: CGPoint(x: left, y: h - 4)
            )
            p.addLine(to: CGPoint(x: left, y: r))
            p.addCurve(
                to: CGPoint(x: left + r, y: 0),
                control1: CGPoint(x: left, y: r * 0.45),
                control2: CGPoint(x: left + r * 0.45, y: 0)
            )
        }
        p.closeSubpath()
        return p
    }
}
