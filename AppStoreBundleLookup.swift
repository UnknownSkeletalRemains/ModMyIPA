import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Resolves an App Store URL to the app's CFBundleIdentifier using Apple's
/// public iTunes Lookup API.
enum AppStoreBundleLookup {
    enum LookupError: LocalizedError {
        case invalidAppStoreURL
        case invalidLookupURL
        case invalidResponse
        case httpStatus(Int)
        case appNotFound
        case missingBundleIdentifier

        var errorDescription: String? {
            switch self {
            case .invalidAppStoreURL:
                return "Вставь корректную ссылку на приложение из App Store."
            case .invalidLookupURL:
                return "Не удалось сформировать запрос к App Store."
            case .invalidResponse:
                return "App Store вернул ответ в неожиданном формате."
            case .httpStatus(let code):
                return "Ошибка App Store: HTTP \(code)."
            case .appNotFound:
                return "Приложение не найдено в выбранном регионе App Store."
            case .missingBundleIdentifier:
                return "В ответе App Store отсутствует Bundle ID."
            }
        }
    }

    private struct AppStoreResponse: Decodable {
        let resultCount: Int?
        let results: [AppStoreResult]
    }

    private struct AppStoreResult: Decodable {
        let bundleId: String?
    }

    private struct ParsedLink {
        let appID: String
        let countryCode: String?
    }

    /// Returns the numeric App Store ID when `input` is a supported App Store URL.
    /// This is also used by the UI to avoid sending requests for incomplete text.
    static func appID(from input: String) -> String? {
        parse(input)?.appID
    }

    /// Fetches the Bundle ID from Apple's Lookup API.
    /// Completion is called on URLSession's callback queue; UI callers should
    /// dispatch state updates to the main queue.
    static func fetchBundleID(
        from input: String,
        completion: @escaping (Result<String, Error>) -> Void
    ) {
        guard let parsed = parse(input) else {
            completion(.failure(LookupError.invalidAppStoreURL))
            return
        }

        var components = URLComponents()
        components.scheme = "https"
        components.host = "itunes.apple.com"
        components.path = "/lookup"
        var queryItems = [URLQueryItem(name: "id", value: parsed.appID)]
        if let countryCode = parsed.countryCode {
            queryItems.append(URLQueryItem(name: "country", value: countryCode))
        }
        components.queryItems = queryItems

        guard let lookupURL = components.url else {
            completion(.failure(LookupError.invalidLookupURL))
            return
        }

        var request = URLRequest(url: lookupURL)
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        URLSession.shared.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(error))
                return
            }

            guard let httpResponse = response as? HTTPURLResponse else {
                completion(.failure(LookupError.invalidResponse))
                return
            }
            guard (200...299).contains(httpResponse.statusCode) else {
                completion(.failure(LookupError.httpStatus(httpResponse.statusCode)))
                return
            }
            guard let data = data else {
                completion(.failure(LookupError.invalidResponse))
                return
            }

            do {
                let decoded = try JSONDecoder().decode(AppStoreResponse.self, from: data)
                guard let firstResult = decoded.results.first else {
                    completion(.failure(LookupError.appNotFound))
                    return
                }
                guard let bundleID = firstResult.bundleId?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !bundleID.isEmpty else {
                    completion(.failure(LookupError.missingBundleIdentifier))
                    return
                }
                completion(.success(bundleID))
            } catch {
                completion(.failure(error))
            }
        }.resume()
    }

    private static func parse(_ input: String) -> ParsedLink? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              ["https", "itms-apps"].contains(scheme),
              let host = url.host?.lowercased(),
              ["apps.apple.com", "itunes.apple.com", "www.itunes.apple.com"].contains(host) else {
            return nil
        }

        let pathComponents = url.path
            .split(separator: "/")
            .map(String.init)

        let pathID = pathComponents.first { component in
            let lowercased = component.lowercased()
            guard lowercased.hasPrefix("id") else { return false }
            return isNumeric(String(lowercased.dropFirst(2)))
        }.map { String($0.dropFirst(2)) }

        let queryID = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?
            .first(where: { $0.name.lowercased() == "id" })?
            .value
            .flatMap { isNumeric($0) ? $0 : nil }

        guard let appID = pathID ?? queryID else { return nil }

        let countryCode = pathComponents.first.flatMap { component -> String? in
            let code = component.lowercased()
            guard code.count == 2,
                  code.unicodeScalars.allSatisfy({
                      (97...122).contains(Int($0.value))
                  }) else { return nil }
            return code
        }

        return ParsedLink(appID: appID, countryCode: countryCode)
    }

    private static func isNumeric(_ value: String) -> Bool {
        !value.isEmpty && value.unicodeScalars.allSatisfy {
            (48...57).contains(Int($0.value))
        }
    }
}
