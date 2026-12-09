import SwiftUI

struct IncomingCallView: View {
    @Environment(AppStore.self) private var store
    let session: CallSession

    var body: some View {
        ZStack {
            // iOS 27 原生全屏动态模糊深色来电背景
            LinearGradient(
                colors: [
                    Color(red: 0.08, green: 0.13, blue: 0.22),
                    Color(red: 0.05, green: 0.08, blue: 0.14),
                    Color.black
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            Circle()
                .fill(session.avatarHue.gradientColors.first?.opacity(0.32) ?? Color.blue.opacity(0.3))
                .frame(width: 340, height: 340)
                .blur(radius: 90)
                .offset(y: -170)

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

                // 来电人主视觉
                VStack(spacing: 14) {
                    ContactAvatarView(
                        initials: session.avatarInitials,
                        symbol: session.avatarSymbol,
                        style: session.avatarHue,
                        size: 108
                    )
                    .shadow(color: .black.opacity(0.35), radius: 20, y: 10)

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
