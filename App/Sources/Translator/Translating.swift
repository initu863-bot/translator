import Foundation
import Translation
import TranslatorCore

enum TranslationProblem: Error, Equatable {
    case languagesMissing
    case unsupported
    case tooLong
    case noAnswer
    case failed
}

@MainActor
protocol Translating {
    func translate(_ text: String, from source: Language) async throws -> String
}

extension Language {
    var locale: Locale.Language { Locale.Language(identifier: rawValue) }
}

/// Apple's on-device translation.
@MainActor
final class AppleTranslator: Translating {
    private var ready: Set<Language> = []

    func translate(_ text: String, from source: Language) async throws -> String {
        if !ready.contains(source) { try await checkLanguages(source) }
        do {
            let session = TranslationSession(installedSource: source.locale, target: source.other.locale)
            let result = try await session.translate(text).targetText
            ready.insert(source)
            return result
        } catch {
            try Task.checkCancellation()
            // The languages may have been removed since the last translation.
            ready.remove(source)
            try await checkLanguages(source)
            NSLog("Translation failed: \(error)")
            throw TranslationProblem.failed
        }
    }

    private func checkLanguages(_ source: Language) async throws {
        switch await LanguageAvailability().status(from: source.locale, to: source.other.locale) {
        case .installed: return
        case .supported: throw TranslationProblem.languagesMissing
        case .unsupported: throw TranslationProblem.unsupported
        @unknown default: return
        }
    }
}
