import Foundation
import WebAuthn

enum Fido2ApiError: Error {
    case badStatus(Int, String)
    case emptyBody
    case decodingFailed(underlying: Error)
    case invalidUrl
    // Raised when URLSession reports the server host is unreachable
    // (DNS failure, connection refused, timeout, offline, TLS handshake fail).
    case networkUnreachable(URLError)
}

extension Fido2ApiError {
    // URLError codes that indicate the FIDO server host could not be reached.
    static func isNetworkUnreachable(_ error: URLError) -> Bool {
        switch error.code {
        case .timedOut,
        .cannotFindHost,
        .cannotConnectToHost,
        .networkConnectionLost,
        .dnsLookupFailed,
        .notConnectedToInternet,
        .secureConnectionFailed,
        .serverCertificateHasBadDate,
        .serverCertificateUntrusted,
        .serverCertificateHasUnknownRoot,
        .serverCertificateNotYetValid,
        .clientCertificateRejected,
        .clientCertificateRequired:
            return true
        default:
            return false
        }
    }
}

final class Fido2Api {
    private let baseUrl: URL
    private let session: URLSession
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init?(baseUrlString: String) {
        var raw = baseUrlString
        if !raw.hasPrefix("http://"), !raw.hasPrefix("https://") {
            raw = "https://\(raw)"
        }

        if let range = raw.range(of: "://exchange-api.") {
            raw.replaceSubrange(range, with: "://line-fido2-server-rp.")
        }
        if !raw.hasSuffix("/") { raw += "/" }
        guard let url = URL(string: raw) else { return nil }
        self.baseUrl = url

        let cfg = URLSessionConfiguration.default
        cfg.httpCookieAcceptPolicy = .always
        cfg.httpShouldSetCookies = true
        self.session = URLSession(configuration: cfg)
    }

    func getRegistrationChallenge(_ body: GetRegistrationChallengeInput) async throws
    -> GetRegistrationChallengeResult
        { try await post("attestation/options", body: body) }

    func sendRegistrationResponse(_ body: SendRegistrationResponseInput) async throws
    -> SendResponseResult
        { try await post("attestation/result", body: body) }

    func getAuthenticationChallenge(_ body: GetAuthenticationChallengeInput) async throws
    -> GetAuthenticationChallengeResult
        { try await post("assertion/options", body: body) }

    func sendAuthenticationResponse(_ body: SendAuthenticationResponseInput) async throws
    -> SendResponseResult
        { try await post("assertion/result", body: body) }

    func deleteCredential(credentialId: String, accessJwt: String) async throws {
        let escaped = credentialId.addingPercentEncoding(
            withAllowedCharacters: .urlPathAllowed
        ) ?? credentialId
        let url = baseUrl.appendingPathComponent("credentials/\(escaped)")
        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        req.setValue("Bearer \(accessJwt)", forHTTPHeaderField: "Authorization")

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: req)
        } catch let urlError as URLError where Fido2ApiError.isNetworkUnreachable(urlError) {
            throw Fido2ApiError.networkUnreachable(urlError)
        }
        guard let http = response as? HTTPURLResponse else {
            throw Fido2ApiError.badStatus(-1, "No HTTPURLResponse")
        }
        guard (200..<300).contains(http.statusCode) else {
            let bodyStr = String(data: data, encoding: .utf8) ?? "<non-utf8 body>"
            throw Fido2ApiError.badStatus(http.statusCode, bodyStr)
        }
    }

    func deleteAllCredentials(username: String, accessJwt: String) async throws {
        var components = URLComponents(
            url: baseUrl.appendingPathComponent("credentials"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [URLQueryItem(name: "username", value: username)]
        guard let url = components?.url else {
            throw Fido2ApiError.badStatus(-1, "Could not build delete-all URL")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "DELETE"
        req.setValue("Bearer \(accessJwt)", forHTTPHeaderField: "Authorization")

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: req)
        } catch let urlError as URLError where Fido2ApiError.isNetworkUnreachable(urlError) {
            throw Fido2ApiError.networkUnreachable(urlError)
        }
        guard let http = response as? HTTPURLResponse else {
            throw Fido2ApiError.badStatus(-1, "No HTTPURLResponse")
        }
        guard (200..<300).contains(http.statusCode) else {
            let bodyStr = String(data: data, encoding: .utf8) ?? "<non-utf8 body>"
            throw Fido2ApiError.badStatus(http.statusCode, bodyStr)
        }
    }

    private func post<Req: Encodable, Res: Decodable>(_ path: String, body: Req) async throws -> Res {
        let url = baseUrl.appendingPathComponent(path)
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try encoder.encode(body)

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: req)
        } catch let urlError as URLError where Fido2ApiError.isNetworkUnreachable(urlError) {
            throw Fido2ApiError.networkUnreachable(urlError)
        }
        guard let http = response as? HTTPURLResponse else {
            throw Fido2ApiError.badStatus(-1, "No HTTPURLResponse")
        }
        guard (200..<300).contains(http.statusCode) else {
            let bodyStr = String(data: data, encoding: .utf8) ?? "<non-utf8 body>"
            throw Fido2ApiError.badStatus(http.statusCode, bodyStr)
        }
        guard !data.isEmpty else { throw Fido2ApiError.emptyBody }
        do {
            return try decoder.decode(Res.self, from: data)
        } catch {
            throw Fido2ApiError.decodingFailed(underlying: error)
        }
    }
}

