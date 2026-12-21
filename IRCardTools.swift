import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Catalogue infrarouge

struct IRCommand: Identifiable, Codable, Hashable {
    var id: String { "\(brand)|\(device)|\(name)|\(code)" }
    var brand: String
    var device: String
    var name: String
    var protocolName: String
    var code: String
}

struct IRToolsView: View {
    var onBack: () -> Void
    @State private var search = ""
    @State private var imported: [IRCommand] = []
    @State private var showImporter = false
    @State private var importStatus = ""
    @AppStorage("dolphy.ir.favorites") private var favoritesData = ""

    private var favorites: Set<String> {
        Set(favoritesData.split(separator: "\n").map(String.init))
    }

    private var allCommands: [IRCommand] {
        Self.catalog + imported
    }

    private var filtered: [IRCommand] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        let base = query.isEmpty ? allCommands : allCommands.filter {
            "\($0.brand) \($0.device) \($0.name) \($0.protocolName) \($0.code)"
                .lowercased()
                .contains(query)
        }
        return base.sorted {
            let leftFav = favorites.contains($0.id)
            let rightFav = favorites.contains($1.id)
            if leftFav != rightFav { return leftFav }
            return ($0.brand, $0.device, $0.name) < ($1.brand, $1.device, $1.name)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            backButton(onBack)
            toolTitle("CATALOGUE INFRAROUGE")

            Text("⚠️ L'iPhone n'a pas d'émetteur infrarouge : Dolphy iOS peut consulter, chercher et importer des codes IR, mais pas les envoyer comme Android. Pour contrôler ta TV depuis l'iPhone, utilise la télécommande Samsung en Wi-Fi.")
                .font(.caption)
                .foregroundStyle(.orange)

            TextField("Chercher une marque, un appareil, une touche…", text: $search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding()
                .background(.white.opacity(0.08))
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12))

            Button {
                showImporter = true
            } label: {
                Label("Importer un fichier .ir (Flipper)", systemImage: "square.and.arrow.down")
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.white.opacity(0.12))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            if !importStatus.isEmpty {
                Text(importStatus)
                    .font(.caption)
                    .foregroundStyle(.gray)
            }

