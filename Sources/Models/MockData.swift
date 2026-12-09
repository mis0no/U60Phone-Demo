import Foundation
import UIKit

enum MockData {
    // 为带头像的演示联系人（如 Apple、阿里云、招商银行、中国建设银行等）程序化生成高清头像图，
    // 以便真机直接演示 PosterPaletteExtractor 实时从头像图片动态提取名片背景色！
    private static func renderLogoImage(
        topColor: UIColor,
        bottomColor: UIColor,
        symbolName: String? = nil,
        glyphText: String? = nil,
        tintColor: UIColor = .white
    ) -> Data? {
        let size = CGSize(width: 240, height: 240)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            let colors = [topColor.cgColor, bottomColor.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                ctx.cgContext.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: size.width / 2, y: 0),
                    end: CGPoint(x: size.width / 2, y: size.height),
                    options: []
                )
            }

            if let symbolName {
                let config = UIImage.SymbolConfiguration(pointSize: 118, weight: .semibold)
                if let sym = UIImage(systemName: symbolName, withConfiguration: config)?.withTintColor(tintColor, renderingMode: .alwaysOriginal) {
                    let symSize = sym.size
                    let origin = CGPoint(x: (size.width - symSize.width) / 2, y: (size.height - symSize.height) / 2)
                    sym.draw(in: CGRect(origin: origin, size: symSize))
                }
            } else if let glyphText {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 110, weight: .bold),
                    .foregroundColor: tintColor
                ]
                let textSize = (glyphText as NSString).size(withAttributes: attrs)
                let origin = CGPoint(x: (size.width - textSize.width) / 2, y: (size.height - textSize.height) / 2)
                (glyphText as NSString).draw(at: origin, withAttributes: attrs)
            }
        }
        return image.pngData()
    }

    private static func renderAliyunLogoImage() -> Data? {
        let size = CGSize(width: 240, height: 240)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { ctx in
            let colors = [
                UIColor(red: 1.00, green: 0.48, blue: 0.08, alpha: 1.0).cgColor,
                UIColor(red: 0.96, green: 0.34, blue: 0.00, alpha: 1.0).cgColor
            ] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                ctx.cgContext.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: 0),
                    end: CGPoint(x: size.width, y: size.height),
                    options: []
                )
            }

            let cg = ctx.cgContext
            cg.setStrokeColor(UIColor.white.cgColor)
            cg.setLineWidth(18)
            cg.setLineCap(.round)
            cg.setLineJoin(.round)

            // 左侧 [ 括号
            let leftPath = UIBezierPath()
            leftPath.move(to: CGPoint(x: 86, y: 74))
            leftPath.addLine(to: CGPoint(x: 62, y: 74))
            leftPath.addQuadCurve(to: CGPoint(x: 46, y: 90), controlPoint: CGPoint(x: 46, y: 74))
            leftPath.addLine(to: CGPoint(x: 46, y: 150))
            leftPath.addQuadCurve(to: CGPoint(x: 62, y: 166), controlPoint: CGPoint(x: 46, y: 166))
            leftPath.addLine(to: CGPoint(x: 86, y: 166))
            cg.addPath(leftPath.cgPath)

            // 右侧 ] 括号
            let rightPath = UIBezierPath()
            rightPath.move(to: CGPoint(x: 154, y: 74))
            rightPath.addLine(to: CGPoint(x: 178, y: 74))
            rightPath.addQuadCurve(to: CGPoint(x: 194, y: 90), controlPoint: CGPoint(x: 194, y: 74))
            rightPath.addLine(to: CGPoint(x: 194, y: 150))
            rightPath.addQuadCurve(to: CGPoint(x: 178, y: 166), controlPoint: CGPoint(x: 194, y: 166))
            rightPath.addLine(to: CGPoint(x: 154, y: 166))
            cg.addPath(rightPath.cgPath)

            // 中间横杠 -
            cg.move(to: CGPoint(x: 94, y: 120))
            cg.addLine(to: CGPoint(x: 146, y: 120))
            cg.strokePath()
        }
        return image.pngData()
    }

    static func contacts() -> [PhoneContact] {
        let applePhoto = renderLogoImage(
            topColor: UIColor(white: 0.56, alpha: 1.0),
            bottomColor: UIColor(white: 0.44, alpha: 1.0),
            symbolName: "apple.logo",
            tintColor: UIColor(white: 0.94, alpha: 1.0)
        )
        let aliyunPhoto = renderAliyunLogoImage()
        let bilibiliPhoto = renderLogoImage(
            topColor: UIColor(red: 0.14, green: 0.68, blue: 0.96, alpha: 1.0),
            bottomColor: UIColor(red: 0.06, green: 0.54, blue: 0.88, alpha: 1.0),
            symbolName: "play.tv.fill"
        )
        let ccbPhoto = renderLogoImage(
            topColor: UIColor(red: 0.06, green: 0.42, blue: 0.84, alpha: 1.0),
            bottomColor: UIColor(red: 0.02, green: 0.28, blue: 0.66, alpha: 1.0),
            symbolName: "building.columns.fill"
        )
        let cmbPhoto = renderLogoImage(
            topColor: UIColor(red: 0.88, green: 0.14, blue: 0.22, alpha: 1.0),
            bottomColor: UIColor(red: 0.66, green: 0.06, blue: 0.14, alpha: 1.0),
            symbolName: "creditcard.fill"
        )

        return [
            PhoneContact(
                name: "Apple",
                phoneNumber: "400 666 8800",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "手机", number: "400 666 8800"),
                    LabeledPhoneNumber(label: "手机", number: "400 627 2273"),
                    LabeledPhoneNumber(label: "手机", number: "400 619 8141"),
                    LabeledPhoneNumber(label: "手机", number: "(21) 6179 1000"),
                    LabeledPhoneNumber(label: "北京", number: "(010) 8525 5588")
                ],
                email: "noreply@email.apple.com",
                region: "官方服务号",
                company: "Apple",
                avatarInitials: "A",
                avatarSymbol: "apple.logo",
                avatarImageData: applePhoto,
                avatarHue: .slate,
                isFavorite: false,
                groupName: "官方服务号"
            ),
            PhoneContact(
                name: "阿里巴巴",
                phoneNumber: "+86 571 8502 2088",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "工作", number: "+86 571 8502 2088")
                ],
                email: "service@alibaba-inc.com",
                region: "浙江 杭州",
                company: "阿里巴巴集团",
                avatarInitials: "阿",
                avatarHue: .orange,
                isFavorite: false,
                groupName: "官方服务号"
            ),
            PhoneContact(
                name: "阿里云",
                phoneNumber: "95187",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "客服热线", number: "95187"),
                    LabeledPhoneNumber(label: "销售专线", number: "400 801 3260"),
                    LabeledPhoneNumber(label: "香港节点支持", number: "+852 3018 3388")
                ],
                email: "cloud@aliyun.com",
                region: "官方服务号",
                company: "阿里云计算",
                avatarInitials: "云",
                avatarImageData: aliyunPhoto,
                avatarHue: .orange,
                isFavorite: true,
                groupName: "官方服务号"
            ),
            PhoneContact(
                name: "爸爸",
                phoneNumber: "+86 139 2210 6688",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "手机", number: "+86 139 2210 6688")
                ],
                email: "dad@icloud.com",
                region: "广东 深圳 联通",
                avatarInitials: "爸",
                avatarHue: .blue,
                isFavorite: true,
                groupName: "家人"
            ),
            PhoneContact(
                name: "哔哩哔哩",
                phoneNumber: "400 178 2233",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "官方客服", number: "400 178 2233")
                ],
                email: "help@bilibili.com",
                region: "上海",
                avatarInitials: "B",
                avatarImageData: bilibiliPhoto,
                avatarHue: .blue,
                isFavorite: false,
                groupName: "官方服务号"
            ),
            PhoneContact(
                name: "必胜客",
                phoneNumber: "400 812 3123",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "订餐热线", number: "400 812 3123")
                ],
                region: "官方服务号",
                avatarInitials: "必",
                avatarHue: .red,
                isFavorite: false,
                groupName: "官方服务号"
            ),
            PhoneContact(
                name: "陈林",
                givenName: "林",
                familyName: "陈",
                phoneNumber: "+86 186 8892 3104",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "手机", number: "+86 186 8892 3104"),
                    LabeledPhoneNumber(label: "香港", number: "+852 6219 4802")
                ],
                email: "chenlin@studio.hk",
                region: "上海 联通",
                company: "深港跨境工作室",
                avatarInitials: "陈",
                avatarHue: .indigo,
                isFavorite: true,
                groupName: "工作"
            ),
            PhoneContact(
                name: "菜鸟驿站",
                phoneNumber: "9519666",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "客服热线", number: "9519666")
                ],
                region: "官方服务号",
                avatarInitials: "菜",
                avatarHue: .blue,
                isFavorite: false,
                groupName: "官方服务号"
            ),
            PhoneContact(
                name: "曹操出行",
                phoneNumber: "400 608 1222",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "客服热线", number: "400 608 1222")
                ],
                region: "官方服务号",
                avatarInitials: "曹",
                avatarHue: .green,
                isFavorite: false,
                groupName: "官方服务号"
            ),
            PhoneContact(
                name: "Sitong Dong",
                givenName: "Sitong",
                familyName: "Dong",
                phoneNumber: "130 5039 8583",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "手机", number: "130 5039 8583")
                ],
                email: "sitong@mail.com",
                region: "北京 联通",
                avatarInitials: "SD",
                avatarImageData: nil, // 无头像：演示默认 Sitong Dong 透明玻璃圆盘 + 深紫灰渐变
                avatarHue: .slate,
                isFavorite: false,
                groupName: "工作"
            ),
            PhoneContact(
                name: "Jianhua Guo",
                givenName: "Jianhua",
                familyName: "Guo",
                phoneNumber: "+86 138 1776 8477",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "手机", number: "+86 138 1776 8477")
                ],
                email: "jianhua@work.cn",
                region: "上海",
                avatarInitials: "JG",
                avatarHue: .slate,
                isFavorite: false,
                groupName: "工作"
            ),
            PhoneContact(
                name: "林嘉欣",
                givenName: "嘉欣",
                familyName: "林",
                phoneNumber: "+86 150 1129 4470",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "手机", number: "+86 150 1129 4470")
                ],
                email: "jiaxin@design.cn",
                region: "北京 移动",
                company: "产品设计组",
                avatarInitials: "林",
                avatarHue: .teal,
                isFavorite: false,
                groupName: "工作"
            ),
            PhoneContact(
                name: "妈妈",
                phoneNumber: "+86 138 0013 8000",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "手机", number: "+86 138 0013 8000"),
                    LabeledPhoneNumber(label: "住宅", number: "0755 8219 4001")
                ],
                region: "广东 深圳 移动",
                avatarInitials: "妈",
                avatarHue: .pink,
                isFavorite: true,
                groupName: "家人"
            ),
            PhoneContact(
                name: "顺丰小哥 · 张师傅",
                givenName: "师傅",
                familyName: "张",
                phoneNumber: "+86 136 9182 0521",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "手机", number: "+86 136 9182 0521")
                ],
                region: "广东 深圳 移动",
                company: "顺丰速运",
                avatarInitials: "顺",
                avatarSymbol: "shippingbox.fill",
                avatarHue: .orange,
                isFavorite: false,
                groupName: "工作"
            ),
            PhoneContact(
                name: "物业管家",
                phoneNumber: "+86 185 6621 0912",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "手机", number: "+86 185 6621 0912"),
                    LabeledPhoneNumber(label: "值班室", number: "0755 2660 8810")
                ],
                region: "广东 深圳 联通",
                company: "滨海花园物业",
                avatarInitials: "物",
                avatarSymbol: "house.fill",
                avatarHue: .green,
                isFavorite: false,
                groupName: "家人"
            ),
            PhoneContact(
                name: "招商银行客户经理",
                phoneNumber: "+86 755 8319 8888",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "工作", number: "+86 755 8319 8888"),
                    LabeledPhoneNumber(label: "客服热线", number: "95555")
                ],
                email: "vip@cmbchina.com",
                region: "广东 深圳 固话",
                company: "招商银行深圳分行",
                avatarInitials: "招",
                avatarImageData: cmbPhoto,
                avatarHue: .red,
                isFavorite: false,
                groupName: "官方服务号"
            ),
            PhoneContact(
                name: "中国建设银行",
                phoneNumber: "95533",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "客服热线", number: "95533")
                ],
                region: "官方服务号",
                avatarInitials: "建",
                avatarImageData: ccbPhoto,
                avatarHue: .blue,
                isFavorite: false,
                groupName: "官方服务号"
            ),
            PhoneContact(
                name: "中国联通客服",
                phoneNumber: "10010",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "客服热线", number: "10010"),
                    LabeledPhoneNumber(label: "宽带报修", number: "10010")
                ],
                region: "官方服务号",
                company: "中国联通",
                avatarInitials: "联",
                avatarSymbol: "antenna.radiowaves.left.and.right",
                avatarHue: .red,
                isFavorite: false,
                groupName: "官方服务号"
            ),
            PhoneContact(
                name: "中国银联",
                phoneNumber: "95516",
                phoneNumbers: [
                    LabeledPhoneNumber(label: "客服热线", number: "95516")
                ],
                region: "官方服务号",
                avatarInitials: "银",
                avatarHue: .teal,
                isFavorite: false,
                groupName: "官方服务号"
            )
        ]
    }

    static func callRecords() -> [CallRecord] {
        let now = Date()
        return [
            CallRecord(
                displayName: "132 4809 0158",
                phoneNumber: "+86 132 4809 0158",
                region: "上海",
                direction: .incoming,
                date: now.addingTimeInterval(-12 * 60),
                durationSeconds: 63,
                hasRecording: true,
                aiSummary: "确认浦东快递件已签收并转放物业代收点。",
                transcript: [
                    TranscriptLine(speaker: "132 4809 0158", isRemote: true, timestamp: "00:02", text: "你好，这边是上海配送站，包裹已经帮你放前台了。"),
                    TranscriptLine(speaker: "我", isRemote: false, timestamp: "00:08", text: "好的谢谢，晚点家里人去拿。")
                ],
                avatarInitials: "",
                avatarHue: .slate
            ),
            CallRecord(
                displayName: "顺丰小哥 · 张师傅",
                phoneNumber: "+86 136 9182 0521",
                region: "广东 深圳",
                direction: .incoming,
                date: now.addingTimeInterval(-38 * 60),
                durationSeconds: 47,
                hasRecording: true,
                aiSummary: "快递已放到小区东门丰巢 3 号柜，取件码稍后短信发送，确认无需当面签收。",
                transcript: [
                    TranscriptLine(speaker: "顺丰小哥 · 张师傅", isRemote: true, timestamp: "00:03", text: "你好，顺丰快递，你有个中兴的包裹到了，现在方便在家收吗？"),
                    TranscriptLine(speaker: "我", isRemote: false, timestamp: "00:11", text: "我人这几天在香港，麻烦直接放东门丰巢柜吧，谢谢师傅。"),
                    TranscriptLine(speaker: "顺丰小哥 · 张师傅", isRemote: true, timestamp: "00:22", text: "好的，放东门 3 号柜，等下短信会把取件码发你手机上。"),
                    TranscriptLine(speaker: "我", isRemote: false, timestamp: "00:35", text: "好嘞辛苦了，拜拜。")
                ],
                avatarInitials: "顺",
                avatarSymbol: "shippingbox.fill",
                avatarHue: .orange
            ),
            CallRecord(
                displayName: "招商银行客户经理",
                phoneNumber: "+86 755 8319 8888",
                region: "广东 深圳",
                direction: .missed,
                date: now.addingTimeInterval(-95 * 60),
                durationSeconds: 0,
                hasRecording: false,
                hasVoicemail: true,
                aiSummary: "语音信箱留言：您好，您的招行金葵花跨境服务回访已登记，方便时请回电。",
                avatarInitials: "招",
                avatarSymbol: "building.columns.fill",
                avatarHue: .red,
                callCount: 2
            ),
            CallRecord(
                displayName: "176 2198 5732",
                phoneNumber: "+86 176 2198 5732",
                region: "上海",
                direction: .incoming,
                date: now.addingTimeInterval(-3 * 3600),
                durationSeconds: 32,
                hasRecording: false,
                avatarInitials: "",
                avatarHue: .slate
            ),
            CallRecord(
                displayName: "妈妈",
                phoneNumber: "+86 138 0013 8000",
                region: "广东 深圳",
                direction: .outgoing,
                date: now.addingTimeInterval(-4.5 * 3600),
                durationSeconds: 512,
                hasRecording: true,
                aiSummary: "确认下周五回深圳吃晚饭；家中书房的 U60 Pro 绿灯常亮、连接正常。",
                transcript: [
                    TranscriptLine(speaker: "我", isRemote: false, timestamp: "00:04", text: "妈，听得清楚吗？我刚从香港用家里那个随身 Wi-Fi 转发打过来的。"),
                    TranscriptLine(speaker: "妈妈", isRemote: true, timestamp: "00:12", text: "很清楚啊，跟平时打电话一样，一点没杂音。你下周几回来？"),
                    TranscriptLine(speaker: "我", isRemote: false, timestamp: "00:25", text: "下周五下午过关，晚上回家吃饭。")
                ],
                avatarInitials: "妈",
                avatarHue: .pink
            ),
            CallRecord(
                displayName: "Jianhua Guo",
                phoneNumber: "+86 138 1776 8477",
                region: "手机",
                direction: .incoming,
                date: now.addingTimeInterval(-22 * 3600),
                durationSeconds: 128,
                hasRecording: true,
                aiSummary: "确认周三上午同步设计评审时间，线上会议链接稍后发邮件。",
                avatarInitials: "JG",
                avatarHue: .slate
            ),
            CallRecord(
                displayName: "(010) 5635 4150",
                phoneNumber: "+86 10 5635 4150",
                region: "北京",
                direction: .incoming,
                date: now.addingTimeInterval(-25 * 3600),
                durationSeconds: 74,
                hasRecording: false,
                avatarInitials: "",
                avatarHue: .slate
            ),
            CallRecord(
                displayName: "陈林",
                phoneNumber: "+86 186 8892 3104",
                region: "上海",
                direction: .incoming,
                date: now.addingTimeInterval(-28 * 3600),
                durationSeconds: 184,
                hasRecording: true,
                aiSummary: "确认香港阿里云轻量中继已切到大陆优化 BGP，晚高峰延迟稳定在 38ms 左右。",
                transcript: [
                    TranscriptLine(speaker: "陈林", isRemote: true, timestamp: "00:05", text: "你这套 U60 Pro 放家里连香港阿里云，现在音质和延迟怎么样？"),
                    TranscriptLine(speaker: "我", isRemote: false, timestamp: "00:16", text: "我手机插着 3HK，延迟基本一百毫秒出头，完全不抢话。")
                ],
                avatarInitials: "陈",
                avatarHue: .indigo
            ),
            CallRecord(
                displayName: "130 4412 9131",
                phoneNumber: "+86 130 4412 9131",
                region: "上海",
                direction: .incoming,
                date: now.addingTimeInterval(-46 * 3600),
                durationSeconds: 51,
                hasRecording: false,
                avatarInitials: "",
                avatarHue: .slate
            ),
            CallRecord(
                displayName: "(010) 5785 7618",
                phoneNumber: "+86 10 5785 7618",
                region: "北京",
                direction: .missed,
                date: now.addingTimeInterval(-52 * 3600),
                durationSeconds: 0,
                hasRecording: false,
                hasVoicemail: true,
                avatarInitials: "",
                avatarHue: .slate
            ),
            CallRecord(
                displayName: "林嘉欣",
                phoneNumber: "+86 150 1129 4470",
                region: "北京",
                direction: .outgoing,
                date: now.addingTimeInterval(-60 * 3600),
                durationSeconds: 315,
                hasRecording: false,
                avatarInitials: "林",
                avatarHue: .teal
            ),
            CallRecord(
                displayName: "9521 3088",
                phoneNumber: "95213088",
                region: "北京 · 疑似推销",
                direction: .missed,
                date: now.addingTimeInterval(-66 * 3600),
                durationSeconds: 0,
                hasRecording: false,
                isSpam: true,
                avatarInitials: "",
                avatarHue: .slate
            ),
            CallRecord(
                displayName: "爸爸",
                phoneNumber: "+86 139 2210 6688",
                region: "广东 深圳",
                direction: .outgoing,
                date: now.addingTimeInterval(-78 * 3600),
                durationSeconds: 245,
                hasRecording: false,
                avatarInitials: "爸",
                avatarHue: .blue
            ),
            CallRecord(
                displayName: "184 6690 3733",
                phoneNumber: "+86 184 6690 3733",
                region: "上海",
                direction: .incoming,
                date: now.addingTimeInterval(-96 * 3600),
                durationSeconds: 42,
                hasRecording: false,
                avatarInitials: "",
                avatarHue: .slate
            ),
            CallRecord(
                displayName: "物业管家",
                phoneNumber: "+86 185 6621 0912",
                region: "广东 深圳",
                direction: .incoming,
                date: now.addingTimeInterval(-120 * 3600),
                durationSeconds: 88,
                hasRecording: false,
                avatarInitials: "物",
                avatarSymbol: "house.fill",
                avatarHue: .green
            )
        ]
    }

    static func conversations() -> [SMSConversation] {
        let now = Date()
        return [
            SMSConversation(
                senderName: "妈妈",
                phoneNumber: "+86 138 0013 8000",
                avatarInitials: "妈",
                avatarHue: .pink,
                isPinned: true,
                unreadCount: 0,
                messages: [
                    SMSMessage(text: "刚看书房那个小黑盒子电量一直停在 65%，没发热，挺好的。", date: now.addingTimeInterval(-3 * 3600), isFromMe: false),
                    SMSMessage(text: "对，我开了直供电保护上限 65%，这样常年插着电也不会鼓包。", date: now.addingTimeInterval(-2.9 * 3600), isFromMe: true, deliveryStatus: "已通过联通 SMS 发送")
                ]
            ),
            SMSConversation(
                senderName: "爸爸",
                phoneNumber: "+86 139 2210 6688",
                avatarInitials: "爸",
                avatarHue: .blue,
                isPinned: true,
                unreadCount: 0,
                messages: [
                    SMSMessage(text: "宽带今天上午续费完了，路由器没断网。", date: now.addingTimeInterval(-20 * 3600), isFromMe: false),
                    SMSMessage(text: "收到，我在香港这边看到在线状态一直绿灯。", date: now.addingTimeInterval(-19.5 * 3600), isFromMe: true, deliveryStatus: "已通过联通 SMS 发送")
                ]
            ),
            SMSConversation(
                senderName: "招商银行",
                phoneNumber: "95555",
                avatarInitials: "招",
                avatarSymbol: "building.columns.fill",
                avatarHue: .red,
                isPinned: false,
                unreadCount: 1,
                isServiceSender: true,
                messages: [
                    SMSMessage(text: "【招商银行】您账户 4253 于 12 月 08 日 19:54 银联扣款人民币 281.73 元，余额 12,840.50 元。", date: now.addingTimeInterval(-5 * 3600), isFromMe: false),
                    SMSMessage(text: "【招商银行】验证码 849201，您正在进行跨境快捷支付验证，5 分钟内有效，请勿向他人泄露。", date: now.addingTimeInterval(-4 * 60), isFromMe: false)
                ]
            ),
            SMSConversation(
                senderName: "中国建设银行",
                phoneNumber: "95533",
                avatarInitials: "建",
                avatarSymbol: "building.columns.fill",
                avatarHue: .blue,
                isPinned: false,
                unreadCount: 0,
                isServiceSender: true,
                messages: [
                    SMSMessage(text: "【建设银行】您已于 12 月 09 日 22 时，通过建行手机银行渠道成功设置尾号为 7082 的龙卡快捷支付限额。", date: now.addingTimeInterval(-16 * 3600), isFromMe: false)
                ]
            ),
            SMSConversation(
                senderName: "中国工商银行",
                phoneNumber: "95588",
                avatarInitials: "工",
                avatarSymbol: "building.columns.fill",
                avatarHue: .red,
                isPinned: false,
                unreadCount: 0,
                isServiceSender: true,
                messages: [
                    SMSMessage(text: "您尾号 0960 的卡 12 月 9 日 21:59 已成功定制工银信使余额变动提醒服务。【工商银行】", date: now.addingTimeInterval(-18 * 3600), isFromMe: false)
                ]
            ),
            SMSConversation(
                senderName: "中国联通",
                phoneNumber: "10010",
                avatarInitials: "联",
                avatarSymbol: "antenna.radiowaves.left.and.right",
                avatarHue: .red,
                isPinned: false,
                unreadCount: 1,
                isServiceSender: true,
                messages: [
                    SMSMessage(text: "【中国联通】尊敬的客户，您当前的 8 元保号套餐本月剩余语音 28 分钟，通用流量 1.00GB，VoLTE 高清语音服务已开启。", date: now.addingTimeInterval(-42 * 60), isFromMe: false)
                ]
            ),
            SMSConversation(
                senderName: "中国银联",
                phoneNumber: "95516",
                avatarInitials: "银",
                avatarSymbol: "creditcard.fill",
                avatarHue: .teal,
                isPinned: false,
                unreadCount: 1,
                isServiceSender: true,
                messages: [
                    SMSMessage(text: "同意 24", date: now.addingTimeInterval(-26 * 3600), isFromMe: true, deliveryStatus: "已通过联通 SMS 发送")
                ]
            ),
            SMSConversation(
                senderName: "丰巢智能柜",
                phoneNumber: "106980001234",
                avatarInitials: "丰",
                avatarSymbol: "shippingbox.fill",
                avatarHue: .orange,
                isPinned: false,
                unreadCount: 0,
                isServiceSender: true,
                messages: [
                    SMSMessage(text: "【丰巢】您的顺丰包裹已存入滨海花园东门 3 号柜，取件码 529104，请及时领取。", date: now.addingTimeInterval(-15 * 60), isFromMe: false)
                ]
            ),
            SMSConversation(
                senderName: "Apple",
                phoneNumber: "400 666 8800",
                avatarInitials: "A",
                avatarSymbol: "apple.logo",
                avatarHue: .slate,
                isPinned: false,
                unreadCount: 0,
                isServiceSender: true,
                messages: [
                    SMSMessage(text: "Apple Store：你的签到时段快到了。我们期待你的光临。", date: now.addingTimeInterval(-56 * 3600), isFromMe: false)
                ]
            ),
            SMSConversation(
                senderName: "中国南方航空",
                phoneNumber: "95539",
                avatarInitials: "南",
                avatarSymbol: "airplane",
                avatarHue: .blue,
                isPinned: false,
                isMuted: true,
                unreadCount: 0,
                isServiceSender: true,
                messages: [
                    SMSMessage(text: "【南航】您的本月里程账单已出炉，点击关注「中国南方航空」官方服务号查看明细。", date: now.addingTimeInterval(-72 * 3600), isFromMe: false)
                ]
            ),
            SMSConversation(
                senderName: "陈林",
                phoneNumber: "+86 186 8892 3104",
                avatarInitials: "陈",
                avatarHue: .indigo,
                isPinned: false,
                unreadCount: 0,
                messages: [
                    SMSMessage(text: "有空把 iOS 27 打包出来的 IPA 发我测一下液态玻璃效果！", date: now.addingTimeInterval(-6 * 3600), isFromMe: false),
                    SMSMessage(text: "好，GitHub Actions 用 xcode-27 跑完就发你 SideStore 签一下。", date: now.addingTimeInterval(-5.8 * 3600), isFromMe: true, deliveryStatus: "已通过联通 SMS 发送")
                ]
            ),
            SMSConversation(
                senderName: "12306 铁路客服",
                phoneNumber: "12306",
                avatarInitials: "铁",
                avatarSymbol: "tram.fill",
                avatarHue: .blue,
                isPinned: false,
                unreadCount: 0,
                isServiceSender: true,
                messages: [
                    SMSMessage(text: "【铁路12306】动态验证码 617392，用于登录身份核验，请勿转发他人。", date: now.addingTimeInterval(-30 * 3600), isFromMe: false)
                ]
            ),
            SMSConversation(
                senderName: "支付宝",
                phoneNumber: "95188",
                avatarInitials: "支",
                avatarSymbol: "lock.shield.fill",
                avatarHue: .blue,
                isPinned: false,
                unreadCount: 0,
                isServiceSender: true,
                messages: [
                    SMSMessage(text: "【支付宝】校验码 903412，用于新设备登录验证，请勿向他人泄露。", date: now.addingTimeInterval(-90 * 3600), isFromMe: false)
                ]
            ),
            SMSConversation(
                senderName: "中信银行",
                phoneNumber: "95558",
                avatarInitials: "信",
                avatarSymbol: "building.columns.fill",
                avatarHue: .red,
                isPinned: false,
                unreadCount: 0,
                isServiceSender: true,
                messages: [
                    SMSMessage(text: "【中信银行】欢迎使用中信银行手机银行，您本月的电子对账单已生成。", date: now.addingTimeInterval(-140 * 3600), isFromMe: false)
                ]
            )
        ]
    }
}
