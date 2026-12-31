import SwiftUI

struct EnhancedLanguage: Identifiable {
    let id: String
    let name: String
    let native: String
    let note: String
}

struct LanguageAttributionView: View {
    var onBack: (() -> Void)? = nil

    private let languages: [EnhancedLanguage] = [
        .init(id: "zh", name: "简体中文", native: "简体中文", note: "本移植版默认且完整支持"),
        .init(id: "en", name: "英语", native: "English", note: "Enhanced 原有语言，本移植版未提供切换"),
        .init(id: "fr", name: "法语", native: "Français", note: "原 iOS 移植版与 Enhanced 支持，本版界面已汉化"),
        .init(id: "ar", name: "阿拉伯语", native: "العربية", note: "未迁移"),
        .init(id: "de", name: "德语", native: "Deutsch", note: "未迁移"),
        .init(id: "es", name: "西班牙语", native: "Español", note: "未迁移"),
        .init(id: "hi", name: "印地语", native: "हिन्दी", note: "未迁移"),
        .init(id: "id", name: "印度尼西亚语", native: "Bahasa Indonesia", note: "未迁移"),
        .init(id: "it", name: "意大利语", native: "Italiano", note: "未迁移"),
        .init(id: "ja", name: "日语", native: "日本語", note: "未迁移"),
        .init(id: "ko", name: "韩语", native: "한국어", note: "未迁移"),
        .init(id: "pl", name: "波兰语", native: "Polski", note: "未迁移"),
        .init(id: "pt", name: "葡萄牙语", native: "Português", note: "未迁移"),
        .init(id: "ru", name: "俄语", native: "Русский", note: "未迁移"),
        .init(id: "tr", name: "土耳其语", native: "Türkçe", note: "未迁移"),
        .init(id: "uk", name: "乌克兰语", native: "Українська", note: "未迁移")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let onBack = onBack {
                backButton(onBack)
                toolTitle("语言与开源致谢")
            }

            section("语言支持")

            Text("本移植版界面与新增功能全部使用简体中文。下面是 Dolphy Enhanced 3.9 原版的 16 种界面语言清单及当前状态。")
                .font(.caption)
                .foregroundStyle(.gray)

            ForEach(languages) { lang in
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lang.name)
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                        if lang.native != lang.name {
                            Text(lang.native)
                                .font(.caption2)
                                .foregroundStyle(.gray)
                        }
                    }
                    Spacer()
                    Text(lang.note)
                        .font(.caption2)
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(lang.id == "zh" ? Color.green : Color.gray)
                        .frame(maxWidth: 170, alignment: .trailing)
                }
                .padding(.vertical, 6)
                Divider().overlay(.white.opacity(0.1))
            }

            Text("仍为英文或原文的部分：ATQA、SAK、AID、ISO 14443、NTAG213 等技术标识与协议名；SF Symbol 图标名称（仅内部使用，不显示给用户）；NFC 标签内容（由标签本身决定）；IP 地址、SSID、红外码等用户输入或设备返回的数据。")
                .font(.caption2)
                .foregroundStyle(.gray)

            section("开源致谢与许可证")

            Text("卡片数据库与词表功能移植自 cameleonnbss/dolphy-enhanced（Dolphy Enhanced v3.9），该项目以 GNU General Public License v3.0 发布。本移植版同样以 GPL-3.0 发布，相关数据文件（cards.json、common.txt、router_defaults.txt）来自其 assets，并已翻译/补充中文说明。")
                .font(.caption)
                .foregroundStyle(.white)

            Text("原始 iOS 移植版：robz1234-dev/Dolphy-app-iOS-（作者 Roby）。本仓库是其 fork，仅新增中文界面、Enhanced 卡片库与词表工具，未改动原仓库。")
                .font(.caption)
                .foregroundStyle(.gray)

            Text("GPL-3.0 全文随应用资源一并打包（LICENSE-GPL-3.0.txt），源码见本 fork 仓库。")
                .font(.caption2)
                .foregroundStyle(.gray)
        }
    }

    private func section(_ text: String) -> some View {
        Text(text)
            .font(.caption.bold())
            .tracking(2)
            .foregroundStyle(.cyan)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct LanguageAttributionSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                LanguageAttributionView()
                    .padding()
            }
            .background(Color(red: 0.025, green: 0.035, blue: 0.07).ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
