import SwiftUI

// MARK: - 字級：大標／標題／內文／說明 四級
//
//   hero    34  大標：本月薪水、起床時間這種一眼要看到的大數字
//   title   17  標題：卡片標題、班別名稱、列表主要文字
//   body    15  內文：一般文字、按鈕
//   caption 12  說明：輔助說明、日曆格、標籤
//
// 新畫面一律用 .font(.sp(.body, .semibold))，不要再寫 .system(size:)。
public enum SPLevel {
    case hero, title, body, caption

    var size: CGFloat {
        switch self {
        case .hero:    return 34
        case .title:   return 17
        case .body:    return 15
        case .caption: return 12
        }
    }
}

extension Font {
    static func sp(_ level: SPLevel, _ weight: Font.Weight = .regular, mono: Bool = false) -> Font {
        .system(size: level.size, weight: weight, design: mono ? .monospaced : .default)
    }
}

// MARK: - 顏色、圓角、留白（全 App 統一）
enum SP {
    /// 大卡片圓角
    static let cardRadius: CGFloat = 20
    /// 卡片裡的小塊、按鈕、輸入框圓角
    static let innerRadius: CGFloat = 12
    /// 卡片內距
    static let pad: CGFloat = 16
    /// 卡片與卡片、區塊之間的距離
    static let gap: CGFloat = 16
    /// 同一張卡片內的元素距離
    static let inner: CGFloat = 12

    static let card = Color(hex: "#1C1C1E")
    static let field = Color.white.opacity(0.08)
    static let accent = Color(hex: "#0A84FF")
    static let green = Color(hex: "#30D158")
    static let red = Color(hex: "#FF453A")
    static let orange = Color(hex: "#FF9F0A")
    static let yellow = Color(hex: "#FFD60A")
    static let cyan = Color(hex: "#64D2FF")
    static let sub = Color.white.opacity(0.55)
    static let faint = Color.white.opacity(0.35)
}

extension View {
    /// 標準卡片：內距 16、圓角 20、深灰底。
    func spCard(padding: CGFloat = SP.pad) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SP.card, in: RoundedRectangle(cornerRadius: SP.cardRadius, style: .continuous))
    }

    /// 輸入框底色。
    func spField() -> some View {
        self
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(SP.field, in: RoundedRectangle(cornerRadius: SP.innerRadius, style: .continuous))
    }
}

/// 卡片上方的小標題（分組名稱）。
struct SPSectionHeader: View {
    let title: String
    var symbol: String? = nil
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let symbol {
                Image(systemName: symbol).font(.sp(.caption, .semibold))
            }
            Text(title).font(.sp(.caption, .semibold))
            Spacer()
            if let trailing {
                Text(trailing).font(.sp(.caption))
            }
        }
        .foregroundStyle(SP.sub)
        .padding(.horizontal, 4)
    }
}

/// 卡片內的分隔線。
struct SPDivider: View {
    var body: some View {
        Divider().background(.white.opacity(0.08))
    }
}

// MARK: - 文字小工具
extension String {
    /// 拿掉 emoji（引擎產生的提示文字帶 emoji，畫面上改成純文字）。
    var removingEmoji: String {
        let kept = unicodeScalars.filter { s in
            if s.value == 0xFE0F || s.value == 0x200D { return false }
            if s.properties.isEmojiPresentation { return false }
            if s.properties.isEmoji && s.value > 0xFF { return false }
            return true
        }
        return String(String.UnicodeScalarView(kept)).trimmingCharacters(in: .whitespaces)
    }
}

// MARK: - 班別小標籤（日曆格用）
extension ShiftRecord {
    /// 日曆格上的單字標籤：早／晚／整，其他班別取第一個字。
    var shortLabel: String {
        if status == .leave { return leaveType == .leave ? "假" : "遲" }
        if name.contains("整") { return "整" }
        if name.contains("早") { return "早" }
        if name.contains("晚") { return "晚" }
        return String(name.prefix(1))
    }
}

// MARK: - 色塊上的字色（淺色底用深字）
func spReadableText(onHex hex: String) -> Color {
    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    UIColor(Color(hex: hex)).getRed(&r, green: &g, blue: &b, alpha: &a)
    let lum = 0.299 * r + 0.587 * g + 0.114 * b
    return lum > 0.62 ? Color.black.opacity(0.85) : Color.white
}