struct GetRegistrationChallengeInput: Encodable {
    let attestation: String?
    let authenticatorSelection: AuthenticatorSelectionPayload?
    let displayName: String
    let username: String
}

struct AuthenticatorSelectionPayload: Encodable {
    let authenticatorAttachment: String?
    let userVerification: String?
}

struct GetAuthenticationChallengeInput: Encodable {
    let userVerification: String?
    let username: String?
}

struct SendRegistrationResponseInput: Encodable {
    let id: String
    let rawId: String
    let response: ResponseInRegistrationResult
    let type: String
}

struct ResponseInRegistrationResult: Encodable {
    let attestationObject: String
    let clientDataJSON: String
}

struct SendAuthenticationResponseInput: Encodable {
    let id: String
    let rawId: String
    let response: ResponseInAuthenticationResult
    let type: String
}

struct ResponseInAuthenticationResult: Encodable {
    let authenticatorData: String
    let clientDataJSON: String
    let signature: String
    let userHandle: String?
}

struct GetRegistrationChallengeResult: Decodable {
    let status: String?
    let sessionId: String?
    let errorMessage: String?
    let accessJwt: String?
    let credentialCreationOptions: CredentialCreationOptionsNestedDTO?
}

struct CredentialCreationOptionsNestedDTO: Decodable {
    let mediation: String?
    let publicKey: PublicKeyCreationOptionsDTO?
}

struct GetAuthenticationChallengeResult: Decodable {
    let status: String?
    let sessionId: String?
    let errorMessage: String?
    let credentialRequestOptions: CredentialRequestOptionsNestedDTO?
}

struct CredentialRequestOptionsNestedDTO: Decodable {
    let mediation: String?
    let publicKey: PublicKeyRequestOptionsDTO?
}

struct PublicKeyCreationOptionsDTO: Decodable, RegistrationData {
    let rp: PublicKeyCredentialRpEntity
    let user: PublicKeyCredentialUserEntity
    let challenge: String
    let pubKeyCredParams: [PublicKeyCredentialParameters]
    let authenticatorSelection: AuthenticatorSelectionCriteria
    let attestation: AttestationConveyancePreference
    let excludeCredentials: [PublicKeyCredentialDescriptor]?
    let extensions: ClientExtensionsInput?
    let timeout: UInt64?
}

struct PublicKeyRequestOptionsDTO: Decodable, AuthenticationData {
    let challenge: String
    let rpId: String
    let allowCredentials: [PublicKeyCredentialDescriptor]?
    let userVerification: UserVerificationRequirement
    let extensions: ClientExtensionsInput?
    let timeout: UInt64?
}

struct SendResponseResult: Decodable {
    let status: String?
    let sessionId: String?
    let errorMessage: String?
    let accessJwt: String?
}
