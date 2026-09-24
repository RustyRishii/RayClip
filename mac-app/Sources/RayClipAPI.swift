import Foundation

/// Typed async client for the Rayclip relay server.
struct RayClipAPI {
    let baseURL: String

    enum APIError: Error { case badURL, http(Int), decode }

    struct PairNew: Decodable {
        let code, roomId, roomKey, roomToken: String
        let expiresInSec: Int
        let qrValue: String?
    }
    struct PairClaim: Decodable {
        let roomId, roomKey, roomToken, peerDeviceName: String
        /// Present (true) when the code was an "add another Mac" invite.
        let shared: Bool?
    }
    struct PairInvite: Decodable {
        let code: String
        let expiresInSec: Int
    }
    struct PairStatus: Decodable { let status: String; let peerDeviceName: String? }
    struct ClipDTO: Decodable { let id, ciphertext, sourceDeviceId: String; let sourceDeviceName: String? }
    struct ClipEnvelope: Decodable { let clip: ClipDTO? }
    struct ImageDTO: Decodable {
        let id, contentType, sourceDeviceId: String
        let sourceDeviceName: String?
        let ciphertext: String?   // present only on the on-demand GET, not the SSE notification
    }
    struct ImageEnvelope: Decodable { let image: ImageDTO? }
    struct StatusDTO: Decodable {
        let battery: Int?
        let charging: Bool?
        let sourceDeviceId: String?
        let sourceDeviceName: String?
        let platform: String?
    }
    struct StatusEnvelope: Decodable { let status: StatusDTO? }
    struct LocalPeerDTO: Decodable {
        let deviceId: String
        let deviceName: String?
        let port: Int
        let addresses: [String]
        let updatedAt: String?
    }
    struct LocalPeerEnvelope: Decodable { let peer: LocalPeerDTO? }
    private struct Ignored: Decodable {}

    func pairNew(deviceName: String) async throws -> PairNew {
        try await post("/v1/pair/new", body: ["deviceName": deviceName], token: nil)
    }

    func pairClaim(code: String, deviceName: String) async throws -> PairClaim {
        try await post("/v1/pair/claim", body: ["code": code, "deviceName": deviceName], token: nil)
    }

    func pairStatus(code: String, token: String) async throws -> PairStatus {
        var req = URLRequest(url: try makeURL("/v1/pair/status?code=\(code)"))
        req.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return try await send(req)
    }

    func postClip(roomId: String, token: String, ciphertext: String,
                  sourceDeviceId: String, sourceDeviceName: String) async throws {
        let _: Ignored = try await post(
            "/v1/rooms/\(roomId)/clips",
            body: ["ciphertext": ciphertext,
                   "sourceDeviceId": sourceDeviceId,
                   "sourceDeviceName": sourceDeviceName],
            token: token
        )
    }

    func fetchLatest(roomId: String, token: String) async throws -> ClipDTO? {
        var req = URLRequest(url: try makeURL("/v1/rooms/\(roomId)/clips/latest"))
        req.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let env: ClipEnvelope = try await send(req)
        return env.clip
    }

    /// On-demand image fetch — returns the full (still-encrypted) image, and the
    /// server evicts it after this call.
    func fetchImage(roomId: String, token: String) async throws -> ImageDTO? {
        var req = URLRequest(url: try makeURL("/v1/rooms/\(roomId)/image"))
        req.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let env: ImageEnvelope = try await send(req)
        return env.image
    }

    /// Tell the room the device is unpairing; the server broadcasts an `unpair`
    /// SSE event to the peer and discards the room.
    func unpair(roomId: String, token: String) async throws {
        let _: Ignored = try await post("/v1/rooms/\(roomId)/unpair", body: [:], token: token)
    }

    /// Mint a 6-digit code that lets another device (e.g. a second macOS user)
    /// join this same room. Claimed via the normal `pairClaim`; poll with
    /// `pairStatus` using the room token.
    func invite(roomId: String, token: String, roomKey: String,
                deviceName: String, peerDeviceName: String) async throws -> PairInvite {
        try await post(
            "/v1/rooms/\(roomId)/invite",
            body: ["roomKey": roomKey, "deviceName": deviceName, "peerDeviceName": peerDeviceName],
            token: token
        )
    }

