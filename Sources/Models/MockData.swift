import Foundation

enum MockData {
    static func contacts() -> [PhoneContact] {
        [
            PhoneContact(
                name: "妈妈",
                phoneNumber: "+86 138 0013 8000",
                region: "广东 深圳 移动",
                avatarInitials: "妈",
                avatarHue: .pink,
                isFavorite: true,
                groupName: "家人",
                notes: "家中紧急联系人"
            ),
            PhoneContact(
                name: "爸爸",
                phoneNumber: "+86 139 2210 6688",
                region: "广东 深圳 联通",
                avatarInitials: "爸",
                avatarHue: .blue,
                isFavorite: true,
                groupName: "家人",
                notes: "U60 Pro 放在书房书架上"
            ),
            PhoneContact(
                name: "陈林",
                phoneNumber: "+86 186 8892 3104",
                region: "上海 联通",
                company: "深港跨境工作室",
                avatarInitials: "陈",
                avatarHue: .indigo,
                isFavorite: true,
                groupName: "工作"
            ),
            PhoneContact(
                name: "林嘉欣",
                phoneNumber: "+86 150 1129 4470",
                region: "北京 移动",
                company: "产品设计组",
                avatarInitials: "林",
                avatarHue: .teal,
                isFavorite: true,
                groupName: "工作"
            ),
            PhoneContact(
                name: "顺丰小哥 · 张师傅",
                phoneNumber: "+86 136 9182 0521",
                region: "广东 深圳 移动",
                company: "顺丰速运",
                avatarInitials: "顺",
                avatarSymbol: "shippingbox.fill",
                avatarHue: .orange,
                isFavorite: false,
                groupName: "工作"
            ),
            PhoneContact(
                name: "招商银行客户经理",
                phoneNumber: "+86 755 8319 8888",
                region: "广东 深圳 固话",
                company: "招商银行深圳分行",
                avatarInitials: "招",
                avatarSymbol: "building.columns.fill",
                avatarHue: .red,
                isFavorite: false,
                groupName: "官方服务号"
            ),
            PhoneContact(
                name: "物业管家",
                phoneNumber: "+86 185 6621 0912",
                region: "广东 深圳 联通",
                company: "滨海花园物业",
                avatarInitials: "物",
                avatarSymbol: "house.fill",
                avatarHue: .green,
                isFavorite: false,
                groupName: "家人"
            ),
            PhoneContact(
                name: "中国联通客服",
                phoneNumber: "10010",
                region: "官方服务号",
                company: "中国联通",
                avatarInitials: "联",
                avatarSymbol: "antenna.radiowaves.left.and.right",
                avatarHue: .red,
                isFavorite: false,
                groupName: "官方服务号"
            )
        ]
    }

    static func callRecords() -> [CallRecord] {
        let now = Date()
        return [
            CallRecord(
                displayName: "顺丰小哥 · 张师傅",
                phoneNumber: "+86 136 9182 0521",
                region: "广东 深圳",
                direction: .incoming,
                date: now.addingTimeInterval(-18 * 60),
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
                displayName: "妈妈",
                phoneNumber: "+86 138 0013 8000",
                region: "广东 深圳",
                direction: .outgoing,
                date: now.addingTimeInterval(-4 * 3600),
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
                displayName: "陈林",
                phoneNumber: "+86 186 8892 3104",
                region: "上海",
                direction: .incoming,
                date: now.addingTimeInterval(-26 * 3600),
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
                displayName: "+86 21 95555",
                phoneNumber: "+86 21 95555",
                region: "上海",
                direction: .incoming,
                date: now.addingTimeInterval(-52 * 3600),
                durationSeconds: 92,
                hasRecording: false,
                hasVoicemail: true,
                avatarInitials: "95",
                avatarHue: .slate
            ),
            CallRecord(
                displayName: "9521 3088",
                phoneNumber: "95213088",
                region: "北京 · 疑似推销",
                direction: .missed,
                date: now.addingTimeInterval(-64 * 3600),
                durationSeconds: 0,
                hasRecording: false,
                isSpam: true,
                avatarInitials: "推",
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
                isPinned: true,
                unreadCount: 1,
                isServiceSender: true,
                messages: [
                    SMSMessage(text: "【招商银行】您尾号 8820 的一卡通账户于今日 14:20 支取人民币 28.00 元（阿里云计算有限公司），余额 12,840.50 元。", date: now.addingTimeInterval(-5 * 3600), isFromMe: false),
                    SMSMessage(text: "【招商银行】验证码 849201，您正在进行跨境快捷支付验证，5 分钟内有效，请勿向他人泄露。", date: now.addingTimeInterval(-4 * 60), isFromMe: false)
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
                senderName: "丰巢智能柜",
                phoneNumber: "106980001234",
                avatarInitials: "丰",
                avatarSymbol: "shippingbox.fill",
                avatarHue: .orange,
                isPinned: false,
                unreadCount: 1,
                isServiceSender: true,
                messages: [
                    SMSMessage(text: "【丰巢】您的顺丰包裹已存入滨海花园东门 3 号柜，取件码 529104，请及时领取。", date: now.addingTimeInterval(-15 * 60), isFromMe: false)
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
            )
        ]
    }
}
