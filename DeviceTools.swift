import SwiftUI
import UIKit
import CoreLocation
import CryptoKit
import AVFoundation

// MARK: - Boussole

final class CompassManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var heading: Double?
    @Published var status = "指南针已停止。"
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
    }

    func start() {
        guard CLLocationManager.headingAvailable() else {
            status = "此设备没有可用的指南针。"
            return
        }
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingHeading()
        status = "指南针已启动。请让 iPhone 远离磁铁和金属。"
    }

    func stop() {
        manager.stopUpdatingHeading()
        status = "指南针已停止。"
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let value = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        DispatchQueue.main.async {
            self.heading = value
        }
    }

    var cardinal: String {
        guard let heading else { return "—" }
        let directions = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
        let index = Int((heading + 22.5) / 45) % 8
        return directions[index]
    }
}

// MARK: - Générateur de tonalité

final class ToneGenerator: ObservableObject {
    @Published var isPlaying = false
    private var engine: AVAudioEngine?
    private var player: AVAudioPlayerNode?

    func play(frequency: Double) {
        stop()
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        engine.attach(player)
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
        engine.connect(player, to: engine.mainMixerNode, format: format)

        let sampleRate = 44_100.0
        let frameCount = AVAudioFrameCount(sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else {
            return
        }
        buffer.frameLength = frameCount
        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / sampleRate
            channel[frame] = Float(sin(2 * Double.pi * frequency * time) * 0.25)
        }

        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            try engine.start()
            player.scheduleBuffer(buffer, at: nil, options: .loops)
            player.play()
            self.engine = engine
            self.player = player
            isPlaying = true
        } catch {
            isPlaying = false
        }
    }

    func stop() {
        player?.stop()
        engine?.stop()
        player = nil
        engine = nil
        isPlaying = false
    }
}

// MARK: - Écran appareil et utilitaires

struct DeviceToolsView: View {
    var onBack: () -> Void
    @StateObject private var compass = CompassManager()
    @StateObject private var tone = ToneGenerator()
    @State private var brightness = Double(UIScreen.main.brightness)
    @State private var frequency = 440.0
    @State private var textInput = ""
    @State private var textOutput = ""
    @State private var refreshTick = 0

    private var batteryText: String {
        _ = refreshTick
        UIDevice.current.isBatteryMonitoringEnabled = true
        let level = UIDevice.current.batteryLevel
        let percent = level >= 0 ? "\(Int(level * 100)) %" : "未知"
        let state: String
        switch UIDevice.current.batteryState {
        case .charging: state = "充电中"
        case .full: state = "已充满"
        case .unplugged: state = "使用电池"
        default: state = "状态未知"
        }
        return "\(percent) — \(state)"
    }

    private var storageText: String {
        _ = refreshTick
        let attributes = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
        let total = (attributes?[.systemSize] as? NSNumber)?.int64Value ?? 0
        let free = (attributes?[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return "可用 \(formatter.string(fromByteCount: free))，共 \(formatter.string(fromByteCount: total))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            backButton(onBack)
            toolTitle("设备与实用工具")

            infoCard("iPhone", "\(UIDevice.current.model) • \(UIDevice.current.systemName) \(UIDevice.current.systemVersion)")
            infoCard("屏幕", "\(Int(UIScreen.main.bounds.width)) × \(Int(UIScreen.main.bounds.height)) 点 • 倍率 ×\(Int(UIScreen.main.scale)) • \(Int(UIScreen.main.nativeBounds.width)) × \(Int(UIScreen.main.nativeBounds.height)) 像素")
            infoCard("电池", batteryText)
            infoCard("存储", storageText)

            Button {
                refreshTick += 1
            } label: {
                Label("刷新信息", systemImage: "arrow.clockwise")
                    .font(.caption.bold())
            }
            .foregroundStyle(.cyan)

            VStack(alignment: .leading, spacing: 10) {
                Text("屏幕亮度")
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)
                Slider(value: $brightness, in: 0.05...1) { _ in
                    UIScreen.main.brightness = CGFloat(brightness)
                }
                Text("\(Int(brightness * 100)) %")
                    .font(.caption)
                    .foregroundStyle(.gray)
            }
            .padding()
            .background(.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 16))

            VStack(alignment: .leading, spacing: 10) {
                Text("指南针")
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)
                if let heading = compass.heading {
                    Text("\(Int(heading))° \(compass.cardinal)")
                        .font(.largeTitle.bold())
                        .foregroundStyle(.white)
                }
                Text(compass.status)
                    .font(.caption)
                    .foregroundStyle(.gray)
                Button {
                    if compass.heading == nil {
                        compass.start()
                    } else {
                        compass.stop()
                        compass.heading = nil
                    }
                } label: {
                    Label(compass.heading == nil ? "启动指南针" : "停止指南针", systemImage: "safari")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.white.opacity(0.12))
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding()
            .background(.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 16))

