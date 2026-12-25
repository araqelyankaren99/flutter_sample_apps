import Foundation
import WebAuthn

struct LineRegistrationOptions: RegistrationOptions {
    let username: String
    let displayname: String
    let attestation: AttestationConveyancePreference
    let attachment: AuthenticatorAttachment
    let userVerification: UserVerificationRequirement
}

struct LineAuthenticationOptions: AuthenticationOptions {
    let username: String
    let userVerification: UserVerificationRequirement
}

final class CredentialResultHolder {
    private let lock = NSLock()
    private var _token: String?
    private var _credentialId: String?
    private var _userVerified: Bool = false

    var token: String? {
        get { lock.withLock { _token } }
        set { lock.withLock { _token = newValue } }
    }
    var credentialId: String? {
        get { lock.withLock { _credentialId } }
        set { lock.withLock { _credentialId = newValue } }
    }
    var userVerified: Bool {
        get { lock.withLock { _userVerified } }
        set { lock.withLock { _userVerified = newValue } }
    }
}

private extension NSLock {
    @inline(__always)
    func withLock<T>(_ body: () throws -> T) rethrows -> T {
        lock()
        defer { unlock() }
        return try body()
    }
}
