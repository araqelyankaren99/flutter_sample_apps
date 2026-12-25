import Foundation
import LocalAuthentication
import Security
import WebAuthn

public struct FidoCeremonyResult: Sendable {
    public let accessJwt: String?
    public let credentialId: String?
    public let userVerified: Bool
    public let alreadyRegistered: Bool
}

public enum LineFidoError: Error, Sendable {
    case invalidArguments(String)
    case cancelled
    case back
    case keyInvalidated
    case credentialNotFound
    case noBiometric
    case biometricLockout
    case userNotRegistered(String)
    case server(statusCode: Int, body: String)
    case serverUnreachable(URLError)
    case underlying(Error)
}

extension LineFidoError: CustomStringConvertible {
    public var description: String {
        switch self {
        case .invalidArguments(let message): return "invalidArguments(\(message))"
        case .cancelled: return "cancelled"
        case .back: return "back"
        case .keyInvalidated: return "keyInvalidated"
        case .credentialNotFound: return "credentialNotFound"
        case .noBiometric: return "noBiometric"
        case .biometricLockout: return "biometricLockout"
        case .userNotRegistered(let message): return "userNotRegistered(\(message))"
        case .server(let statusCode, let body): return "server(statusCode: \(statusCode), body: \(body))"
        case .serverUnreachable(let urlError): return "serverUnreachable(\(urlError))"
        case .underlying(let error): return "underlying(\(error))"
        }
    }
}

extension LineFidoError {
    public var legacyChannelCode: String {
        switch self {
        case .invalidArguments, .underlying, .server: return "RED"
        case .cancelled: return "13"
        case .back: return "10"
        case .keyInvalidated: return "KEY_INVALIDATED"
        case .credentialNotFound: return "CREDENTIAL_NOT_FOUND"
        case .noBiometric: return "11"
        case .biometricLockout: return "BIOMETRIC_LOCKOUT"
        case .userNotRegistered: return "USER_NOT_REGISTERED"
        case .serverUnreachable: return "SERVER_UNAVAILABLE"
        }
    }
}

public final class LineFidoClient: @unchecked Sendable {

    private let api: Fido2Api
    private let localizedApprovalReason: String

