import SwiftUI
import UniformTypeIdentifiers

// MARK: - 词表 / 字典工具（移植自 Dolphy Enhanced 3.9 的 WordlistGenerator，GPL-3.0）
// 所有处理均在本机完成，不联网、不上传。

struct WordPack: Identifiable, Codable, Hashable {
    let id: String
    var title: String
    var subtitle: String
    var count: Int
    var fileName: String
    var builtin: Bool
}

struct WordlistRecipe: Identifiable {
    let id: String
    let title: String
    let detail: String
    let approx: String
}

enum WordlistGenerator {
    static let importLimit = 200_000
    static let maxLineLength = 64

    static let words = [
        "password", "welcome", "admin", "internet", "freewifi", "home", "guest",
        "summer", "winter", "spring", "autumn", "love", "hello", "family",
        "secret", "master", "shadow", "dragon", "monkey", "football", "soccer",
        "qwerty", "azerty", "samsung", "iphone", "huawei", "xiaomi", "router",
        "wifi", "network", "office", "hotel", "school", "student", "money",
        "happy", "super", "star", "moon", "sun", "fire", "water", "earth"
    ]
    static let vendors = [
        "tplink", "netgear", "linksys", "dlink", "asus", "zyxel", "tenda",
        "mercusys", "totolink", "huawei", "zte", "nokia", "arris", "motorola",
        "belkin", "ubiquiti", "mikrotik", "cisco", "beeline", "mgts", "rostelecom"
    ]
    static let suffixes = [
        "", "1", "12", "123", "1234", "12345", "!", "!!", "2024", "2025",
        "2026", "_wifi", "-wifi", "wifi", "@123", "#1"
    ]
    static let years = Array(1990...2035).map { String($0) }

    static let recipes: [WordlistRecipe] = [
        WordlistRecipe(id: "digits8", title: "8 位纯数字", detail: "00000000–99999999 之间等间隔抽取，避免只生成开头的连续号码。", approx: "200,000 条"),
        WordlistRecipe(id: "years", title: "单词 + 年份", detail: "44 个常见词（首字母小写和大写）+ 1990–2035 年份，例如 password2024、Summer2025。", approx: "4,048 条"),
        WordlistRecipe(id: "word_digits4", title: "单词 + 4 位数字", detail: "44 个常见词 + 0000–9999，上限 120,000 条。", approx: "120,000 条（上限）"),
        WordlistRecipe(id: "vendor_suffix", title: "路由品牌 + 后缀", detail: "21 个常见路由/运营商品牌 + 常见后缀，例如 tplink、huawei123、zte2024。", approx: "336 条")
    ]

    static func generate(_ recipe: WordlistRecipe, limit: Int) throws -> [String] {
        var out: [String] = []
        switch recipe.id {
        case "digits8":
            let total: Int64 = 100_000_000
            let stride = max(1, total / Int64(max(1, limit)))
            var i: Int64 = 0
            while i < total && out.count < limit {
                let s = String(i)
                out.append(String(repeating: "0", count: max(0, 8 - s.count)) + s)
                i += stride
            }
        case "years":
            for word in words {
                for year in years where out.count < limit {
                    out.append(word + year)
                }
                let cap = word.prefix(1).uppercased() + String(word.dropFirst())
                for year in years where out.count < limit {
                    out.append(cap + year)
                }
            }
        case "word_digits4":
            for word in words {
                for n in 0..<10000 {
                    if out.count >= limit { break }
                    let s = String(n)
                    out.append(word + String(repeating: "0", count: max(0, 4 - s.count)) + s)
                }
                if out.count >= limit { break }
            }
        case "vendor_suffix":
            for vendor in vendors {
                for suffix in suffixes where out.count < limit {
                    out.append(vendor + suffix)
                }
            }
        default:
            break
        }
        return out
    }
}

final class WordlistManager: ObservableObject {
    @Published var bundled: [WordPack] = []
    @Published var imported: [WordPack] = []
    @Published var generated: [String: Int] = [:]
    @Published var exportURLs: [String: URL] = [:]
    @Published var status = "所有词表处理和生成都在本机完成，不联网，也不会上传任何内容。"

    private let fm = FileManager.default
    private let docsDir: URL
    private let tmpDir: URL

    init() {
        let base = fm.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        docsDir = base.appendingPathComponent("DolphyWordlists", isDirectory: true)
        tmpDir = fm.temporaryDirectory.appendingPathComponent("DolphyWordlistsGen", isDirectory: true)
        try? fm.createDirectory(at: docsDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)
        loadBundled()
        loadIndex()
    }

    // MARK: 资源定位

