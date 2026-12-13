import Foundation

enum ProtectedTranslationText {
    private static let number = #"[0-9０-９]+(?:[,.，．\u00A0\u202F ][0-9０-９]{3})*(?:[,.，．][0-9０-９]+)?"#
    private static let currency = #"(?:[$€£¥￥₽₴₿₸₹₩₺]|USD|EUR|CNY|RMB|RUB|BYN|HKD|JPY|GBP|KZT|USDT|руб\.?|юан(?:ь|я|ей)|人民幣|人民币|元|円|港幣|港币)"#
    private static let price = "(?:\(currency)\\s*[+−-]?\(number)|[+−-]?\(number)\\s*\(currency))"
    private static let identifier = #"(?:[A-Za-z0-9]+(?:[._/\-][A-Za-z0-9]+)*)"#
    private static let sku = #"(?:\b(?:SKU|REF|MODEL|ITEM|P/N)\s*[:#]\s*|(?:货号|款号|型号|артикул)\s*[:：#]?\s*)"# + identifier
    private static let mixedIdentifier = #"(?<![A-Za-z0-9])(?=[A-Za-z0-9._/\-]*[0-9])(?=[A-Za-z0-9._/\-]*[A-Za-z])"# + identifier + #"(?![A-Za-z0-9])"#
    private static let expression = try! NSRegularExpression(
        pattern: [#"https?://[^\s]+|[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#, sku, price, mixedIdentifier, number]
            .joined(separator: "|"),
        options: [.caseInsensitive]
    )

    static func ranges(in text: String) -> [Range<String.Index>] {
        expression.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text) }
    }
}
