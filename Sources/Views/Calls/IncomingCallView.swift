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
            let isLandscapeSplit = (horizontalSizeClass == .regular && geo.size.width > geo.size.height)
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

                if isLandscapeSplit {
                    let fullW = geo.size.width + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing
                    let leftHalfW = max(260, floor(fullW * 0.5) - geo.safeAreaInsets.leading)
                    let heroDiameter = min(365, max(210, min(leftHalfW * 0.74, geo.size.height * 0.54)))

                    HStack(spacing: 0) {
                        VStack {
                            Spacer()
                            incomingHeroAvatar(size: heroDiameter)
                            Spacer()
                        }
                        .frame(width: leftHalfW)
                        .frame(maxHeight: .infinity)

                        VStack(spacing: 28) {
                            Spacer()

                            VStack(spacing: 6) {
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
                            .padding(.horizontal, 20)

                            VStack(spacing: 24) {
                                incomingAuxActions(spacing: 42)
                                incomingAnswerActions(spacing: 56, mainBtnSize: 74)
                            }

                            Spacer()
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .ignoresSafeArea(.container, edges: .horizontal)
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
                    .ignoresSafeArea(.container, edges: .horizontal)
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
