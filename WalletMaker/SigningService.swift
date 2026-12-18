import Foundation

/// Talks to the signing service. Only the manifest (file names and fingerprints) is ever sent.
enum SigningService {
    struct Config: Codable, Equatable {
        let passTypeIdentifier: String
        let teamIdentifier: String
    }

    enum ServiceError: LocalizedError {
        case offline
        case rejected(String)

        var errorDescription: String? {
            switch self {
            case .offline:
                return "Couldn't reach the signing service. Check your internet connection and try again."
            case .rejected(let reason):
                return "The signing service said no: \(reason)"
            }
        }
    }

    static var isAvailable: Bool { AppConfig.signingServiceURL != nil }

    private static let cacheKey = "signingServiceConfig"

    static func config() async throws -> Config {
        if let saved = UserDefaults.standard.data(forKey: cacheKey),
           let config = try? JSONDecoder().decode(Config.self, from: saved) {
            return config
        }
        let data = try await call("config", body: nil)
        guard let config = try? JSONDecoder().decode(Config.self, from: data),
              config.passTypeIdentifier.hasPrefix("pass."), !config.teamIdentifier.isEmpty else {
            throw ServiceError.rejected("its setup looks wrong.")
        }
        UserDefaults.standard.set(data, forKey: cacheKey)
        return config
    }

    static func sign(manifest: Data) async throws -> Data {
        try await call("sign", body: manifest)
    }

    private static func call(_ path: String, body: Data?) async throws -> Data {
        guard let base = AppConfig.signingServiceURL else { throw ServiceError.offline }
        var request = URLRequest(url: base.appendingPathComponent(path), timeoutInterval: 20)
        request.httpMethod = body == nil ? "GET" : "POST"
        request.httpBody = body
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if !AppConfig.signingServiceKey.isEmpty {
            request.setValue(AppConfig.signingServiceKey, forHTTPHeaderField: "x-app-key")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw ServiceError.offline
        }
        guard let status = (response as? HTTPURLResponse)?.statusCode else { throw ServiceError.offline }
        guard status == 200 else {
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
            throw ServiceError.rejected(message ?? "error \(status).")
        }
        return data
    }
}
