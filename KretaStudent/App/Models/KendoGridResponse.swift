import Foundation

/// Generic Kendo Grid response envelope observed across `<institute>.e-kreta.hu/api/*`.
/// Note: Grade endpoints can return `Total: 0` even when `Data` is populated, so callers should rely on `items`.
public struct KendoGridResponse<Item: Decodable & Sendable>: Decodable, Sendable {
    public let data: [Item]
    public let total: Int
    public let errors: String?

    enum CodingKeys: String, CodingKey {
        case data = "Data"
        case total = "Total"
        case errors = "Errors"
    }

    public init(data: [Item] = [], total: Int = 0, errors: String? = nil) {
        self.data = data
        self.total = total
        self.errors = errors
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.data = (try? container.decodeIfPresent([Item].self, forKey: .data)) ?? []
        self.total = (try? container.decodeIfPresent(Int.self, forKey: .total)) ?? self.data.count
        if let errStr = try? container.decodeIfPresent(String.self, forKey: .errors) {
            self.errors = errStr
        } else if container.contains(.errors),
                  (try? container.decodeNil(forKey: .errors)) == false {
            self.errors = "API error"
        } else {
            self.errors = nil
        }
    }
}
