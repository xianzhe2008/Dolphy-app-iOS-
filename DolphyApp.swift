
import SwiftUI
import AVFoundation
import Foundation
import UIKit

@main
struct DolphyApp: App {
    var body: some Scene {
        WindowGroup {
            DolphyHome()
        }
    }
}

struct DolphyHome: View {
    @State private var selected = "首页"
    @State private var torch = false
    @State private var showInfo = false
    @State private var showLanguage = false

    @AppStorage("dolphy.tv.ip") private var tvIP = ""
    @AppStorage("dolphy.tv.token") private var tvToken = ""
    @AppStorage("dolphy.accent") private var accentName = "cyan"
    @State private var tvStatus = "未连接"
    @State private var tvSocket: URLSessionWebSocketTask?

    var blue: Color {
        switch accentName {
        case "violet": return .purple
        case "vert": return .green
        case "orange": return .orange
        case "rose": return .pink
        default: return .cyan
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.025, green: 0.035, blue: 0.07)
                    .ignoresSafeArea()

                VStack(spacing: 15) {
                    header

                    ScrollView {
                        VStack(spacing: 14) {
                            if selected == "首页" {
                                homeScreen
                            } else if selected == "工具" {
                                toolsScreen
                            } else if selected == "BLE" {
                                BLEScannerView { selected = "工具" }
                            } else if selected == "NFC" {
                                NFCToolsView { selected = "工具" }
                            } else if selected == "二维码" {
                                QRToolsView { selected = "工具" }
                            } else if selected == "局域网" {
                                LANToolsView { selected = "工具" }
                            } else if selected == "聊天" {
                                NearbyChatView { selected = "工具" }
                            } else if selected == "投屏" {
                                CastToolsView { selected = "工具" }
                            } else if selected == "IR" {
                                IRToolsView { selected = "工具" }
                            } else if selected == "卡片" {
                                CardDatabaseView { selected = "工具" }
                            } else if selected == "设备" {
                                DeviceToolsView { selected = "工具" }
                            } else if selected == "词表" {
                                WordlistToolsView { selected = "工具" }
                            } else if selected == "语言" {
                                LanguageAttributionView { selected = "工具" }
                            } else if selected == "模块" {
                                ModulesCatalogView { selected = "工具" }
                            } else if selected == "TV" {
                                tvScreen
                            } else {
                                settingsScreen
                            }
                        }
                        .padding()
                        .frame(maxWidth: .infinity)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    bottomBar
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea(.container, edges: .horizontal)
            .preferredColorScheme(.dark)
            .sheet(isPresented: $showInfo) {
                infoScreen
            }
            .sheet(isPresented: $showLanguage) {
                LanguageAttributionSheet()
            }
        }
    }

    var header: some View {
        HStack {
            Image(systemName: "fish.fill")
                .font(.largeTitle)
                .foregroundStyle(blue)

            VStack(alignment: .leading) {
                Text("DOLPHY")
                    .font(.title.bold())
                    .tracking(3)

                Text("随身工具箱 V6.0")
                    .font(.caption2)
                    .foregroundStyle(.gray)
            }

            Spacer()

            Circle()
                .fill(.green)
                .frame(width: 10, height: 10)
        }
        .foregroundStyle(.white)
        .padding()
    }

    var homeScreen: some View {
        Group {
            section("仪表盘")

            card("手电筒", torch ? "已开启" : "闪光灯控制",
                 "flashlight.on.fill") {
                toggleTorch()
            }

            card("振动", "测试触感引擎",
                 "iphone.radiowaves.left.and.right") {
                UINotificationFeedbackGenerator()
                    .notificationOccurred(.success)
            }

            card("BLE 扫描", "附近的蓝牙设备",
                 "antenna.radiowaves.left.and.right") {
                selected = "BLE"
            }

            card("NFC", "读写标签",
                 "wave.3.right") {
                selected = "NFC"
            }

            card("二维码", "生成与扫描",
                 "qrcode") {
                selected = "二维码"
            }

            card("局域网", "发现 Wi-Fi 中的设备",
                 "wifi.router") {
                selected = "局域网"
            }

            card("Dolphy 聊天", "无需联网，附近聊天",
                 "bubble.left.and.bubble.right.fill") {
                selected = "聊天"
            }

            card("投屏与本地服务器", "AirPlay 与本地页面",
                 "airplayvideo") {
                selected = "投屏"
            }

            card("电视遥控", "遥控你的三星电视",
                 "tv.fill") {
                selected = "TV"
            }

            card("NFC 卡片数据库", "90 种卡片家族与 iPhone 可读性",
                 "creditcard.fill") {
                selected = "卡片"
            }

            card("词表工具", "离线导入、掩码生成与导出密码词表",
                 "text.book.closed.fill") {
                selected = "词表"
            }

            card("信息", "关于 Dolphy、语言与开源致谢",
                 "info.circle.fill") {
                showInfo = true
            }
        }
    }

    var toolsScreen: some View {
        Group {
            section("我的工具")

            card("BLE 扫描", "RSSI、服务与 GATT",
                 "antenna.radiowaves.left.and.right") {
                selected = "BLE"
            }

            card("NFC 工具", "读取、写入与历史记录",
                 "wave.3.right") {
                selected = "NFC"
            }

            card("二维码工具", "文本、URL、Wi-Fi 与相机扫描",
                 "qrcode") {
                selected = "二维码"
            }

            card("局域网（LAN）", "设备、服务与端口",
                 "wifi.router") {
                selected = "局域网"
            }

            card("Dolphy 聊天", "无需联网的附近聊天",
                 "bubble.left.and.bubble.right.fill") {
                selected = "聊天"
            }

            card("投屏与本地服务器", "AirPlay、本地页面与二维码",
                 "airplayvideo") {
                selected = "投屏"
            }

            card("红外目录", "红外码、收藏与 .ir 导入",
                 "sensor.tag.radiowaves.forward") {
                selected = "IR"
            }

            card("NFC 卡片数据库", "90 种卡片家族与 iPhone 可读性",
                 "creditcard.fill") {
                selected = "卡片"
            }

            card("词表 / 字典工具", "内置词表、导入 TXT、掩码生成与导出",
                 "text.book.closed.fill") {
                selected = "词表"
            }

            card("语言与开源致谢", "语言支持、Enhanced 来源与 GPL-3.0",
                 "globe") {
                selected = "语言"
            }

            card("设备与实用工具", "电池、指南针、声音、哈希…",
                 "iphone.gen3") {
                selected = "设备"
            }

            card("Dolphy 全部模块", "Android 与 iPhone 对比",
                 "square.grid.2x2.fill") {
                selected = "模块"
            }

            card("手电筒", torch ? "已开启" : "已关闭",
                 "flashlight.on.fill") {
                toggleTorch()
            }

            card("测试振动", "触感反馈",
                 "iphone.gen3.radiowaves.left.and.right") {
                UIImpactFeedbackGenerator(style: .heavy)
                    .impactOccurred()
            }

            card("三星电视遥控", "打开遥控器",
                 "tv.fill") {
                selected = "TV"
            }
        }
    }

    var tvScreen: some View {
        Group {
            section("SAMSUNG 电视")

            VStack(spacing: 15) {
                Image(systemName: "tv.fill")
                    .font(.system(size: 55))
                    .foregroundStyle(.cyan)

                Text("DOLPHY 电视遥控")
                    .font(.title2.bold())
                    .foregroundStyle(.white)

                Text("输入电视的 IP 地址。")
                    .font(.caption)
                    .foregroundStyle(.gray)

                TextField("示例：192.168.1.25", text: $tvIP)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding()
                    .background(.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                Button {
                    connectTV()
                } label: {
                    Label("连接电视", systemImage: "wifi")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.cyan)
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                Text(tvStatus)
                    .font(.caption)
                    .foregroundStyle(.cyan)

                Divider()
                    .overlay(.white.opacity(0.2))

                Text("遥控器")
                    .font(.caption.bold())
                    .tracking(2)
                    .foregroundStyle(.cyan)

                Button {
                    sendTVKey("KEY_POWER")
                } label: {
                    Label("电源", systemImage: "power")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.red.opacity(0.8))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }

                HStack {
                    remoteButton("KEY_VOLDOWN", "minus")
                    remoteButton("KEY_MUTE", "speaker.slash.fill")
                    remoteButton("KEY_VOLUP", "plus")
                }

                remoteButton("KEY_HOME", "house.fill", title: "电视主页")

                VStack(spacing: 8) {
                    remoteButton("KEY_UP", "chevron.up")

                    HStack {
                        remoteButton("KEY_LEFT", "chevron.left")

                        remoteButton("KEY_ENTER", "checkmark",
                                     title: "好")

                        remoteButton("KEY_RIGHT", "chevron.right")
                    }

                    remoteButton("KEY_DOWN", "chevron.down")
                }

                remoteButton("KEY_RETURN", "arrow.uturn.backward",
                             title: "返回")

                HStack {
                    remoteButton("KEY_CHDOWN", "chevron.down.2", title: "频道 −")
                    remoteButton("KEY_CHUP", "chevron.up.2", title: "频道 +")
                }

                HStack {
                    remoteButton("KEY_SOURCE", "rectangle.on.rectangle", title: "信号源")
                    remoteButton("KEY_MENU", "list.bullet", title: "菜单")
                    remoteButton("KEY_GUIDE", "calendar", title: "节目指南")
                }

                HStack {
                    remoteButton("KEY_PLAY", "play.fill", title: "播放")
                    remoteButton("KEY_PAUSE", "pause.fill", title: "暂停")
                    remoteButton("KEY_STOP", "stop.fill", title: "停止")
                }

                Button {
                    disconnectTV()
                } label: {
                    Label("断开电视", systemImage: "wifi.slash")
                        .font(.caption.bold())
                        .foregroundStyle(.red)
                }
            }
            .padding()
            .background(.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 20))
        }
    }

