import SwiftUI
import MultipeerConnectivity
import Network
import AVKit
import UIKit

// MARK: - Dolphy Chat (à proximité, sans internet)

struct ChatMessage: Identifiable {
    let id = UUID()
    var sender: String
    var text: String
    var isMine: Bool
    var date = Date()
}

final class NearbyChatManager: NSObject, ObservableObject, MCSessionDelegate, MCNearbyServiceAdvertiserDelegate, MCNearbyServiceBrowserDelegate {
    @Published var messages: [ChatMessage] = []
    @Published var peers: [String] = []
    @Published var status = "聊天已停止。"
    @Published var isRunning = false

    private let serviceType = "dolphy-chat"
    private var peerID: MCPeerID!
    private var session: MCSession!
    private var advertiser: MCNearbyServiceAdvertiser!
    private var browser: MCNearbyServiceBrowser!
    private var displayName = "Roby"

    func start(name: String) {
        stop()
        displayName = name.trimmingCharacters(in: .whitespaces).isEmpty ? "Roby" : name
        peerID = MCPeerID(displayName: displayName)
        session = MCSession(peer: peerID, securityIdentity: nil, encryptionPreference: .required)
        session.delegate = self

        advertiser = MCNearbyServiceAdvertiser(peer: peerID, discoveryInfo: nil, serviceType: serviceType)
        advertiser.delegate = self
        advertiser.startAdvertisingPeer()

        browser = MCNearbyServiceBrowser(peer: peerID, serviceType: serviceType)
        browser.delegate = self
        browser.startBrowsingForPeers()

        isRunning = true
        status = "以「\(displayName)」的名称出现，正在搜索附近的其他 Dolphy…"
    }

    func stop() {
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()
        advertiser = nil
        browser = nil
        session = nil
        peers.removeAll()
        isRunning = false
        status = "聊天已停止。"
    }

    func send(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        messages.append(ChatMessage(sender: displayName, text: trimmed, isMine: true))
        guard let session, !session.connectedPeers.isEmpty else {
            status = "消息暂存本机：当前没有已连接的设备。"
            return
        }
        do {
            try session.send(Data(trimmed.utf8), toPeers: session.connectedPeers, with: .reliable)
            status = "消息已发送给 \(session.connectedPeers.count) 台设备。"
        } catch {
            status = "发送失败：\(error.localizedDescription)"
        }
    }

    // MARK: MCSessionDelegate

    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            self.peers = session.connectedPeers.map { $0.displayName }
            switch state {
            case .connected:
                self.status = "已连接到 \(peerID.displayName) ✅"
            case .connecting:
                self.status = "正在连接 \(peerID.displayName)…"
            case .notConnected:
                self.status = "\(peerID.displayName) 已断开连接。"
            @unknown default:
                break
            }
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        let text = String(data: data, encoding: .utf8) ?? "（无法读取的消息）"
        DispatchQueue.main.async {
            self.messages.append(ChatMessage(sender: peerID.displayName, text: text, isMine: false))
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}

    // MARK: Advertiser / Browser

    func advertiser(
        _ advertiser: MCNearbyServiceAdvertiser,
        didReceiveInvitationFromPeer peerID: MCPeerID,
        withContext context: Data?,
        invitationHandler: @escaping (Bool, MCSession?) -> Void
    ) {
        // Dolphy Chat accepte les invitations des autres Dolphy à proximité.
        invitationHandler(true, session)
    }

    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        DispatchQueue.main.async {
            self.status = "发现附近的 Dolphy：\(peerID.displayName)，正在连接…"
        }
        browser.invitePeer(peerID, to: session, withContext: nil, timeout: 15)
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {}
}

struct NearbyChatView: View {
    var onBack: () -> Void
    @StateObject private var manager = NearbyChatManager()
    @AppStorage("dolphy.chat.name") private var name = "Roby"
    @State private var draft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            backButton(onBack)
            toolTitle("附近聊天")

            Text("与另一台打开 Dolphy 的 iPhone 聊天，无需联网或账号。两台手机需要靠近彼此，并开启 Wi-Fi 和蓝牙。")
                .font(.caption)
                .foregroundStyle(.gray)

            TextField("聊天中的昵称", text: $name)
                .textInputAutocapitalization(.words)
                .padding()
                .background(.white.opacity(0.08))
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .disabled(manager.isRunning)