            ForEach(filtered) { command in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("\(command.brand) — \(command.device)")
                            .font(.headline)
                            .foregroundStyle(.white)
                        Spacer()
                        Button {
                            toggleFavorite(command)
                        } label: {
                            Image(systemName: favorites.contains(command.id) ? "star.fill" : "star")
                                .foregroundStyle(.yellow)
                        }
                    }
                    Text(command.name)
                        .font(.caption.bold())
                        .foregroundStyle(.cyan)
                    Text("\(command.protocolName) • \(command.code)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.gray)
                        .textSelection(.enabled)
                    Button {
                        UIPasteboard.general.string = command.code
                    } label: {
                        Label("Copier le code", systemImage: "doc.on.doc")
                            .font(.caption.bold())
                    }
                    .foregroundStyle(.cyan)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.data, .text],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                do {
                    let content = try String(contentsOf: url, encoding: .utf8)
                    let parsed = Self.parseIRFile(content, fileName: url.deletingPathExtension().lastPathComponent)
                    imported.append(contentsOf: parsed)
                    importStatus = parsed.isEmpty
                        ? "Aucune commande IR reconnue dans ce fichier."
                        : "\(parsed.count) commande(s) importée(s) depuis \(url.lastPathComponent)."
                } catch {
                    importStatus = "Import impossible : \(error.localizedDescription)"
                }
            case .failure(let error):
                importStatus = "Import annulé : \(error.localizedDescription)"
            }
        }
    }

    private func toggleFavorite(_ command: IRCommand) {
        var set = favorites
        if set.contains(command.id) {
            set.remove(command.id)
        } else {
            set.insert(command.id)
        }
        favoritesData = set.sorted().joined(separator: "\n")
    }

    /// Parse un fichier .ir au format Flipper Zero (blocs name/type/protocol/address/command ou data).
    static func parseIRFile(_ content: String, fileName: String) -> [IRCommand] {
        var commands: [IRCommand] = []
        var name = ""
        var protocolName = ""
        var address = ""
        var command = ""
        var data = ""

        func flush() {
            guard !name.isEmpty else { return }
            let code: String
            if !data.isEmpty {
                code = data
            } else if !address.isEmpty || !command.isEmpty {
                code = "adresse \(address) • commande \(command)"
            } else {
                code = ""
            }
            commands.append(IRCommand(
                brand: fileName,
                device: "Importé",
                name: name,
                protocolName: protocolName.isEmpty ? "IR" : protocolName,
                code: code
            ))
            name = ""
            protocolName = ""
            address = ""
            command = ""
            data = ""
        }

        for rawLine in content.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line == "#" {
                flush()
                continue
            }
            let parts = line.split(separator: ":", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            guard parts.count == 2 else { continue }
            switch parts[0].lowercased() {
            case "name":
                if !name.isEmpty { flush() }
                name = parts[1]
            case "protocol": protocolName = parts[1]
            case "address": address = parts[1]
            case "command": command = parts[1]
            case "data": data = parts[1]
            default: break
            }
        }
        flush()
        return commands
    }

    static let catalog: [IRCommand] = [
        IRCommand(brand: "Samsung", device: "TV", name: "Power", protocolName: "NEC", code: "adresse 07 07 00 00 • commande 02 00 00 00"),
        IRCommand(brand: "Samsung", device: "TV", name: "Volume +", protocolName: "NEC", code: "adresse 07 07 00 00 • commande 07 00 00 00"),
        IRCommand(brand: "Samsung", device: "TV", name: "Volume -", protocolName: "NEC", code: "adresse 07 07 00 00 • commande 0B 00 00 00"),
        IRCommand(brand: "Samsung", device: "TV", name: "Mute", protocolName: "NEC", code: "adresse 07 07 00 00 • commande 0F 00 00 00"),
        IRCommand(brand: "LG", device: "TV", name: "Power", protocolName: "NEC", code: "adresse 04 00 00 00 • commande 08 00 00 00"),
        IRCommand(brand: "LG", device: "TV", name: "Volume +", protocolName: "NEC", code: "adresse 04 00 00 00 • commande 02 00 00 00"),
        IRCommand(brand: "LG", device: "TV", name: "Volume -", protocolName: "NEC", code: "adresse 04 00 00 00 • commande 03 00 00 00"),
        IRCommand(brand: "Sony", device: "TV", name: "Power", protocolName: "SIRC 12 bits", code: "adresse 01 00 00 00 • commande 15 00 00 00"),
        IRCommand(brand: "Sony", device: "TV", name: "Volume +", protocolName: "SIRC 12 bits", code: "adresse 01 00 00 00 • commande 12 00 00 00"),
        IRCommand(brand: "Sony", device: "TV", name: "Volume -", protocolName: "SIRC 12 bits", code: "adresse 01 00 00 00 • commande 13 00 00 00"),
        IRCommand(brand: "Philips", device: "TV", name: "Power", protocolName: "RC5", code: "adresse 00 00 00 00 • commande 0C 00 00 00"),
        IRCommand(brand: "Panasonic", device: "TV", name: "Power", protocolName: "Panasonic", code: "adresse 02 20 00 00 • commande BC BD 00 00")
    ]
}

// MARK: - Base de cartes NFC / RFID

struct CardFamily: Identifiable {
    var id: String { name }
    var name: String
    var frequency: String
    var usage: String
    var iosSupport: String
}

struct CardDatabaseView: View {
    var onBack: () -> Void
    @State private var search = ""