    private func resourceURL(_ name: String, _ ext: String) -> URL? {
        for sub in [nil, "wordlists", "Resources/wordlists", "Resources"] as [String?] {
            if let u = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: sub) {
                return u
            }
        }
        return nil
    }

    static func countLines(_ url: URL) -> Int {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return 0 }
        return text.split(whereSeparator: \.isNewline).filter { !$0.isEmpty }.count
    }

    private func loadBundled() {
        var packs: [WordPack] = []
        if let u = resourceURL("common", "txt") {
            packs.append(WordPack(id: "builtin-common", title: "常用密码", subtitle: "内置常用密码表（来自 Enhanced 词表资源，每行一个）", count: Self.countLines(u), fileName: "common.txt", builtin: true))
        }
        if let u = resourceURL("router_defaults", "txt") {
            packs.append(WordPack(id: "builtin-router", title: "路由器默认密码", subtitle: "内置路由器默认密码/口令表（来自 Enhanced 词表资源）", count: Self.countLines(u), fileName: "router_defaults.txt", builtin: true))
        }
        bundled = packs
    }

    private var indexURL: URL { docsDir.appendingPathComponent("index.json") }

    private func loadIndex() {
        guard let data = try? Data(contentsOf: indexURL),
              let list = try? JSONDecoder().decode([WordPack].self, from: data) else { return }
        imported = list.filter { fm.fileExists(atPath: docsDir.appendingPathComponent($0.fileName).path) }
    }

    private func saveIndex() {
        if let data = try? JSONEncoder().encode(imported) {
            try? data.write(to: indexURL, options: .atomic)
        }
    }

    func url(for pack: WordPack) -> URL? {
        if pack.builtin {
            let base = (pack.fileName as NSString).deletingPathExtension
            return resourceURL(base, "txt")
        }
        let u = docsDir.appendingPathComponent(pack.fileName)
        return fm.fileExists(atPath: u.path) ? u : nil
    }

    // MARK: 导入（仅本机；过滤空行、超长行、重复项，最多 200,000 条）

    func importFile(_ url: URL) {
        let secured = url.startAccessingSecurityScopedResource()
        defer { if secured { url.stopAccessingSecurityScopedResource() } }
        let dest = docsDir.appendingPathComponent("imported-\(Int(Date().timeIntervalSince1970))-\(UInt32.random(in: 1000...9999)).txt")
        do {
            let result = try Self.sanitize(from: url, to: dest)
            guard result.count > 0 else {
                try? fm.removeItem(at: dest)
                status = "导入失败：文件中没有可用词条（空行、超长行和超过 \(WordlistGenerator.importLimit) 条的部分会被忽略）。"
                return
            }
            let name = url.deletingPathExtension().lastPathComponent
            let pack = WordPack(id: "imported-\(UUID().uuidString.prefix(8))", title: name.isEmpty ? "导入的词表" : name, subtitle: "本地导入的 TXT 词表（仅存储在本机）", count: result.count, fileName: dest.lastPathComponent, builtin: false)
            imported.insert(pack, at: 0)
            saveIndex()
            status = result.truncated
                ? "已导入 \(result.count) 条（文件超过 \(WordlistGenerator.importLimit) 条，超出部分已忽略），仅保存在本机。"
                : "已导入 \(result.count) 条到本机词表库。"
        } catch {
            try? fm.removeItem(at: dest)
            status = "导入失败：\(error.localizedDescription)"
        }
    }

    struct ImportResult { let count: Int; let truncated: Bool }

    static func sanitize(from source: URL, to dest: URL) throws -> ImportResult {
        let fm = FileManager.default
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        fm.createFile(atPath: dest.path, contents: nil)
        let output = try FileHandle(forWritingTo: dest)
        defer { try? output.close() }

        var seen = Set<String>()
        var count = 0
        var truncated = false
        var line: [UInt8] = []
        var tooLong = false
        var writeBuf = ""

        func flushLine() {
            defer { line.removeAll(keepingCapacity: true); tooLong = false }
            if tooLong || line.isEmpty { return }
            if count >= WordlistGenerator.importLimit { truncated = true; return }
            var text = String(decoding: line, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            if text.hasPrefix("\u{FEFF}") { text.removeFirst() }
            if text.isEmpty || text.count > WordlistGenerator.maxLineLength { return }
            if seen.insert(text).inserted {
                writeBuf += text + "\n"
                count += 1
            }
        }

        readLoop: while let chunk = try input.read(upToCount: 65_536), !chunk.isEmpty {
            for byte in chunk {
                if byte == 10 {
                    flushLine()
                    if count >= WordlistGenerator.importLimit {
                        truncated = true
                        break readLoop
                    }
                    if writeBuf.utf8.count >= 131_072 {
                        output.write(Data(writeBuf.utf8))
                        writeBuf = ""
                    }
                } else if !tooLong {
                    if line.count >= WordlistGenerator.maxLineLength * 4 {
                        tooLong = true
                        line.removeAll(keepingCapacity: true)
                    } else {
                        line.append(byte)
                    }
                }
            }
        }
        if !tooLong && !line.isEmpty && count < WordlistGenerator.importLimit { flushLine() }
        if !writeBuf.isEmpty { output.write(Data(writeBuf.utf8)) }
        return ImportResult(count: count, truncated: truncated)
    }

    func deleteImported(_ pack: WordPack) {
        guard !pack.builtin else { return }
        try? fm.removeItem(at: docsDir.appendingPathComponent(pack.fileName))
        imported.removeAll { $0.id == pack.id }
        saveIndex()
        status = "已删除词表「\(pack.title)」。"
    }

    // MARK: 生成（可复现的掩码规则，上限与 Enhanced 一致）

    func generate(_ recipe: WordlistRecipe) {
        do {
            try fm.createDirectory(at: tmpDir, withIntermediateDirectories: true)
            let url = tmpDir.appendingPathComponent("dolphy-\(recipe.id).txt")
            let items = try WordlistGenerator.generate(recipe, limit: min(250_000, WordlistGenerator.recipeLimit(recipe.id)))
            try (items.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
            exportURLs[recipe.id] = url
            generated[recipe.id] = items.count
            status = "已生成「\(recipe.title)」共 \(items.count) 条，可点分享按钮导出或存到「文件」。"
        } catch {
            status = "生成失败：\(error.localizedDescription)"
        }
    }
}

extension WordlistGenerator {
    static func recipeLimit(_ id: String) -> Int {
        switch id {
        case "digits8": return 200_000
        case "years": return 60_000
        case "word_digits4": return 120_000
        case "vendor_suffix": return 40_000
        default: return 0
        }
    }
}

// MARK: - 视图

struct WordlistToolsView: View {
    var onBack: () -> Void
    @StateObject private var manager = WordlistManager()
    @State private var importing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            backButton(onBack)
            toolTitle("词表 / 字典工具")

            Text("内置 Enhanced 词表资源，可从「文件」导入自己的 TXT 词表（每行一个词条），也可按掩码规则在本机生成候选词表并导出。全程离线，词表只保存在本机沙盒。")
                .font(.caption)
                .foregroundStyle(.gray)

            Text(manager.status)
                .font(.caption)
                .foregroundStyle(.cyan)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.cyan.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 10))

            sectionTitle("内置词表")

            if manager.bundled.isEmpty {
                Text("未找到内置词表资源（common.txt / router_defaults.txt），请重新构建应用。")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            ForEach(manager.bundled) { pack in
                packRow(pack, deletable: false)
            }

            sectionTitle("我的导入词表")

            Button {
                importing = true
            } label: {
                Label("导入 TXT 词表（从「文件」选择）", systemImage: "square.and.arrow.down")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(.white.opacity(0.09))
                    .foregroundStyle(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .buttonStyle(.plain)

            Text("导入限制：每行一个词条，单行最长 \(WordlistGenerator.maxLineLength) 个字符，自动跳过空行与重复项，最多保留 \(WordlistGenerator.importLimit) 条。文件只复制到 App 沙盒，不会上传。")
                .font(.caption2)
                .foregroundStyle(.gray)

            if manager.imported.isEmpty {
                Text("还没有导入的词表。")
                    .font(.caption)
                    .foregroundStyle(.gray)
            }
            ForEach(manager.imported) { pack in
                packRow(pack, deletable: true)
            }

            sectionTitle("掩码生成器")

            Text("以下规则移植自 Enhanced 的 WordlistGenerator，生成结果保存在临时目录，可随时导出。")
                .font(.caption)
                .foregroundStyle(.gray)

            ForEach(WordlistGenerator.recipes) { recipe in
                recipeRow(recipe)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first { manager.importFile(url) }
            case .failure(let error):
                manager.status = "选择文件失败：\(error.localizedDescription)"
            }
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.caption.bold())
            .tracking(2)
            .foregroundStyle(.cyan)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func packRow(_ pack: WordPack, deletable: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(pack.title)
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                    Text(pack.subtitle)
                        .font(.caption2)
                        .foregroundStyle(.gray)
                    Text("共 \(pack.count) 条")
                        .font(.caption2.bold())
                        .foregroundStyle(.cyan)
                }
                Spacer()
                if let url = manager.url(for: pack) {
                    ShareLink(item: url) {
                        Label("导出", systemImage: "square.and.arrow.up")
                            .font(.caption.bold())
                    }
                    .foregroundStyle(.cyan)
                }
            }
            if deletable {
                Button(role: .destructive) {
                    manager.deleteImported(pack)
                } label: {
                    Label("删除此词表", systemImage: "trash")
                        .font(.caption)
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func recipeRow(_ recipe: WordlistRecipe) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(recipe.title)
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                Spacer()
                Text(recipe.approx)
                    .font(.caption2.bold())
                    .foregroundStyle(.cyan)
            }
            Text(recipe.detail)
                .font(.caption)
                .foregroundStyle(.gray)
            HStack(spacing: 12) {
                Button {
                    manager.generate(recipe)
                } label: {
                    Label("生成", systemImage: "gearshape.2")
                        .font(.caption.bold())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.cyan.opacity(0.85))
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)

                if let url = manager.exportURLs[recipe.id] {
                    ShareLink(item: url) {
                        Label("导出", systemImage: "square.and.arrow.up")
                            .font(.caption.bold())
                            .foregroundStyle(.cyan)
                    }
                    if let n = manager.generated[recipe.id] {
                        Text("已生成 \(n) 条")
                            .font(.caption2)
                            .foregroundStyle(.white)
                    }
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
