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
    @Published var status = "Prêt. Approche un tag NFC de l'iPhone."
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
            status = "NFC non disponible sur cet iPhone ou dans cette signature d'app."
            return
        }
        pendingWriteMessage = nil
        startSession(alert: "Approche le tag NFC du haut de l'iPhone.")
    }

    func write(text: String, isURL: Bool) {
        guard isAvailable else {
            status = "NFC non disponible sur cet iPhone ou dans cette signature d'app."
            return
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            status = "Écris d'abord le texte ou l'URL à enregistrer sur le tag."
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
                locale: Locale(identifier: "fr_FR")
            )
        }

        guard let payload else {
            status = "Contenu invalide pour un tag NFC."
            return
        }
        pendingWriteMessage = NFCNDEFMessage(records: [payload])
        startSession(alert: "Approche le tag NFC à écrire du haut de l'iPhone.")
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
        status = "Session NFC ouverte…"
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
                return NFCRecordItem(title: "Enregistrement \(index + 1) • URL", detail: url.absoluteString)
            }
            let textResult = payload.wellKnownTypeTextPayload()
            if let text = textResult.0 {
                return NFCRecordItem(title: "Enregistrement \(index + 1) • Texte", detail: text)
            }
            if let text = String(data: payload.payload, encoding: .utf8), !text.isEmpty {
                return NFCRecordItem(title: "Enregistrement \(index + 1) • \(type)", detail: text)
            }
            let hex = payload.payload.map { String(format: "%02X", $0) }.joined(separator: " ")
            return NFCRecordItem(
                title: "Enregistrement \(index + 1) • \(type)",
                detail: hex.isEmpty ? "(vide)" : hex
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
                self.status = "Lecture NFC annulée."
            } else {
                self.status = "Session NFC terminée : \(error.localizedDescription)"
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
                    self.status = "Connexion au tag impossible : \(connectError.localizedDescription)"
                }
                session.invalidate(errorMessage: "Connexion au tag impossible.")
                return
            }

            tag.queryNDEFStatus { status, capacity, queryError in
                if let queryError {
                    DispatchQueue.main.async {
                        self.status = "Tag illisible : \(queryError.localizedDescription)"
                    }
                    session.invalidate(errorMessage: "Tag NFC illisible.")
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
                self.status = "Ce tag ne contient pas de données NDEF lisibles par iOS."
            }
            session.invalidate(errorMessage: "Tag non compatible NDEF.")
            return
        }

        tag.readNDEF { [weak self] message, error in
            guard let self else { return }
            DispatchQueue.main.async {
                if let error {
                    self.status = "Lecture impossible : \(error.localizedDescription)"
                    return
                }
                guard let message else {
                    self.status = "Tag vide (capacité \(capacity) octets)."
                    self.records = []
                    return
                }
                self.records = self.describe(message: message)
                let writable = status == .readWrite ? "modifiable" : "lecture seule"
                self.status = "Tag lu ✅ \(message.records.count) enregistrement(s), \(writable), capacité \(capacity) octets."
                self.addHistory(self.records.first?.detail ?? "Tag NFC lu")
            }
            self.suppressInvalidationStatus = true
            session.alertMessage = "Tag lu ✅"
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
                    ? "Ce tag est en lecture seule, écriture impossible."
                    : "Ce tag ne supporte pas l'écriture NDEF."
            }
            session.invalidate(errorMessage: "Tag non modifiable.")
            return
        }
        guard message.length <= capacity else {
            DispatchQueue.main.async {
                self.status = "Contenu trop long : \(message.length) octets pour \(capacity) disponibles."
            }
            session.invalidate(errorMessage: "Contenu trop long pour ce tag.")
            return
        }

        tag.writeNDEF(message) { [weak self] error in
            guard let self else { return }
            DispatchQueue.main.async {
                if let error {
                    self.status = "Écriture impossible : \(error.localizedDescription)"
                } else {
                    self.status = "Tag écrit ✅"
                    self.records = self.describe(message: message)
                    self.addHistory("Écrit : \(self.records.first?.detail ?? "")")
                }
            }
            if error == nil {
                self.suppressInvalidationStatus = true
                session.alertMessage = "Tag écrit ✅"
                session.invalidate()
            } else {
                session.invalidate(errorMessage: "Écriture NFC impossible.")
            }
        }
    }
}

// MARK: - Écran NFC

struct NFCToolsView: View {
    var onBack: () -> Void
    @StateObject private var manager = NFCManager()
    @State private var writeText = ""
    @State private var writeMode = "Texte"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button {
                    onBack()
                } label: {
                    Label("Retour", systemImage: "chevron.left")
                }
                .foregroundStyle(.cyan)
                Spacer()
            }

            Text("OUTILS NFC")
                .font(.caption.bold())
                .tracking(2)
                .foregroundStyle(.cyan)

            if !manager.isAvailable {
                Text("⚠️ La lecture NFC n'est pas disponible ici. Sur iPhone, elle demande l'entitlement NFC dans la signature de l'app ; si tu resignes l'IPA, vérifie qu'il est conservé.")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            Text(manager.status)
                .font(.caption)
                .foregroundStyle(.gray)

            Button {
                manager.scan()
            } label: {
                Label("Lire un tag NFC", systemImage: "wave.3.right")
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.cyan)
                    .foregroundStyle(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("ÉCRIRE SUR UN TAG")
                    .font(.caption.bold())
                    .foregroundStyle(.cyan)

                Picker("Type", selection: $writeMode) {
                    Text("Texte").tag("Texte")
                    Text("URL").tag("URL")
                }
                .pickerStyle(.segmented)

                TextField(
                    writeMode == "URL" ? "Exemple : exemple.com" : "Texte à écrire sur le tag",
                    text: $writeText
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding()
                .background(.white.opacity(0.08))
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                Button {
                    manager.write(text: writeText, isURL: writeMode == "URL")
                } label: {
                    Label("Écrire sur le tag", systemImage: "pencil.and.outline")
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
                Text("CONTENU DU TAG")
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
                    Text("HISTORIQUE")
                        .font(.caption.bold())
                        .foregroundStyle(.cyan)
                    Spacer()
                    Button("Effacer") {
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

            Text("Limites iOS : lecture/écriture NDEF uniquement. Pas d'émulation de carte, pas de clonage d'UID, pas de RFID 125 kHz.")
                .font(.caption2)
                .foregroundStyle(.gray)
        }
    }
}
