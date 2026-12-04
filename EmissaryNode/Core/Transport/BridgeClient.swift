import Foundation

/// D7: HTTP transport (the Bridge gateway's own V1 choice - see bridge/mobile_v4_gateway.py's
/// module docstring for why WebSocket was deferred). Talks to whichever endpoint
/// EndpointFailover currently selects, posting batched events to /api/mobile/v4/events and
/// polling heartbeat/commands the same way.
final class BridgeClient {
    private let failover: EndpointFailover
    private let session: URLSession
    private let backoff: BackoffPolicy
    private var sessionToken: String?

    init(failover: EndpointFailover, session: URLSession = .shared, backoff: BackoffPolicy = BackoffPolicy()) {
        self.failover = failover
        self.session = session
        self.backoff = backoff
    }

    func setSessionToken(_ token: String) {
        sessionToken = token
    }

    private func url(path: String, host: String, port: Int) -> URL? {
        URL(string: "http://\(host):\(port)\(path)")
    }

    /// Tries each candidate endpoint in D5's order; returns the first successful response, or
    /// nil if every candidate failed (the caller should then enqueue to OfflineQueue).
    func post(path: String, body: [String: Any], completion: @escaping (Result<[String: Any], Error>) -> Void) {
        attempt(candidates: failover.candidates(), index: 0, path: path, body: body, completion: completion)
    }

    private func attempt(
        candidates: [(path: TransportPath, host: String, port: Int)], index: Int,
        path: String, body: [String: Any], completion: @escaping (Result<[String: Any], Error>) -> Void
    ) {
        guard index < candidates.count else {
            completion(.failure(BridgeClientError.allEndpointsUnreachable))
            return
        }
        let candidate = candidates[index]
        guard let url = url(path: path, host: candidate.host, port: candidate.port),
              let jsonBody = try? JSONSerialization.data(withJSONObject: body) else {
            completion(.failure(BridgeClientError.badRequest))
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = jsonBody
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 10

        session.dataTask(with: request) { [weak self] data, response, error in
            guard let self else { return }
            if error != nil || data == nil {
                // this endpoint failed - try the next candidate in D5's order
                self.attempt(candidates: candidates, index: index + 1, path: path, body: body, completion: completion)
                return
            }
            guard let data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                completion(.failure(BridgeClientError.badResponse))
                return
            }
            completion(.success(json))
        }.resume()
    }
}

enum BridgeClientError: Error {
    case allEndpointsUnreachable
    case badRequest
    case badResponse
}