    private var filtered: [CardFamily] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return Self.families }
        return Self.families.filter {
            "\($0.name) \($0.frequency) \($0.usage) \($0.iosSupport)".lowercased().contains(query)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            backButton(onBack)
            toolTitle("BASE DE CARTES NFC / RFID")

            Text("Référence rapide des familles de cartes et de ce qu'un iPhone peut réellement en faire.")
                .font(.caption)
                .foregroundStyle(.gray)

            TextField("Chercher une carte, un usage…", text: $search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding()
                .background(.white.opacity(0.08))
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12))

            ForEach(filtered) { family in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(family.name)
                            .font(.headline)
                            .foregroundStyle(.white)
                        Spacer()
                        Text(family.frequency)
                            .font(.caption.bold())
                            .foregroundStyle(.cyan)
                    }
                    Text(family.usage)
                        .font(.caption)
                        .foregroundStyle(.gray)
                    Text("Sur iPhone : \(family.iosSupport)")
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

    static let families: [CardFamily] = [
        CardFamily(name: "NTAG213 / 215 / 216", frequency: "13,56 MHz", usage: "Tags NFC autocollants, URL, automatisations, Amiibo (NTAG215).", iosSupport: "lecture et écriture NDEF dans Dolphy ✅"),
        CardFamily(name: "MIFARE Ultralight / Ultralight C", frequency: "13,56 MHz", usage: "Tickets, badges légers, tags NDEF.", iosSupport: "lecture NDEF selon le contenu ; écriture limitée."),
        CardFamily(name: "MIFARE Classic 1K / 4K", frequency: "13,56 MHz", usage: "Badges d'accès, transports anciens, hôtels.", iosSupport: "non lisible par CoreNFC sur iPhone ❌ (protocole propriétaire)."),
        CardFamily(name: "MIFARE DESFire EV1 / EV2 / EV3", frequency: "13,56 MHz", usage: "Transports, accès sécurisés, paiement fermé.", iosSupport: "détection ISO 14443 possible, données protégées par clés."),
        CardFamily(name: "MIFARE Plus", frequency: "13,56 MHz", usage: "Accès d'entreprise, successeur de Classic.", iosSupport: "lecture très limitée, pas d'accès aux secteurs protégés."),
        CardFamily(name: "FeliCa", frequency: "13,56 MHz", usage: "Transports et paiement au Japon (Suica, Pasmo).", iosSupport: "lecture de certains services avec CoreNFC, selon la carte."),
        CardFamily(name: "ISO 15693 / ICODE / Tag-it", frequency: "13,56 MHz", usage: "Bibliothèques, inventaire, étiquettes longue portée.", iosSupport: "lecture possible avec CoreNFC (ISO15693)."),
        CardFamily(name: "Cartes bancaires EMV", frequency: "13,56 MHz", usage: "Paiement sans contact Visa, Mastercard, Amex…", iosSupport: "aucune lecture des données de paiement par une app ❌."),
        CardFamily(name: "Passeport électronique (eMRTD)", frequency: "13,56 MHz", usage: "Puce du passeport, contrôle d'identité.", iosSupport: "lecture possible uniquement avec les clés d'accès du document (BAC/PACE)."),
        CardFamily(name: "HID iCLASS / Seos", frequency: "13,56 MHz", usage: "Badges d'accès d'entreprise.", iosSupport: "non lisible par une app iPhone ❌."),
        CardFamily(name: "Calypso", frequency: "13,56 MHz", usage: "Transports en France et en Europe (Navigo…).", iosSupport: "lecture limitée des données non protégées selon la carte."),
        CardFamily(name: "EM4100 / HID Prox 125 kHz", frequency: "125 kHz", usage: "Anciens badges d'accès et puces animaux.", iosSupport: "impossible : l'iPhone n'a pas de lecteur 125 kHz ❌."),
        CardFamily(name: "T5577", frequency: "125 kHz", usage: "Badge réinscriptible souvent utilisé pour les copies 125 kHz.", iosSupport: "impossible sur iPhone ❌."),
        CardFamily(name: "Clés d'hôtel (MIFARE / DESFire)", frequency: "13,56 MHz", usage: "Cartes de chambre d'hôtel.", iosSupport: "détection possible, contenu chiffré non exploitable.")
    ]
}
