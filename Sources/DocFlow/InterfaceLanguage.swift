import DocFlowCore
import Foundation

enum InterfaceLanguage: String, CaseIterable {
    case english = "en"
    case simplifiedChinese = "zh-Hans"

    static var saved: Self {
        Self(rawValue: UserDefaults.standard.string(forKey: "interfaceLanguage") ?? "") ?? .english
    }

    var name: String { self == .english ? "English" : "简体中文" }
    var locale: Locale { Locale(identifier: rawValue) }

    // SwiftUI localises literal labels via the environment. Resolve stored messages
    // separately so switching language never rewrites a rule, filename or path.
    private static let chinese = Bundle.main.url(forResource: "zh-Hans", withExtension: "lproj")
        .flatMap(Bundle.init(url:))

    func string(_ key: String) -> String {
        guard self == .simplifiedChinese else { return key }
        return Self.chinese?.localizedString(forKey: key, value: key, table: nil) ?? key
    }

    func category(_ suggestion: Suggestion) -> String {
        suggestion.ruleFields == nil ? string(suggestion.category) : suggestion.category
    }

    func reason(_ suggestion: Suggestion) -> String {
        guard self == .simplifiedChinese else { return suggestion.reason }
        if let fields = suggestion.ruleFields {
            let labels = fields.components(separatedBy: ", ").map { string($0) }.joined(separator: "、")
            return "\(labels)符合你的「\(suggestion.category)」规则。"
        }
        if suggestion.reason.hasPrefix("Recognised "), suggestion.reason.hasSuffix(" in the filename or document.") {
            let title = suggestion.reason.dropFirst("Recognised ".count).dropLast(" in the filename or document.".count)
            return "在文件名或文档中识别出「\(title)」。"
        }
        return string(suggestion.reason)
    }

    func message(_ text: String) -> String {
        guard self == .simplifiedChinese else { return text }
        if text.hasPrefix("Could not read "), text.hasSuffix(" image(s) or page(s). Check the original."),
           let count = Int(text.dropFirst("Could not read ".count).prefix(while: \.isNumber)) {
            return "有 \(count) 张图片或页面无法读取。请检查原文档。"
        }
        if text.hasPrefix("Reconnect "), text.hasSuffix(" in Folders.") {
            let folder = text.dropFirst("Reconnect ".count).dropLast(" in Folders.".count)
            return "请在「文件夹」中重新连接「\(folder)」。"
        }
        if text.hasSuffix(" Confirm this file separately.") {
            let warnings = text.dropLast(" Confirm this file separately.".count)
            return warnings.components(separatedBy: ". ").map { part in
                string(part.hasSuffix(".") || part.hasSuffix("?") ? part : part + ".")
            }.joined() + string("Confirm this file separately.")
        }
        return string(text)
    }
}
