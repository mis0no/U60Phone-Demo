import SwiftUI
import UIKit

/// 精准清除 iPhone Duo 展开态左栏从外层 UITabBarController 继承来的多余右侧安全区（~84pt）：
/// - 左栏位于物理折痕左侧，与右侧竖排 Tab 栏完全不重叠；
/// - 若不清除，左栏 UINavigationController 内的 List / 验证码卡 / 置顶网格 / 通讯录 A-Z 索引条都会被无故向左缩进 ~84pt 并留出大片空白；
/// - 仅作用于左栏自身的 UINavigationController / topViewController，绝不影响右栏对右侧竖排 Tab 栏的正常避让。
struct ClearSplitLeftTrailingSafeArea: UIViewRepresentable {
    func makeUIView(context: Context) -> ProbeView {
        ProbeView()
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.scheduleApply()
    }

    final class ProbeView: UIView {
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            scheduleApply()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            applyIfNeeded()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            applyIfNeeded()
        }

        func scheduleApply() {
            applyIfNeeded()
            DispatchQueue.main.async { [weak self] in
                self?.applyIfNeeded()
            }
        }

        func applyIfNeeded() {
            guard window != nil else { return }

            var responder: UIResponder? = self.next
            var navController: UINavigationController?
            var hostingVC: UIViewController?

            while let r = responder {
                if r is UITabBarController {
                    break
                }
                if hostingVC == nil, let vc = r as? UIViewController, !(vc is UINavigationController) {
                    hostingVC = vc
                }
                if let nav = r as? UINavigationController {
                    navController = nav
                    break
                }
                responder = r.next
            }

            if let nav = navController {
                let inheritedNavRight = nav.view.safeAreaInsets.right - nav.additionalSafeAreaInsets.right
                let targetNavAdditional: CGFloat = inheritedNavRight > 0.5 ? -inheritedNavRight : 0
                if abs(nav.additionalSafeAreaInsets.right - targetNavAdditional) > 0.5 {
                    nav.additionalSafeAreaInsets.right = targetNavAdditional
                    nav.view.setNeedsLayout()
                    nav.view.layoutIfNeeded()
                }
            }

            if let vc = hostingVC ?? navController?.topViewController {
                // 仅在 nav 归零后 vc 仍残留右侧安全区时再补充归零，避免与 nav 双重叠加
                if vc.view.safeAreaInsets.right > 0.5 || vc.additionalSafeAreaInsets.right < -0.5 {
                    let inheritedVCRight = vc.view.safeAreaInsets.right - vc.additionalSafeAreaInsets.right
                    let targetVCAdditional: CGFloat = inheritedVCRight > 0.5 ? -inheritedVCRight : 0
                    if abs(vc.additionalSafeAreaInsets.right - targetVCAdditional) > 0.5 {
                        vc.additionalSafeAreaInsets.right = targetVCAdditional
                        vc.view.setNeedsLayout()
                    }
                }
            }
        }
    }
}