    /// Remove only this device from the room; the phone and other Macs stay paired.
    func leave(roomId: String, token: String, deviceId: String, deviceName: String) async throws {
        let _: Ignored = try await post(
            "/v1/rooms/\(roomId)/leave",
            body: ["deviceId": deviceId, "deviceName": deviceName],
            token: token
        )
    }

    func fetchStatus(roomId: String, token: String) async throws -> StatusDTO? {
        var req = URLRequest(url: try makeURL("/v1/rooms/\(roomId)/status"))
        req.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let env: StatusEnvelope = try await send(req)
        return env.status
    }

    func postDeviceName(roomId: String, token: String,
                        sourceDeviceId: String, sourceDeviceName: String) async throws {
        let _: Ignored = try await postJSON(
            "/v1/rooms/\(roomId)/status",
            body: [
                "sourceDeviceId": sourceDeviceId,
                "sourceDeviceName": sourceDeviceName,
                "platform": "mac",
            ],
            token: token
        )
    }

    func postStatus(roomId: String, token: String, battery: Int, charging: Bool,
                    sourceDeviceId: String, sourceDeviceName: String) async throws {
        let _: Ignored = try await postJSON(
            "/v1/rooms/\(roomId)/status",
            body: [
                "battery": battery,
                "charging": charging,
                "sourceDeviceId": sourceDeviceId,
                "sourceDeviceName": sourceDeviceName,
                "platform": "mac",
            ],
            token: token
        )
    }

    func postLocalPeer(roomId: String, token: String, deviceId: String, deviceName: String,
                       port: Int, addresses: [String]) async throws {
        let _: Ignored = try await postJSON(
            "/v1/rooms/\(roomId)/local-peer",
            body: [
                "deviceId": deviceId,
                "deviceName": deviceName,
                "platform": "mac",
                "port": port,
                "addresses": addresses,
            ],
            token: token
        )
    }

    /// Withdraw this device's LAN hint (e.g. its macOS user session went idle).
    func withdrawLocalPeer(roomId: String, token: String, deviceId: String) async throws {
        let _: Ignored = try await postJSON(
            "/v1/rooms/\(roomId)/local-peer",
            body: ["deviceId": deviceId, "active": false],
            token: token
        )
    }

    func fetchLocalPeer(roomId: String, token: String, excludeDeviceId: String) async throws -> LocalPeerDTO? {
        let escaped = excludeDeviceId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? excludeDeviceId
        // Never pick another Mac sharing the room — Macs only talk to the phone.
        var req = URLRequest(url: try makeURL("/v1/rooms/\(roomId)/local-peer?excludeDeviceId=\(escaped)&excludePlatform=mac"))
        req.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let env: LocalPeerEnvelope = try await send(req)
        return env.peer
    }

    // MARK: plumbing

    func eventsURL(roomId: String, deviceId: String) -> URL? {
        let dev = deviceId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? deviceId
        return URL(string: trimmed + "/v1/rooms/\(roomId)/events?deviceId=\(dev)")
    }

    private var trimmed: String {
        baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    private func makeURL(_ path: String) throws -> URL {
        guard let u = URL(string: trimmed + path) else { throw APIError.badURL }
        return u
    }

    private func post<T: Decodable>(_ path: String, body: [String: String], token: String?) async throws -> T {
        var req = URLRequest(url: try makeURL(path))
        req.httpMethod = "POST"
        req.addValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { req.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await send(req)
    }

    private func postJSON<T: Decodable>(_ path: String, body: [String: Any], token: String?) async throws -> T {
        var req = URLRequest(url: try makeURL(path))
        req.httpMethod = "POST"
        req.addValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { req.addValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await send(req)
    }

    private func send<T: Decodable>(_ req: URLRequest) async throws -> T {
        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw APIError.http(http.statusCode)
        }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw APIError.decode }
    }
}
