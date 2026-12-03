import Foundation

enum APIError: LocalizedError {
    case http(status: Int, url: URL)
    case badResponse(String)

    var errorDescription: String? {
        switch self {
        case let .http(status, url):
            if status == 429 { return "\(url.host ?? "Server") is rate limiting requests. Try again in a minute." }
            return "\(url.host ?? "Server") returned HTTP \(status)."
        case let .badResponse(message):
            return message
        }
    }
}

enum HTTP {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    static func data(from url: URL) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        return (data, status)
    }

    static func get<T: Decodable>(_ url: URL, as type: T.Type) async throws -> T {
        let (data, status) = try await data(from: url)
        guard (200..<300).contains(status) else { throw APIError.http(status: status, url: url) }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.badResponse("Unexpected response from \(url.host ?? "server"): \(error.localizedDescription)")
        }
    }

    static func post<Body: Encodable, T: Decodable>(_ url: URL, body: Body, as type: T.Type) async throws -> T {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw APIError.http(status: status, url: url) }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.badResponse("Unexpected response from \(url.host ?? "server"): \(error.localizedDescription)")
        }
    }
}
