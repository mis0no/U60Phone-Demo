import SwiftUI

struct IncomingCallView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let session: CallSession

    private var matchedContact: PhoneContact? {
        store.contact(matching: session.phoneNumber)
    }

    var body: some View {
        GeometryReader { geo in
            let fullW = geo.size.width + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing
            let fullH = geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom
            let aspectRatio = max(fullW, fullH) / max(min(fullW, fullH), 1)
            let isDuoDevice = (horizontalSizeClass == .regular)
                || (geo.safeAreaInsets.trailing >= 44)
                || (min(fullW, fullH) >= 450 && aspectRatio < 1.75)
            let isDuoLandscape = isDuoDevice && (fullW > fullH)
            let isCompactH = geo.size.height < 680
            let avatarSize: CGFloat = isCompactH ? 96 : 120
            let actionSpacing = min(88, max(44, geo.size.width * 0.22))
            let auxSpacing = min(56, max(32, geo.size.width * 0.14))
            let mainBtnSize: CGFloat = isCompactH ? 68 : 76

            ZStack {
                // 与通话页统一：有联系人照片 -> 全屏实时高斯模糊；其余 -> 日/夜自适应 3×3 MeshGradient 海报
                PosterMeshBackgroundView(
                    imageData: matchedContact?.avatarImageData,
                    blurPhotoForCallScreen: true
                )

                if isDuoLandscape {
                    let leftHalfW = max(260, floor(fullW * 0.5))
                    let heroDiameter = min(372, max(210, min(leftHalfW * 0.77, floor(fullH * 0.543))))
                    let rightTopAnchor = max(48, floor(fullH * 0.250))

                    HStack(spacing: 0) {
                        VStack {
                            Spacer()
                            incomingHeroAvatar(size: heroDiameter)
                            Spacer()
                        }
                        .frame(width: leftHalfW)
                        .frame(maxHeight: .infinity)

                        VStack(spacing: 0) {
                            VStack(spacing: 4) {
                                Text("来电")
                                    .font(.title2.weight(.medium))
                                    .foregroundStyle(.white.opacity(0.76))
                                Text(session.displayName)
                                    .font(.system(size: 36, weight: .bold))
                                    .foregroundStyle(.white)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(2)
                                Text(session.region)
                                    .font(.title3.weight(.regular))
                                    .foregroundStyle(.white.opacity(0.80))
                            }
                            .padding(.top, rightTopAnchor)
                            .padding(.horizontal, 20)
                            .padding(.bottom, 22)

                            VStack(spacing: 22) {
                                incomingAuxActions(spacing: 42)
                                incomingAnswerActions(spacing: 64, mainBtnSize: min(82, max(66, floor(fullH * 0.119))))
                            }

                            Spacer(minLength: 16)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .ignoresSafeArea()
                } else if isDuoDevice {
                    let isUnfoldedPortrait = fullW >= 550
                    let heroDiameter: CGFloat = isUnfoldedPortrait
                        ? min(404, min(fullW * 0.60, floor(fullH * 0.413)))
                        : min(266, min(fullW * 0.56, floor(fullH * 0.381)))
                    let headerTopPad: CGFloat = isUnfoldedPortrait ? floor(fullH * 0.068) : floor(fullH * 0.048)
                    let headerToAvatarPad: CGFloat = isUnfoldedPortrait ? floor(fullH * 0.050) : floor(fullH * 0.004)
                    let btnSize: CGFloat = isUnfoldedPortrait
                        ? min(92, max(76, floor(fullH * 0.094)))
                        : min(82, max(66, floor(fullH * 0.117)))
                    let bottomPad: CGFloat = isUnfoldedPortrait
                        ? max(18, floor(fullH * 0.065) - 28)
                        : max(16, floor(fullH * 0.090) - 28)

                    VStack(spacing: 0) {
                        VStack(spacing: 4) {
                            Text("来电")
                                .font(.title2.weight(.medium))
                                .foregroundStyle(.white.opacity(0.76))
                            Text(session.displayName)
                                .font(.system(size: isUnfoldedPortrait ? 38 : 35, weight: .bold))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.55)
                            Text(session.region.isEmpty ? " " : session.region)
                                .font(.title3.weight(.regular))
                                .foregroundStyle(.white.opacity(0.76))
                        }
                        .padding(.top, headerTopPad)
                        .padding(.horizontal, 24)

                        incomingHeroAvatar(size: heroDiameter)
                            .padding(.top, headerToAvatarPad)

                        Spacer(minLength: 8)

                        VStack(spacing: isUnfoldedPortrait ? 22 : 16) {
                            incomingAuxActions(spacing: isUnfoldedPortrait ? 72 : 48)
                            incomingAnswerActions(spacing: isUnfoldedPortrait ? 96 : 64, mainBtnSize: btnSize)
                        }
                        .padding(.bottom, bottomPad)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea()
                } else {
                    VStack(spacing: 0) {
                        Spacer(minLength: isCompactH ? 20 : 48)

                        // 来电人主视觉
                        VStack(spacing: 12) {
                            incomingHeroAvatar(size: avatarSize)

                            Text(session.displayName)
                                .font(.system(size: isCompactH ? 30 : 36, weight: .bold))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .padding(.top, 4)

                            Text(session.region)
                                .font(.title3.weight(.regular))
                                .foregroundStyle(.white.opacity(0.80))
                        }
                        .padding(.horizontal, 24)

                        Spacer()

                        // iOS 原生来电底部辅助操作（纯原生 .clear 液态玻璃）+ 拒绝/接听大圆钮
                        VStack(spacing: isCompactH ? 22 : 34) {
                            incomingAuxActions(spacing: auxSpacing)
                            incomingAnswerActions(spacing: actionSpacing, mainBtnSize: mainBtnSize)
                        }
                        .padding(.bottom, isCompactH ? 24 : 54)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private func incomingAuxActions(spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            Button {
                store.declineOrEndCall()
                store.showToast("已设置 1 小时后提醒回电", symbol: "alarm.fill")
            } label: {
                VStack(spacing: 8) {
                    Image(systemName: "alarm.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.white)
                        .frame(width: 54, height: 54)
                        .glassEffect(.clear.interactive(), in: .circle)
                    Text("提醒我")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.92))
                }
            }
            .buttonStyle(.plain)

            Button {
                _ = store.startOrOpenConversation(
                    recipient: session.phoneNumber,
                    initialText: "我现在不方便接听，稍后给您回电话。"
                )
                store.declineOrEndCall()
                store.showToast("已自动回复短信并挂断", symbol: "message.fill")
            } label: {
                VStack(spacing: 8) {
                    Image(systemName: "message.fill")
                        .font(.system(size: 20))
                        .foregroundStyle(.white)
                        .frame(width: 54, height: 54)
                        .glassEffect(.clear.interactive(), in: .circle)
                    Text("信息")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.92))
                }
            }
            .buttonStyle(.plain)
        }
    }

    private func incomingAnswerActions(spacing: CGFloat, mainBtnSize: CGFloat) -> some View {
        HStack(spacing: spacing) {
            Button {
                store.declineOrEndCall()
            } label: {
                VStack(spacing: 10) {
                    Image(systemName: "phone.down.fill")
                        .font(.system(size: mainBtnSize * 0.40, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: mainBtnSize, height: mainBtnSize)
                        .glassEffect(.regular.tint(.red).interactive(), in: .circle)
                    Text("拒绝")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.92))
                }
            }
            .buttonStyle(.plain)

            Button {
                store.answerIncomingCall()
            } label: {
                VStack(spacing: 10) {
                    Image(systemName: "phone.fill")
                        .font(.system(size: mainBtnSize * 0.40, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: mainBtnSize, height: mainBtnSize)
                        .glassEffect(.regular.tint(.green).interactive(), in: .circle)
                    Text("接听")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.92))
                }
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func incomingHeroAvatar(size: CGFloat) -> some View {
        if let matchedContact, let data = matchedContact.avatarImageData, let uiImage = PosterPaletteExtractor.cachedImage(for: data) {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * (50.0 / 225.0), style: .continuous))
        } else if let matchedContact {
            CrystalLensAvatarCircle(size: size) {
                Text(matchedContact.resolvedMonogram)
                    .font(.system(size: size * (92.0 / 225.0), weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.95))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .padding(.horizontal, size * 0.08)
            }
        } else {
            CrystalLensAvatarCircle(size: size) {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .clear)
                    .frame(width: size * (214.0 / 225.0), height: size * (214.0 / 225.0))
            }
        }
    }
}
