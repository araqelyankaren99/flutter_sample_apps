import Foundation

public enum LineFidoMethod {
    public static let register = "PLATFORM_CHANNEL_FIDO_REG"
    public static let authenticate = "PLATFORM_CHANNEL_FIDO_AUTH"
    public static let deleteDevice = "PLATFORM_CHANNEL_DELETE_DEVICE"
    public static let deleteAllDevices = "PLATFORM_CHANNEL_DELETE_ALL_DEVICES"
}

public enum LineFidoArgKey {
    public static let serverUrl = "FIDO_IN_PARAM_SERVER_URL"
    public static let username = "DIX_USER_DIGITAL_ADDRESS"
    public static let displayName = "DIX_USER_DISPLAY_NAME"
    public static let deviceId = "DIX_DEVICE_ID"
    public static let accessJwt = "DIX_ACCESS_JWT"
    public static let cancelText = "CANCEL_TEXT"
    public static let approveText = "APPROVE_TEXT"
    public static let approvalRequiredText = "APPROVAL_REQUIRED_TEXT"
    public static let useBiometricText = "USE_BIOMETRIC_TEXT"
}

public final class LineFidoLegacyDispatcher: Sendable {

    public init() {}

    public func dispatch(method: String, args: [String: Any]) async throws -> String {
        let serverUrl = (args[LineFidoArgKey.serverUrl] as? String).flatMap {
            $0.isEmpty ? nil : $0
        }
        guard let serverUrl else {
            throw LineFidoError.invalidArguments("Missing server url")
        }
        let username = (args[LineFidoArgKey.username] as? String).flatMap {
            $0.isEmpty ? nil : $0
        }
        guard let username else {
            throw LineFidoError.invalidArguments("Missing username")
        }

        let approvalReason = (args[LineFidoArgKey.approvalRequiredText] as? String)
        ?? "Your approval is required"

        let client = try LineFidoClient(
            serverURL: serverUrl,
            localizedApprovalReason: approvalReason
        )

        switch method {
        case LineFidoMethod.register:
            let displayName = (args[LineFidoArgKey.displayName] as? String).flatMap {
                $0.isEmpty ? nil : $0
            } ?? username
            let result = try await client.register(
                username: username,
                displayName: displayName
            )
            return result.toLegacyJsonString()

        case LineFidoMethod.authenticate:
            let result = try await client.authenticate(username: username)
            return result.toLegacyJsonString()

        case LineFidoMethod.deleteDevice:
            let deviceId = (args[LineFidoArgKey.deviceId] as? String).flatMap {
                $0.isEmpty ? nil : $0
            }
            guard let deviceId else {
                throw LineFidoError.invalidArguments("Missing deviceId")
            }

            try await client.deleteDevice(username: username, deviceId: deviceId)
            return #"{"ok":true}"#

        case LineFidoMethod.deleteAllDevices:
            try await client.deleteAllDevices(
                username: username,
                accessJwt: args[LineFidoArgKey.accessJwt] as? String,
                credentialId: args[LineFidoArgKey.deviceId] as? String
            )
            return #"{"ok":true}"#

        default:
            throw LineFidoError.invalidArguments("Unknown method: \(method)")
        }
    }
}

extension FidoCeremonyResult {
    public func toLegacyJsonString() -> String {
        let dict: [String: Any] = [
            "ok": true,
            "accessJwt": accessJwt ?? "",
            "deviceID": credentialId ?? "",
            "aaguid": "00000000-0000-0000-0000-000000000000",
            "userVerified": userVerified,
            "alreadyRegistered": alreadyRegistered,
        ]
        guard
        let data = try? JSONSerialization.data(withJSONObject: dict, options: [.sortedKeys]),
        let str = String(data: data, encoding: .utf8)
        else {
            return #"{"ok":"RED","error":"Failed to encode response"}"#
        }
        return str
    }
}
