import Foundation

struct QuoteService {
    private let fileName = "looki_quotes_approved_50"

    func exportLoadingQuotes() -> [Quote] {
        loadQuotes().filter { quote in
            quote.context.includesQuoteContext("export_loading") ||
            quote.context.includesQuoteContext("journey_summary")
        }
    }

    func randomExportLoadingQuote(excluding currentQuote: Quote? = nil) -> Quote? {
        let quotes = exportLoadingQuotes()
        guard !quotes.isEmpty else { return nil }

        if quotes.count > 1, let currentQuote {
            return quotes.filter { $0.id != currentQuote.id }.randomElement()
        }

        return quotes.randomElement()
    }

    private func loadQuotes() -> [Quote] {
        guard let url = Bundle.main.url(forResource: fileName, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let quotes = try? JSONDecoder().decode([Quote].self, from: data) else {
            return []
        }

        return quotes
    }
}

private extension String {
    func includesQuoteContext(_ target: String) -> Bool {
        split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .contains(target)
    }
}