            Button {
                if manager.isRunning {
                    manager.stop()
                } else {
                    manager.start(name: name)
                }
            } label: {
                Label(
                    manager.isRunning ? "停止聊天" : "开始附近聊天",
                    systemImage: manager.isRunning ? "stop.fill" : "bubble.left.and.bubble.right.fill"
                )
                .frame(maxWidth: .infinity)
                .padding()
                .background(.cyan)
                .foregroundStyle(.black)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            Text(manager.status)
                .font(.caption)
                .foregroundStyle(.gray)

            if !manager.peers.isEmpty {
                Text("已连接：\(manager.peers.joined(separator: ", "))")
                    .font(.caption.bold())
                    .foregroundStyle(.green)
            }

            ForEach(manager.messages) { message in
                VStack(alignment: message.isMine ? .trailing : .leading, spacing: 3) {
                    Text(message.sender)
                        .font(.caption2.bold())
                        .foregroundStyle(.cyan)
                    Text(message.text)
                        .font(.body)
                        .foregroundStyle(.white)
                        .padding(10)
                        .background(message.isMine ? Color.cyan.opacity(0.35) : Color.white.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .frame(maxWidth: .infinity, alignment: message.isMine ? .trailing : .leading)
            }

            HStack(spacing: 10) {
                TextField("消息…", text: $draft)
                    .padding()
                    .background(.white.opacity(0.08))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                Button {
                    manager.send(draft)
                    draft = ""
                } label: {
                    Image(systemName: "paperplane.fill")
                        .padding()
                        .background(.cyan)
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
        .onDisappear {
            manager.stop()
        }
    }
}

// MARK: - Cast + serveur local

struct AirPlayRoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.tintColor = .cyan
        view.activeTintColor = .cyan
        view.prioritizesVideoDevices = true
        return view
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

final class LocalPageServer: ObservableObject {
    @Published var isRunning = false
    @Published var status = "服务器已停止。"
    @Published var pageText = "来自 Dolphy 的问候 🐬"

    private var listener: NWListener?
    let port: UInt16 = 8080

    func start() {
        stop()
        do {
            let parameters = NWParameters.tcp
            parameters.allowLocalEndpointReuse = true
            let newListener = try NWListener(using: parameters, on: NWEndpoint.Port(rawValue: port)!)
            newListener.newConnectionHandler = { [weak self] connection in
                self?.handle(connection)
            }
            newListener.stateUpdateHandler = { [weak self] state in
                DispatchQueue.main.async {
                    switch state {
                    case .ready:
                        self?.isRunning = true
                        self?.status = "本地服务器已启动，端口 \(self?.port ?? 8080)。"
                    case .failed(let error):
                        self?.isRunning = false
                        self?.status = "服务器启动失败：\(error.localizedDescription)"
                    case .cancelled:
                        self?.isRunning = false
                    default:
                        break
                    }
                }
            }
            listener = newListener
            newListener.start(queue: .global(qos: .userInitiated))
        } catch {
            status = "服务器启动失败：\(error.localizedDescription)"
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        isRunning = false
        status = "服务器已停止。"
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: .global(qos: .userInitiated))
        connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] _, _, _, _ in
            let text = self?.pageText ?? "Dolphy"
            let escaped = text
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
            let html = """
            <!DOCTYPE html>
            <html lang="zh-Hans"><head><meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <title>Dolphy</title></head>
            <body style="font-family:-apple-system,sans-serif;background:#06101f;color:#fff;text-align:center;padding:40px">
            <h1>🐬 Dolphy</h1><p style="font-size:22px">\(escaped)</p>
            <p style="color:#8ab">此页面由 Roby 的 iPhone 在局域网中提供。</p>
            </body></html>
            """
            let response = "HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(html.utf8.count)\r\nConnection: close\r\n\r\n" + html
            connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in
                connection.cancel()
            })
        }
    }
}

struct CastToolsView: View {
    var onBack: () -> Void
    @StateObject private var server = LocalPageServer()
    @StateObject private var lan = LANManager()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            backButton(onBack)
            toolTitle("投屏、AIRPLAY 与本地服务器")

            VStack(alignment: .leading, spacing: 10) {
                Text("AIRPLAY")
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)
                Text("选择一台电视或 AirPlay 音箱，把兼容 App 的声音和视频投送到它上面。")
                    .font(.caption)
                    .foregroundStyle(.gray)
                HStack {
                    AirPlayRoutePicker()
                        .frame(width: 52, height: 52)
                    Text("点按 AirPlay 图标选择设备。")
                        .font(.caption)
                        .foregroundStyle(.white)
                    Spacer()
                }
            }
            .padding()
            .background(.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 16))

            VStack(alignment: .leading, spacing: 10) {
                Text("本地页面（浏览器 / 电视）")
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)
                Text("Dolphy 会从你的 iPhone 提供一个小网页。请在同一 Wi-Fi 下的其他设备（例如电视）的浏览器里打开下面的地址。")
                    .font(.caption)
                    .foregroundStyle(.gray)
                TextField("页面上显示的文本", text: $server.pageText)
                    .padding()
                    .background(.white.opacity(0.08))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                Button {
                    if server.isRunning {
                        server.stop()
                    } else {
                        server.start()
                    }
                } label: {
                    Label(
                        server.isRunning ? "停止服务器" : "启动本地服务器",
                        systemImage: server.isRunning ? "stop.fill" : "play.fill"
                    )
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.cyan)
                    .foregroundStyle(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                Text(server.status)
                    .font(.caption)
                    .foregroundStyle(.gray)
                if server.isRunning, let ip = lan.localIP {
                    let url = "http://\(ip):\(server.port)"
                    HStack {
                        Text(url)
                            .font(.caption.monospaced())
                            .foregroundStyle(.cyan)
                            .textSelection(.enabled)
                        Spacer()
                        Button {
                            UIPasteboard.general.string = url
                        } label: {
                            Label("复制", systemImage: "doc.on.doc")
                                .font(.caption.bold())
                        }
                        .foregroundStyle(.cyan)
                    }
                    if let qr = QRGenerator.image(from: url) {
                        Image(uiImage: qr)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: 180, maxHeight: 180)
                            .padding()
                            .background(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding()
            .background(.white.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 16))

            Text("说明：Android 版完整的 DLNA/Chromecast 视频投屏依赖 iOS 限制的协议。在 iPhone 上，AirPlay、本页服务器和电视遥控是可靠的方式。")
                .font(.caption2)
                .foregroundStyle(.gray)
        }
        .onDisappear {
            server.stop()
        }
    }
}
