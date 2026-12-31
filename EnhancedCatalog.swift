import SwiftUI

// MARK: - 卡片数据库（移植自 Dolphy Enhanced 3.9，GPL-3.0）

/// 卡片家族条目。数据来自 Dolphy Enhanced 3.9 的 assets/nfc/cards.json（GPL-3.0），
/// 本移植版补充了简体中文名称、说明与 iPhone 可读性标注。
struct CardEntry: Identifiable, Decodable {
    let id: String
    let name: String
    let nameZh: String
    let category: String
    let categoryZh: String
    let standard: String
    let freq: String
    let memory: String
    let security: String
    let atqa: String
    let sak: String
    let aid: String
    let notes: String
    let notesEn: String
    let support: String
    let supportNote: String

    private enum CodingKeys: String, CodingKey {
        case id, name, nameZh, category, categoryZh, standard, freq, memory
        case security, atqa, sak, aid, notes, notesEn, support, supportNote
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        nameZh = try c.decodeIfPresent(String.self, forKey: .nameZh) ?? ""
        category = try c.decodeIfPresent(String.self, forKey: .category) ?? "other"
        categoryZh = try c.decodeIfPresent(String.self, forKey: .categoryZh) ?? "其他"
        standard = try c.decodeIfPresent(String.self, forKey: .standard) ?? ""
        freq = try c.decodeIfPresent(String.self, forKey: .freq) ?? ""
        memory = try c.decodeIfPresent(String.self, forKey: .memory) ?? ""
        security = try c.decodeIfPresent(String.self, forKey: .security) ?? ""
        atqa = try c.decodeIfPresent(String.self, forKey: .atqa) ?? ""
        sak = try c.decodeIfPresent(String.self, forKey: .sak) ?? ""
        aid = try c.decodeIfPresent(String.self, forKey: .aid) ?? ""
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        notesEn = try c.decodeIfPresent(String.self, forKey: .notesEn) ?? ""
        support = try c.decodeIfPresent(String.self, forKey: .support) ?? "none"
        supportNote = try c.decodeIfPresent(String.self, forKey: .supportNote) ?? ""
    }
}

private struct CardFile: Decodable {
    let cards: [CardEntry]
}

enum CardCatalog {
    static let all: [CardEntry] = {
        guard let url = Bundle.main.url(forResource: "cards", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(CardFile.self, from: data) else {
            return []
        }
        return file.cards
    }()

    static let categoryOrder = ["storage", "access", "transit", "payment", "identity", "secure", "other"]

    static var categories: [(id: String, label: String)] {
        categoryOrder.compactMap { cid in
            guard let first = all.first(where: { $0.category == cid }) else { return nil }
            return (cid, first.categoryZh)
        }
    }

    static func supportLabel(_ s: String) -> String {
        switch s {
        case "rw": return "可读写 NDEF"
        case "limited": return "受限可读"
        case "detect": return "可检测 UID"
        default: return "iPhone 不可读"
        }
    }

    static func supportColor(_ s: String) -> Color {
        switch s {
        case "rw": return .green
        case "limited": return .orange
        case "detect": return .cyan
        default: return .gray
        }
    }
}

struct EnhancedCardDatabaseView: View {
    var onBack: () -> Void
    @State private var search = ""
    @State private var category = "全部"

    private var filtered: [CardEntry] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        return CardCatalog.all.filter { card in
            if category != "全部" && card.category != category { return false }
            if query.isEmpty { return true }
            let haystack = [
                card.name, card.nameZh, card.categoryZh, card.standard, card.freq,
                card.memory, card.security, card.atqa, card.sak, card.aid,
                card.notes, card.notesEn, card.id
            ].joined(separator: " ").lowercased()
            return haystack.contains(query)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            backButton(onBack)
            toolTitle("NFC / RFID 卡片数据库")

            Text("移植自 Dolphy Enhanced 3.9 的卡片家族参考库，共 \(CardCatalog.all.count) 种。可按名称、标准、ATQA、SAK、AID 或用途搜索，并标注每种卡片在 iPhone 上的可读写情况。125 kHz 低频卡 iPhone 没有读卡器，仅作参考。")
                .font(.caption)
                .foregroundStyle(.gray)

            TextField("搜索卡片名称、标准、ATQA、SAK、AID 或用途…", text: $search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding()
                .background(.white.opacity(0.08))
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    categoryChip("全部", label: "全部")
                    ForEach(CardCatalog.categories, id: \.id) { item in
                        categoryChip(item.id, label: item.label)
                    }
                }
            }

            Text("显示 \(filtered.count) / \(CardCatalog.all.count) 张卡片")
                .font(.caption2)
                .foregroundStyle(.gray)

            if CardCatalog.all.isEmpty {
                Text("未找到内置卡片库文件 cards.json，请重新构建应用。")
                    .font(.caption)
                    .foregroundStyle(.orange)
            } else if filtered.isEmpty {
                Text("没有符合条件的结果，换个关键词或分类试试。")
                    .font(.caption)
                    .foregroundStyle(.gray)
                    .padding(.vertical, 20)
            }

            ForEach(filtered) { card in
                CardEntryRow(card: card)
            }
        }
    }

    private func categoryChip(_ id: String, label: String) -> some View {
        Button {
            category = id
        } label: {
            Text(label)
                .font(.caption.bold())
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(category == id ? Color.cyan.opacity(0.85) : Color.white.opacity(0.1))
                .foregroundStyle(category == id ? Color.black : Color.white)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct CardEntryRow: View {
    let card: CardEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.nameZh.isEmpty ? card.name : card.nameZh)
                        .font(.headline)
                        .foregroundStyle(.white)
                    if !card.name.isEmpty && card.name != card.nameZh {
                        Text(card.name)
                            .font(.caption2)
                            .foregroundStyle(.gray)
                    }
                }
                Spacer()
                Text(card.freq.isEmpty ? "—" : card.freq)
                    .font(.caption2.bold())
                    .foregroundStyle(.cyan)
            }

            HStack(spacing: 6) {
                Text(card.categoryZh)
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.12))
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
                Text(CardCatalog.supportLabel(card.support))
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(CardCatalog.supportColor(card.support).opacity(0.22))
                    .foregroundStyle(CardCatalog.supportColor(card.support))
                    .clipShape(Capsule())
            }

            Text(card.notes)
                .font(.caption)
                .foregroundStyle(.gray)

            Text("iPhone：\(card.supportNote)")
                .font(.caption)
                .foregroundStyle(.white)

            VStack(alignment: .leading, spacing: 3) {
                if !card.standard.isEmpty { techLine("标准", card.standard) }
                if !card.memory.isEmpty { techLine("存储", card.memory) }
                if !card.security.isEmpty { techLine("安全", card.security) }
                if !card.atqa.isEmpty { techLine("ATQA", card.atqa) }
                if !card.sak.isEmpty { techLine("SAK", card.sak) }
                if !card.aid.isEmpty { techLine("AID", card.aid) }
            }
            .padding(.top, 2)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func techLine(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(label)
                .font(.caption2.bold())
                .foregroundStyle(.cyan)
                .frame(width: 44, alignment: .leading)
            Text(value)
                .font(.caption2.monospaced())
                .foregroundStyle(.gray)
                .textSelection(.enabled)
        }
    }
}

/// 提供给 DolphyHome 的入口名称别名。
typealias CardDatabaseView = EnhancedCardDatabaseView
