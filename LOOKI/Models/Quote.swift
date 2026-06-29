import Foundation

struct Quote: Decodable, Identifiable {
    let id: String
    let quote: String
    let author: String
    let work: String
    let theme: String
    let context: String
    let source: String

    private enum CodingKeys: String, CodingKey {
        case id
        case quote
        case author
        case work
        case theme
        case context
        case source = "source_note"
    }
}
