import SwiftUI
import CoreNFC

// MARK: - Modèle

struct NFCRecordItem: Identifiable {
    let id = UUID()
    var title: String
    var detail: String
}

// MARK: - Gestionnaire NFC

final class NFCManager: NSObject, ObservableObject, NFCNDEFReaderSessionDelegate {
    @Published var status = "就绪。请将 NFC 标签靠近 iPhone。"
    @Published var records: [NFCRecordItem] = []
    @Published var history: [String] = []

    var isAvailable: Bool { NFCNDEFReaderSession.readingAvailable }

    private var session: NFCNDEFReaderSession?
    private var pendingWriteMessage: NFCNDEFMessage?
    private var suppressInvalidationStatus = false
    private let historyKey = "dolphy.nfc.history"

    override init() {
        super.init()
        history = UserDefaults.standard.stringArray(forKey: historyKey) ?? []
    }

    func scan() {
        guard isAvailable else {
            status = "此 iPhone 或当前 App 签名下无法使用 NFC。"
            return
        }
        pendingWriteMessage = nil
        startSession(alert: "将 NFC 标签靠近 iPhone 顶部。")
    }

    func write(text: String, isURL: Bool) {
        guard isAvailable else {
            status = "此 iPhone 或当前 App 签名下无法使用 NFC。"
            return
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            status = "请先填写要写入标签的文本或网址。"
            return
        }

        let payload: NFCNDEFPayload?
        if isURL {
            let urlString = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
            if let url = URL(string: urlString) {
                payload = NFCNDEFPayload.wellKnownTypeURIPayload(url: url)
            } else {
                payload = nil
            }
        } else {
            payload = NFCNDEFPayload.wellKnownTypeTextPayload(
                string: trimmed,
                locale: Locale(identifier: "zh_CN")
            )
        }

        guard let payload else {
            status = "内容对 NFC 标签无效。"
            return
        }
        pendingWriteMessage = NFCNDEFMessage(records: [payload])
        startSession(alert: "将待写入的 NFC 标签靠近 iPhone 顶部。")
    }

    func clearHistory() {
        history.removeAll()
        UserDefaults.standard.removeObject(forKey: historyKey)
    }

    private func startSession(alert: String) {
        let newSession = NFCNDEFReaderSession(
            delegate: self,
            queue: .main,
            invalidateAfterFirstRead: false
        )
        newSession.alertMessage = alert
        session = newSession
        status = "正在打开 NFC 会话…"
        newSession.begin()
    }

    private func addHistory(_ summary: String) {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        history.insert("\(formatter.string(from: Date())) — \(summary)", at: 0)
        history = Array(history.prefix(50))
        UserDefaults.standard.set(history, forKey: historyKey)
    }

    private func describe(message: NFCNDEFMessage) -> [NFCRecordItem] {
        message.records.enumerated().map { index, payload in
            let type = String(data: payload.type, encoding: .utf8) ?? "?"
            if let url = payload.wellKnownTypeURIPayload() {
                return NFCRecordItem(title: "记录 \(index + 1) • 网址", detail: url.absoluteString)
            }
            let textResult = payload.wellKnownTypeTextPayload()
            if let text = textResult.0 {
                return NFCRecordItem(title: "记录 \(index + 1) • 文本", detail: text)
            }
            if let text = String(data: payload.payload, encoding: .utf8), !text.isEmpty {
                return NFCRecordItem(title: "记录 \(index + 1) • \(type)", detail: text)
            }
            let hex = payload.payload.map { String(format: "%02X", $0) }.joined(separator: " ")
            return NFCRecordItem(
                title: "记录 \(index + 1) • \(type)",
                detail: hex.isEmpty ? "（空）" : hex
            )
        }
    }

    // MARK: NFCNDEFReaderSessionDelegate