    var settingsScreen: some View {
        Group {
            section("设置")

            Text("Dolphy V6.0")
                .foregroundStyle(.white)

            Text("项目作者：Roby 🐬")
                .foregroundStyle(.gray)

            Text("自适应全屏：BLE、NFC、二维码、局域网、聊天、投屏、红外、卡片数据库、词表工具、设备工具与三星电视遥控。本版为简体中文界面，并内置来自 Dolphy Enhanced 3.9 的卡片库与词表工具。")
                .font(.caption)
                .foregroundStyle(.gray)
                .multilineTextAlignment(.center)

            Text("强调色")
                .font(.caption.bold())
                .foregroundStyle(blue)

            Picker("颜色", selection: $accentName) {
                Text("青色").tag("cyan")
                Text("紫色").tag("violet")
                Text("绿色").tag("vert")
                Text("橙色").tag("orange")
                Text("玫红").tag("rose")
            }
            .pickerStyle(.segmented)

            card("词表 / 字典工具", "内置词表、导入 TXT、掩码生成与导出",
                 "text.book.closed.fill") {
                selected = "词表"
            }

            card("语言与开源致谢", "语言支持、Enhanced 来源与 GPL-3.0",
                 "globe") {
                selected = "语言"
            }

            card("Dolphy 全部模块", "Android 与 iPhone 功能对照",
                 "square.grid.2x2.fill") {
                selected = "模块"
            }

            Button("信息") {
                showInfo = true
            }
            .buttonStyle(.borderedProminent)
        }
    }

