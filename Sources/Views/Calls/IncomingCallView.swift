import SwiftUI

struct IncomingCallView: View {
    @Environment(AppStore.self) private var store
    let session: CallSession

    private var matchedContact: PhoneContact? {
        store.contact(matching: session.phoneNumber)
    }

    var body: some View {
        ZStack {
            // 与通话页统一：有联系人照片 -> 全屏实时高斯模糊；其余 -> 日/夜自适应 3×3 MeshGradient 海报
            PosterMeshBackgroundView(
                imageData: matchedContact?.avatarImageData,
                blurPhotoForCallScreen: true
            )

            VStack(spacing: 0) {
                Spacer(minLength: 48)

                // 来电人主视觉
                VStack(spacing: 12) {
                    incomingHeroAvatar

                    Text(session.displayName)
                        .font(.system(size: 36, weight: .bold))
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
                VStack(spacing: 34) {
                    HStack(spacing: 56) {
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
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.9))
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
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.9))
                            }
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 88) {
                        Button {
                            store.declineOrEndCall()
                        } label: {
                            VStack(spacing: 10) {
                                Image(systemName: "phone.down.fill")
                                    .font(.system(size: 30, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 76, height: 76)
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
                                    .font(.system(size: 30, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 76, height: 76)
                                    .glassEffect(.regular.tint(.green).interactive(), in: .circle)
                                Text("接听")
                                    .font(.subheadline)
                                    .foregroundStyle(.white.opacity(0.92))
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 54)
            }
        }
    }

    @ViewBuilder
    private var incomingHeroAvatar: some View {
        if let matchedContact, let data = matchedContact.avatarImageData, let uiImage = UIImage(data: data) {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
                .frame(width: 120, height: 120)
                .clipShape(Circle())
        } else if let matchedContact {
            ZStack {
                Text(matchedContact.resolvedMonogram)
                    .font(.system(size: 48, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.95))
            }
            .frame(width: 120, height: 120)
            .glassEffect(.clear, in: .circle)
        } else {
            ZStack {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .clear)
                    .frame(width: 112, height: 112)
            }
            .frame(width: 120, height: 120)
            .glassEffect(.clear, in: .circle)
        }
    }
}