    func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: Error) {
        DispatchQueue.main.async {
            self.session = nil
            self.pendingWriteMessage = nil
            if self.suppressInvalidationStatus {
                self.suppressInvalidationStatus = false
                return
            }
            if let readerError = error as? NFCReaderError,
               readerError.code == .readerSessionInvalidationErrorUserCanceled {
                self.status = "已取消 NFC 读取。"
            } else {
                self.status = "NFC 会话结束：\(error.localizedDescription)"
            }
        }
    }

    func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {
        // La lecture passe par didDetect tags ci-dessous, qui donne aussi accès à l'écriture.
    }

    func readerSession(_ session: NFCNDEFReaderSession, didDetect tags: [NFCNDEFTag]) {
        guard let tag = tags.first else { return }

        session.connect(to: tag) { [weak self] connectError in
            guard let self else { return }
            if let connectError {
                DispatchQueue.main.async {
                    self.status = "无法连接标签：\(connectError.localizedDescription)"
                }
                session.invalidate(errorMessage: "无法连接标签。")
                return
            }

            tag.queryNDEFStatus { status, capacity, queryError in
                if let queryError {
                    DispatchQueue.main.async {
                        self.status = "无法读取标签：\(queryError.localizedDescription)"
                    }
                    session.invalidate(errorMessage: "无法读取 NFC 标签。")
                    return
                }

                if let message = self.pendingWriteMessage {
                    self.write(message: message, to: tag, status: status, capacity: capacity, session: session)
                } else {
                    self.read(from: tag, status: status, capacity: capacity, session: session)
                }
            }
        }
    }

    private func read(
        from tag: NFCNDEFTag,
        status: NFCNDEFStatus,
        capacity: Int,
        session: NFCNDEFReaderSession
    ) {
        guard status != .notSupported else {
            DispatchQueue.main.async {
                self.status = "此标签不含 iOS 可读取的 NDEF 数据。"
            }
            session.invalidate(errorMessage: "标签不兼容 NDEF。")
            return
        }

        tag.readNDEF { [weak self] message, error in
            guard let self else { return }
            DispatchQueue.main.async {
                if let error {
                    self.status = "读取失败：\(error.localizedDescription)"
                    return
                }
                guard let message else {
                    self.status = "标签为空（容量 \(capacity) 字节）。"
                    self.records = []
                    return
                }
                self.records = self.describe(message: message)
                let writable = status == .readWrite ? "可写入" : "只读"
                self.status = "已读取标签 ✅ \(message.records.count) 条记录，\(writable)，容量 \(capacity) 字节。"
                self.addHistory(self.records.first?.detail ?? "已读取 NFC 标签")
            }
            self.suppressInvalidationStatus = true
            session.alertMessage = "已读取标签 ✅"
            session.invalidate()
        }
    }

    private func write(
        message: NFCNDEFMessage,
        to tag: NFCNDEFTag,
        status: NFCNDEFStatus,
        capacity: Int,
        session: NFCNDEFReaderSession
    ) {
        guard status == .readWrite else {
            DispatchQueue.main.async {
                self.status = status == .readOnly
                    ? "此标签为只读，无法写入。"
                    : "此标签不支持写入 NDEF。"
            }
            session.invalidate(errorMessage: "标签不可写入。")
            return
        }
        guard message.length <= capacity else {
            DispatchQueue.main.async {
                self.status = "内容过长：\(message.length) 字节，可用容量 \(capacity) 字节。"
            }
            session.invalidate(errorMessage: "内容对此标签过长。")
            return
        }

        tag.writeNDEF(message) { [weak self] error in
            guard let self else { return }
            DispatchQueue.main.async {
                if let error {
                    self.status = "写入失败：\(error.localizedDescription)"
                } else {
                    self.status = "已写入标签 ✅"
                    self.records = self.describe(message: message)
                    self.addHistory("已写入：\(self.records.first?.detail ?? "")")
                }
            }
            if error == nil {
                self.suppressInvalidationStatus = true
                session.alertMessage = "已写入标签 ✅"
                session.invalidate()
            } else {
                session.invalidate(errorMessage: "无法进行 NFC 写入。")
            }
        }
    }
}

// MARK: - Écran NFC

struct NFCToolsView: View {
    var onBack: () -> Void
    @StateObject private var manager = NFCManager()
    @State private var writeText = ""
    @State private var writeMode = "文本"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button {
                    onBack()
                } label: {
                    Label("返回", systemImage: "chevron.left")
                }
                .foregroundStyle(.cyan)
                Spacer()
            }

            Text("NFC 工具")
                .font(.caption.bold())
                .tracking(2)
                .foregroundStyle(.cyan)

            if !manager.isAvailable {
                Text("⚠️ 此处无法使用 NFC 读取。在 iPhone 上，NFC 读取需要 App 签名中包含 NFC 权限（entitlement）；如果你重签此 IPA，请确保保留该权限。")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            Text(manager.status)
                .font(.caption)
                .foregroundStyle(.gray)

            Button {
                manager.scan()
            } label: {
                Label("读取 NFC 标签", systemImage: "wave.3.right")
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.cyan)
                    .foregroundStyle(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("写入标签")
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)

                Picker("类型", selection: $writeMode) {
                    Text("文本").tag("文本")
                    Text("网址").tag("网址")
                }
                .pickerStyle(.segmented)

                TextField(
                    writeMode == "网址" ? "示例：example.com" : "要写入标签的文本",
                    text: $writeText
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding()
                .background(.white.opacity(0.08))
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                Button {
                    manager.write(text: writeText, isURL: writeMode == "网址")
                } label: {
                    Label("写入标签", systemImage: "pencil.and.outline")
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

            if !manager.records.isEmpty {
                Text("标签内容")
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)
                ForEach(manager.records) { record in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(record.title)
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                        Text(record.detail)
                            .font(.caption)
                            .foregroundStyle(.gray)
                            .textSelection(.enabled)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
            }

            if !manager.history.isEmpty {
                HStack {
                    Text("历史记录")
                        .font(.caption.bold())
                        .foregroundStyle(.cyan)
                    Spacer()
                    Button("清除") {
                        manager.clearHistory()
                    }
                    .font(.caption)
                    .foregroundStyle(.red)
                }
                ForEach(manager.history, id: \.self) { entry in
                    Text(entry)
                        .font(.caption)
                        .foregroundStyle(.gray)
                }
            }

            Text("iOS 限制：仅支持 NDEF 读写，不支持卡片模拟、UID 克隆和 125 kHz RFID。")
                .font(.caption2)
                .foregroundStyle(.gray)
        }
    }
}
