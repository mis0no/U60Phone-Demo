import SwiftUI

struct IncomingCallView: View {
    @Environment(AppStore.self) private var store
    let session: CallSession

    private var matchedContact: PhoneContact? {
        store.contact(matching: session.phoneNumber)
    }

    var body: some View {
        let posterColors = PosterPaletteExtractor.gradientColors(for: matchedContact?.avatarImageData)

        ZStack {
            // 全屏海报背景（有头像自动取色，无头像使用默认深紫灰渐变）
            LinearGradient(
                colors: posterColors,
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                // 顶部线路胶囊标识（区分 3HK / 美卡 / 家中联通卡）
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color.green)
                        .frame(width: 7, height: 7)
                    Text("中国联通 VoLTE · 家中 U60 Pro")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.92))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .glassEffect(.regular, in: .capsule)
                .padding(.top, 26)

                Spacer(minLength: 28)

                // 来电人主视觉（与联系人名片 / 通话列表 100% 同步头像规则）
                VStack(spacing: 14) {
                    if let matchedContact {
                        ContactAvatarView(contact: matchedContact, size: 120)
                    } else {
                        ContactAvatarView(initials: "", size: 120, isUnknownCaller: true)
                    }

                    Text(session.displayName)
                        .font(.system(size: 38, weight: .semibold, design: .default))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)

                    Text("\(session.region) · \(session.phoneNumber)")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.75))
                }
                .padding(.horizontal, 24)

                Spacer()

                // iOS 原生来电底部辅助操作 + 拒绝/接听大圆钮
                VStack(spacing: 34) {
                    GlassEffectContainer(spacing: 56) {
                        HStack(spacing: 56) {
                            Button {
                                store.declineOrEndCall()
                                store.showToast("已设置 1 小时后提醒回电", symbol: "alarm.fill")
                            } label: {
                                VStack(spacing: 8) {
                                    Image(systemName: "alarm.fill")
                                        .font(.system(size: 20))
                                        .foregroundStyle(.white)
                                        .frame(width: 52, height: 52)
                                        .glassEffect(.regular.interactive(), in: .circle)
                                    Text("提醒我")
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.88))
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
                                        .frame(width: 52, height: 52)
                                        .glassEffect(.regular.interactive(), in: .circle)
                                    Text("信息")
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.88))
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    GlassEffectContainer(spacing: 88) {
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
                                        .foregroundStyle(.white.opacity(0.9))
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
                                        .foregroundStyle(.white.opacity(0.9))
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.bottom, 54)
            }
        }
        .preferredColorScheme(.dark)
    }
}