    var bottomBar: some View {
        HStack {
            tab("首页", "house.fill")
            tab("工具", "wrench.and.screwdriver.fill")
            tab("TV", "tv.fill")
            tab("设置", "gearshape.fill")
        }
        .padding(.vertical, 12)
        .background(.white.opacity(0.06))
    }

    var infoScreen: some View {
        VStack(spacing: 20) {
            Image(systemName: "fish.fill")
                .font(.system(size: 60))
                .foregroundStyle(.cyan)

            Text("DOLPHY V6.0")
                .font(.largeTitle.bold())

            Text("作者：Roby 🐬")
            Text("Pocket Tool iOS")
            Text("本版基于 Dolphy Enhanced 3.9（GPL-3.0）补充了中文界面、卡片数据库与词表工具。")
                .font(.caption)
                .foregroundStyle(.gray)
                .multilineTextAlignment(.center)

            HStack(spacing: 12) {
                Button("语言与开源致谢") {
                    showInfo = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        showLanguage = true
                    }
                }
                .buttonStyle(.bordered)

                Button("关闭") {
                    showInfo = false
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
    }

    func section(_ title: String) -> some View {
        Text(title)
            .font(.caption.bold())
            .tracking(2)
            .foregroundStyle(blue)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    func card(
        _ title: String,
        _ subtitle: String,
        _ symbol: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 15) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(blue)
                    .frame(width: 35)

                VStack(alignment: .leading) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.white)

                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.gray)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .foregroundStyle(blue)
            }
            .padding()
            .background(.white.opacity(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    func tab(_ name: String, _ symbol: String) -> some View {
        Button {
            selected = name
        } label: {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                Text(name).font(.caption2)
            }
            .foregroundStyle(selected == name ? .cyan : .gray)
            .frame(maxWidth: .infinity)
        }
    }

    func remoteButton(
        _ key: String,
        _ symbol: String,
        title: String? = nil
    ) -> some View {
        Button {
            sendTVKey(key)
        } label: {
            HStack {
                Image(systemName: symbol)
                if let title = title {
                    Text(title)
                }
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(13)
            .background(.white.opacity(0.09))
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    func toggleTorch() {
        guard let device = AVCaptureDevice.default(for: .video),
              device.hasTorch else {
            return
        }

        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }

            if torch {
                device.torchMode = .off
            } else {
                try device.setTorchModeOn(level: 1)
            }

            torch.toggle()
        } catch {
            print("手电筒出错：\(error)")
        }
    }

    func connectTV() {
        let address = tvIP.trimmingCharacters(in: .whitespaces)

        guard !address.isEmpty else {
            tvStatus = "输入电视的 IP 地址。"
            return
        }
        tvIP = address

        var components = URLComponents()
        components.scheme = "ws"
        components.host = address
        components.port = 8001
        components.path = "/api/v2/channels/samsung.remote.control"

        let appName = Data("Dolphy".utf8).base64EncodedString()
        var queryItems = [URLQueryItem(name: "name", value: appName)]
        if !tvToken.isEmpty {
            // Token renvoyé par la TV lors d'une connexion précédente acceptée :
            // il évite de redemander l'autorisation à chaque fois.
            queryItems.append(URLQueryItem(name: "token", value: tvToken))
        }
        components.queryItems = queryItems

        guard let url = components.url else {
            tvStatus = "IP 地址无效。"
            return
        }

        tvSocket?.cancel(with: .goingAway, reason: nil)

        let task = URLSession.shared.webSocketTask(with: url)
        tvSocket = task
        task.resume()

        tvStatus = "已请求连接。如果电视上弹出提示，请选择接受。"
        receiveTVLoop(task)
    }

    func disconnectTV() {
        tvSocket?.cancel(with: .goingAway, reason: nil)
        tvSocket = nil
        tvStatus = "电视已断开。"
    }

    /// Écoute les réponses de la TV pour confirmer la connexion et
    /// récupérer le token d'autorisation Samsung.
    func receiveTVLoop(_ task: URLSessionWebSocketTask) {
        task.receive { result in
            switch result {
            case .success(let message):
                if case .string(let text) = message,
                   let data = text.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    let event = json["event"] as? String ?? ""
                    DispatchQueue.main.async {
                        if event == "ms.channel.connect" {
                            if let payload = json["data"] as? [String: Any],
                               let token = payload["token"] as? String,
                               !token.isEmpty {
                                tvToken = token
                            }
                            tvStatus = "电视已连接 ✅ 现在可以使用遥控器了。"
                        } else if event == "ms.channel.unauthorized" {
                            tvStatus = "电视拒绝了连接。请在电视屏幕上接受 Dolphy 后重试。"
                        } else if event == "ms.error" {
                            tvStatus = "电视返回错误，请检查 IP 地址后重试。"
                        }
                    }
                }
                // Continue d'écouter tant que cette connexion est la connexion active.
                if tvSocket === task {
                    receiveTVLoop(task)
                }
            case .failure(let error):
                DispatchQueue.main.async {
                    if tvSocket === task {
                        tvStatus = "电视连接中断：\(error.localizedDescription)"
                        tvSocket = nil
                    }
                }
            }
        }
    }

    func sendTVKey(_ key: String) {
        guard let socket = tvSocket else {
            tvStatus = "请先连接电视。"
            return
        }

        let message: [String: Any] = [
            "method": "ms.remote.control",
            "params": [
                "Cmd": "Click",
                "DataOfCmd": key,
                "选项": "false",
                "TypeOfRemote": "SendRemoteKey"
            ]
        ]

        do {
            let data = try JSONSerialization.data(withJSONObject: message)

            guard let json = String(data: data, encoding: .utf8) else {
                tvStatus = "初始化出错。"
                return
            }

            Task {
                do {
                    try await socket.send(.string(json))
                    await MainActor.run {
                        tvStatus = "已发送按键：\(key)"
                    }
                } catch {
                    await MainActor.run {
                        tvStatus = "发送出错，请检查连接。"
                    }
                }
            }
        } catch {
            tvStatus = "指令出错。"
        }
    }
}
 