            VStack(alignment: .leading, spacing: 10) {
                Text("声音发生器")
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)
                Text("频率：\(Int(frequency)) Hz")
                    .font(.caption)
                    .foregroundStyle(.white)
                Slider(value: $frequency, in: 50...4000, step: 10)
                Button {
                    if tone.isPlaying {
                        tone.stop()
                    } else {
                        tone.play(frequency: frequency)
                    }
                } label: {
                    Label(tone.isPlaying ? "停止发声" : "播放音调", systemImage: tone.isPlaying ? "stop.fill" : "waveform")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.cyan)
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding()
            .background(.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 16))

            VStack(alignment: .leading, spacing: 10) {
                Text("文本、哈希与密码")
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)
                TextField("待处理文本", text: $textInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding()
                    .background(.white.opacity(0.08))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                HStack(spacing: 8) {
                    smallButton("SHA-256") {
                        let digest = SHA256.hash(data: Data(textInput.utf8))
                        textOutput = digest.map { String(format: "%02x", $0) }.joined()
                    }
                    smallButton("Base64 编码") {
                        textOutput = Data(textInput.utf8).base64EncodedString()
                    }
                    smallButton("Base64 解码") {
                        if let data = Data(base64Encoded: textInput),
                           let decoded = String(data: data, encoding: .utf8) {
                            textOutput = decoded
                        } else {
                            textOutput = "无效的 Base64。"
                        }
                    }
                }
                HStack(spacing: 8) {
                    smallButton("UUID") {
                        textOutput = UUID().uuidString
                    }
                    smallButton("密码") {
                        textOutput = Self.generatePassword()
                    }
                    smallButton("复制") {
                        UIPasteboard.general.string = textOutput
                    }
                }

                if !textOutput.isEmpty {
                    Text(textOutput)
                        .font(.caption.monospaced())
                        .foregroundStyle(.cyan)
                        .textSelection(.enabled)
                }
            }
            .padding()
            .background(.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .onDisappear {
            compass.stop()
            tone.stop()
        }
    }

    private func infoCard(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(.caption.bold())
                .foregroundStyle(.cyan)
            Text(value)
                .font(.caption)
                .foregroundStyle(.white)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func smallButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(.white.opacity(0.12))
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    static func generatePassword(length: Int = 16) -> String {
        let characters = Array("abcdefghjkmnpqrstuvwxyzABCDEFGHJKMNPQRSTUVWXYZ23456789!@#$%&*")
        return String((0..<length).compactMap { _ in characters.randomElement() })
    }
}

// MARK: - Catalogue des modules Dolphy

struct ModuleInfo: Identifiable {
    var id: String { name }
    var name: String
    var android: String
    var ios: String
    var available: Bool
}

struct ModulesCatalogView: View {
    var onBack: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            backButton(onBack)
            toolTitle("DOLPHY 全部模块")

            Text("Dolphy Android 与本 iPhone 版本逐模块对照。")
                .font(.caption)
                .foregroundStyle(.gray)

            ForEach(Self.modules) { module in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Image(systemName: module.available ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(module.available ? .green : .orange)
                        Text(module.name)
                            .font(.headline)
                            .foregroundStyle(.white)
                    }
                    Text("Android：\(module.android)")
                        .font(.caption)
                        .foregroundStyle(.gray)
                    Text("iPhone：\(module.ios)")
                        .font(.caption)
                        .foregroundStyle(.white)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    static let modules: [ModuleInfo] = [
        ModuleInfo(name: "BLE / NRF 扫描", android: "扫描、RSSI、服务、GATT", ios: "Dolphy 中可用 ✅", available: true),
        ModuleInfo(name: "NFC 读写", android: "读取、写入、历史记录", ios: "NDEF disponible ✅", available: true),
        ModuleInfo(name: "二维码", android: "生成与扫描", ios: "可用，支持 Wi-Fi 二维码 ✅", available: true),
        ModuleInfo(name: "局域网", android: "局域网扫描、诊断、打印机", ios: "Bonjour 发现 + 端口测试 ✅", available: true),
        ModuleInfo(name: "电视遥控", android: "红外与网络", ios: "Samsung TV Wi-Fi 遥控 ✅", available: true),
        ModuleInfo(name: "附近聊天", android: "无需联网的 BLE 聊天", ios: "无需联网的 Multipeer 聊天 ✅", available: true),
        ModuleInfo(name: "投屏 / 本地页面", android: "Chromecast、DLNA、本地服务器", ios: "AirPlay + 本地服务器 ✅（DLNA 功能有限）", available: true),
        ModuleInfo(name: "红外目录", android: "Flipper-IRDB 数据库 + 发射", ios: "目录 + 导入 .ir ✅，无法发射（没有红外发射器）", available: false),
        ModuleInfo(name: "卡片数据库", android: "NFC/RFID 参考", ios: "可用 ✅", available: true),
        ModuleInfo(name: "设备工具", android: "主题、小组件、伴侣应用", ios: "电池、屏幕、指南针、声音、哈希、密码 ✅", available: true),
        ModuleInfo(name: "BLE 广播 / 垃圾广播", android: "Apple、Samsung 等广播载荷", ios: "受 iOS 限制，未包含 ❌", available: false),
        ModuleInfo(name: "键盘 / 鼠标 HID", android: "蓝牙 HID + 脚本", ios: "不向 iOS App 开放 ❌", available: false),
        ModuleInfo(name: "NFC 模拟 / 克隆", android: "HCE Type 4", ios: "iOS 不提供 ❌", available: false),
        ModuleInfo(name: "RFID 125 kHz", android: "取决于硬件是否支持读取", ios: "iPhone 没有 125 kHz 读卡器 ❌", available: false),
        ModuleInfo(name: "Python / DEX 插件", android: "可安装插件", ios: "不允许运行任意代码，仅内置 Swift 模块 ❌", available: false),
        ModuleInfo(name: "干扰器与攻击功能", android: "IR/BLE/Wi-Fi 干扰", ios: "未包含：属于干扰行为且受 iOS 限制 ❌", available: false)
    ]
}