    public init(
    serverURL: String,
    localizedApprovalReason: String = "Your approval is required"
    ) throws {
        let trimmed = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw LineFidoError.invalidArguments("Missing server URL")
        }
        guard let api = Fido2Api(baseUrlString: trimmed) else {
            throw LineFidoError.invalidArguments("Invalid server URL: \(serverURL)")
        }
        self.api = api
        self.localizedApprovalReason = localizedApprovalReason
    }

    public func register(
    username: String,
    displayName: String? = nil
    ) async throws -> FidoCeremonyResult {
        try guardUsername(username)
        return try await runCeremony(
            isRegistration: true,
            username: username,
            displayName: displayName?.nonEmpty ?? username
        )
    }

    public func authenticate(username: String) async throws -> FidoCeremonyResult {
        try guardUsername(username)
        return try await runCeremony(
            isRegistration: false,
            username: username,
            displayName: username
        )
    }

    public func deleteDevice(username: String, deviceId: String) async throws {
        try guardUsername(username)
        guard !deviceId.isEmpty else {
            throw LineFidoError.invalidArguments("Missing deviceId")
        }
        guard let storage = Fido2CredentialSourceStorage() else {
            throw LineFidoError.invalidArguments("Failed to open local credential storage")
        }

        let holder = CredentialResultHolder()
        let rp = Fido2RelyingParty(api: api, resultHolder: holder)
        let authenticator = DeviceCredential(rp, storage, localizedApprovalReason)

        let authResult = await authenticator.get(
            LineAuthenticationOptions(username: username, userVerification: .required)
        )
        if case .failure(let err) = authResult {
            throw Self.classify(err)
        }

        guard let accessJwt = holder.token, !accessJwt.isEmpty else {
            throw LineFidoError.invalidArguments("Missing accessJwt after FIDO ceremony")
        }

        do {
            try await api.deleteCredential(credentialId: deviceId, accessJwt: accessJwt)
        } catch let Fido2ApiError.badStatus(code, body) {
            if Self.isCredentialNotFound(statusCode: code, body: body) {
                _ = storage.delete(deviceId)
                throw LineFidoError.credentialNotFound
            }
            throw LineFidoError.server(statusCode: code, body: body)
        } catch let Fido2ApiError.networkUnreachable(urlError) {
            throw LineFidoError.serverUnreachable(urlError)
        } catch {
            throw LineFidoError.underlying(error)
        }

        _ = storage.delete(deviceId)
    }


    public func deleteAllDevices(
    username: String,
    accessJwt providedJwt: String? = nil,
    credentialId: String? = nil
    ) async throws {
        try guardUsername(username)
        guard let storage = Fido2CredentialSourceStorage() else {
            throw LineFidoError.invalidArguments("Failed to open local credential storage")
        }

        let holder = CredentialResultHolder()
        let accessJwt: String

        if let providedJwt, !providedJwt.isEmpty {
            accessJwt = providedJwt
            holder.credentialId = credentialId
        } else {
            let rp = Fido2RelyingParty(api: api, resultHolder: holder)
            let authenticator = await MainActor.run {
                DeviceCredential(rp, storage, localizedApprovalReason)
            }

            let authResult = await authenticator.get(
                LineAuthenticationOptions(username: username, userVerification: .required)
            )
            if case .failure(let err) = authResult {
                throw Self.classify(err)
            }

            guard let token = holder.token, !token.isEmpty else {
                throw LineFidoError.invalidArguments("Missing accessJwt after FIDO ceremony")
            }
            accessJwt = token
        }

        do {
            try await api.deleteAllCredentials(username: username, accessJwt: accessJwt)
        } catch let Fido2ApiError.badStatus(code, body) {
            if Self.isCredentialNotFound(statusCode: code, body: body) {
                clearLocalCredentials(storage, holder: holder)
                return
            }
            throw LineFidoError.server(statusCode: code, body: body)
        } catch let Fido2ApiError.networkUnreachable(urlError) {
            throw LineFidoError.serverUnreachable(urlError)
        } catch {
            throw LineFidoError.underlying(error)
        }

        clearLocalCredentials(storage, holder: holder)
    }

    private func clearLocalCredentials(
    _ storage: Fido2CredentialSourceStorage,
    holder: CredentialResultHolder
    ) {
        if let credentialId = holder.credentialId, !credentialId.isEmpty {
            _ = storage.delete(credentialId)
        }
    }

    private static func isCredentialNotFound(statusCode: Int, body: String) -> Bool {
        guard statusCode == 400 || statusCode == 401 || statusCode == 404 else { return false }
        return body.contains("CREDENTIAL_NOT_FOUND")
    }

    private func runCeremony(
    isRegistration: Bool,
    username: String,
    displayName: String
    ) async throws -> FidoCeremonyResult {
        guard let storage = Fido2CredentialSourceStorage() else {
            throw LineFidoError.invalidArguments("Failed to open local credential storage")
        }
        let holder = CredentialResultHolder()
        let rp = Fido2RelyingParty(api: api, resultHolder: holder)
        let authenticator = await MainActor.run {
            DeviceCredential(rp, storage, localizedApprovalReason)
        }

        let authOptions = LineAuthenticationOptions(
            username: username,
            userVerification: .required
        )

        let initial: Result<Bool, WebAuthnError>
        if isRegistration {
            initial = await authenticator.create(
                LineRegistrationOptions(
                    username: username,
                    displayname: displayName,
                    attestation: .none,
                    attachment: .platform,
                    userVerification: .required
                )
            )
        } else {
            initial = await authenticator.get(authOptions)
        }

        var fellThroughFromRegister = false
        let final: Result<Bool, WebAuthnError>
        if isRegistration,
        case .failure(let err) = initial,
        Self.isInvalidStateError(err)
            {
            fellThroughFromRegister = true
            final = await authenticator.get(authOptions)
        } else {
            final = initial
        }

        switch final {
        case .success:
            return FidoCeremonyResult(
                accessJwt: holder.token,
                credentialId: holder.credentialId,
                userVerified: holder.userVerified,
                alreadyRegistered: fellThroughFromRegister
            )
        case .failure(let err):
            if !isRegistration, case .coreError(.notAllowedError, _) = err {
                throw LineFidoError.credentialNotFound
            }
            throw Self.classify(err)
        }
    }

    private func guardUsername(_ username: String) throws {
        guard !username.isEmpty else {
            throw LineFidoError.invalidArguments("Missing username")
        }
    }

    private static func isInvalidStateError(_ err: WebAuthnError) -> Bool {
        if case .coreError(.invalidStateError, _) = err { return true }
        return false
    }

    static func classify(_ err: WebAuthnError) -> LineFidoError {
        if let urlError = findNetworkUnreachableError(in: err) {
            return .serverUnreachable(urlError)
        }


        let nested = findLineFidoError(in: err)
        if let nested {
            switch nested {
            case .userNotRegistered, .credentialNotFound, .serverUnreachable:
                return nested
            default:
                break
            }
        }

        var searchable = findFido2ApiErrorBodies(in: err)
        if let nested {
            searchable.append(nested.description)
        }
        let combinedMessage = searchable.joined(separator: " | ")
        if combinedMessage.range(of: "User not registered", options: .caseInsensitive) != nil ||
        combinedMessage.contains("USER_NOT_REGISTERED")
            {
            return .userNotRegistered(combinedMessage)
        }

        switch err {
        case .coreError(.notAllowedError, _):
            return .cancelled
        case .coreError(.constraintError, _):
            // Neither Face ID / Touch ID nor a passcode is usable. Declining the
            // Face ID permission alone falls back to the passcode instead.
            return .noBiometric
        case .keyStorageError(let storageErr, _, _):
            return classifyKeyStorageError(storageErr)
        case .laError(let laErr):
            return classifyLAError(laErr)
        case .keyNotFoundError:
            #if DEBUG
            NSLog("[FIDO] classify: keyNotFoundError")
            #endif
            return .keyInvalidated
        case .credSrcStorageError:
            #if DEBUG
            NSLog("[FIDO] classify: credSrcStorageError")
            #endif
            return .keyInvalidated
        default:
            return .underlying(err)
        }
    }

    private static func classifyKeyStorageError(_ err: KeyStorageError) -> LineFidoError {
        switch err {
        case .loadFailed(let status), .storeFailed(let status),
        .updateFailed(let status), .deleteFailed(let status):
            #if DEBUG
            NSLog("[FIDO] keyStorageError status=\(status)")
            #endif
            switch status {
            case errSecUserCanceled, errSecInteractionNotAllowed,
            errSecNotAvailable, errSecAuthFailed:
                return .cancelled
            case errSecItemNotFound:
                return .keyInvalidated
            default:
                return .keyInvalidated
            }
        case .accessFailed, .invalidItemFound:
            return .keyInvalidated
        }
    }

    private static func classifyLAError(_ err: Error) -> LineFidoError {
        guard let laErr = err as? LAError else { return .underlying(err) }
        switch laErr.code {
        case .userCancel, .systemCancel, .appCancel, .userFallback:
            return .cancelled
        case .biometryLockout:
            return .biometricLockout
        case .biometryNotAvailable, .biometryNotEnrolled, .passcodeNotSet:
            return .noBiometric
        default:
            return .underlying(err)
        }
    }

    private static func findNetworkUnreachableError(in err: Error) -> URLError? {
        var queue: [Error] = [err]
        var seen = 0
        while !queue.isEmpty, seen < 8 {
            seen += 1
            let current = queue.removeFirst()
            if let apiErr = current as? Fido2ApiError {
                if case .networkUnreachable(let urlError) = apiErr {
                    return urlError
                }
                if case .decodingFailed(let underlying) = apiErr {
                    queue.append(underlying)
                }
                continue
            }
            if let urlError = current as? URLError,
            Fido2ApiError.isNetworkUnreachable(urlError) {
                return urlError
            }
            if let wae = current as? WebAuthnError {
                switch wae {
                case .rpError(let inner),
                .credSrcStorageError(let inner, _, _),
                .encodingError(let inner),
                .laError(let inner),
                .unknownError(let inner):
                    queue.append(inner)
                case .keyStorageError(_, _, let deleteTrigger):
                    if let t = deleteTrigger { queue.append(t) }
                default:
                    break
                }
            }
        }
        return nil
    }

    private static func findLineFidoError(in err: Error) -> LineFidoError? {
        var queue: [Error] = [err]
        var seen = 0
        while !queue.isEmpty, seen < 8 {
            seen += 1
            let current = queue.removeFirst()
            if let lineErr = current as? LineFidoError {
                if case .underlying(let inner) = lineErr {
                    queue.append(inner)
                    continue
                }
                return lineErr
            }
            if let apiErr = current as? Fido2ApiError {
                if case .decodingFailed(let underlying) = apiErr {
                    queue.append(underlying)
                }
                continue
            }
            if let wae = current as? WebAuthnError {
                switch wae {
                case .rpError(let inner),
                .credSrcStorageError(let inner, _, _),
                .encodingError(let inner),
                .laError(let inner),
                .unknownError(let inner):
                    queue.append(inner)
                case .keyStorageError(_, _, let deleteTrigger):
                    if let t = deleteTrigger { queue.append(t) }
                default:
                    break
                }
            }
        }
        return nil
    }

    private static func findFido2ApiErrorBodies(in err: Error) -> [String] {
        var bodies: [String] = []
        var queue: [Error] = [err]
        var seen = 0
        while !queue.isEmpty, seen < 8 {
            seen += 1
            let current = queue.removeFirst()
            if let apiErr = current as? Fido2ApiError {
                if case .badStatus(_, let body) = apiErr {
                    bodies.append(body)
                }
                if case .decodingFailed(let underlying) = apiErr {
                    queue.append(underlying)
                }
                continue
            }
            if let wae = current as? WebAuthnError {
                switch wae {
                case .rpError(let inner),
                .credSrcStorageError(let inner, _, _),
                .encodingError(let inner),
                .laError(let inner),
                .unknownError(let inner):
                    queue.append(inner)
                case .keyStorageError(_, _, let deleteTrigger):
                    if let t = deleteTrigger { queue.append(t) }
                default:
                    break
                }
            }
        }
        return bodies
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
