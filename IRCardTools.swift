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
            toolTitle("红外目录")

            Text("⚠️ iPhone 没有红外发射器：Dolphy iOS 可以浏览、搜索和导入红外码，但无法像 Android 那样发射。想用 iPhone 控制电视，请使用三星电视 Wi-Fi 遥控。")
                .font(.caption)
                .foregroundStyle(.orange)

            TextField("搜索品牌、设备或按键…", text: $search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding()
                .background(.white.opacity(0.08))
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12))

            Button {
                showImporter = true
            } label: {
                Label("导入 .ir 文件（Flipper）", systemImage: "square.and.arrow.down")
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
                        Label("复制红外码", systemImage: "doc.on.doc")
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
                        ? "此文件中未识别到红外指令。"
                        : "已从 \(url.lastPathComponent) 导入 \(parsed.count) 条指令。"
                } catch {
                    importStatus = "无法导入：\(error.localizedDescription)"
                }
            case .failure(let error):
                importStatus = "导入已取消：\(error.localizedDescription)"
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
                code = "地址 \(address) • 指令 \(command)"
            } else {
                code = ""
            }
            commands.append(IRCommand(
                brand: fileName,
                device: "已导入",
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
        IRCommand(brand: "Samsung", device: "TV", name: "电源", protocolName: "NEC", code: "地址 07 07 00 00 • 指令 02 00 00 00"),
        IRCommand(brand: "Samsung", device: "TV", name: "音量 +", protocolName: "NEC", code: "地址 07 07 00 00 • 指令 07 00 00 00"),
        IRCommand(brand: "Samsung", device: "TV", name: "音量 −", protocolName: "NEC", code: "地址 07 07 00 00 • 指令 0B 00 00 00"),
        IRCommand(brand: "Samsung", device: "TV", name: "静音", protocolName: "NEC", code: "地址 07 07 00 00 • 指令 0F 00 00 00"),
        IRCommand(brand: "LG", device: "TV", name: "电源", protocolName: "NEC", code: "地址 04 00 00 00 • 指令 08 00 00 00"),
        IRCommand(brand: "LG", device: "TV", name: "音量 +", protocolName: "NEC", code: "地址 04 00 00 00 • 指令 02 00 00 00"),
        IRCommand(brand: "LG", device: "TV", name: "音量 −", protocolName: "NEC", code: "地址 04 00 00 00 • 指令 03 00 00 00"),
        IRCommand(brand: "Sony", device: "TV", name: "电源", protocolName: "SIRC 12 bits", code: "地址 01 00 00 00 • 指令 15 00 00 00"),
        IRCommand(brand: "Sony", device: "TV", name: "音量 +", protocolName: "SIRC 12 bits", code: "地址 01 00 00 00 • 指令 12 00 00 00"),
        IRCommand(brand: "Sony", device: "TV", name: "音量 −", protocolName: "SIRC 12 bits", code: "地址 01 00 00 00 • 指令 13 00 00 00"),
        IRCommand(brand: "Philips", device: "TV", name: "电源", protocolName: "RC5", code: "地址 00 00 00 00 • 指令 0C 00 00 00"),
        IRCommand(brand: "Panasonic", device: "TV", name: "电源", protocolName: "Panasonic", code: "地址 02 20 00 00 • 指令 BC BD 00 00")
    ]
}
