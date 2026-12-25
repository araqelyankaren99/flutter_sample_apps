import Foundation
import WebAuthn

final class Fido2RelyingParty: RelyingParty {
    typealias RegOpts = LineRegistrationOptions
    typealias RegData = PublicKeyCreationOptionsDTO
    typealias AuthnOpts = LineAuthenticationOptions
    typealias AuthnData = PublicKeyRequestOptionsDTO

    private let api: Fido2Api
    private let resultHolder: CredentialResultHolder

    init(api: Fido2Api, resultHolder: CredentialResultHolder) {
        self.api = api
        self.resultHolder = resultHolder
    }

    func getRegistrationData(
    _ options: LineRegistrationOptions
    ) async -> Result<PublicKeyCreationOptionsDTO, Error> {
        do {
            let response = try await api.getRegistrationChallenge(
                GetRegistrationChallengeInput(
                    attestation: options.attestation.rawValue,
                    authenticatorSelection: AuthenticatorSelectionPayload(
                        authenticatorAttachment: options.attachment.rawValue,
                        userVerification: options.userVerification.rawValue
                    ),
                    displayName: options.displayname,
                    username: options.username
                )
            )
            guard let pk = response.credentialCreationOptions?.publicKey else {
                return .failure(malformedResponseError("attestation/options"))
            }
            return .success(pk)
        } catch {
            return .failure(error)
        }
    }

    func verifyRegistration(
    _ result: PublicKeyCredentialCreateResult
    ) async -> Result<Bool, Error> {
        do {
            let response = try await api.sendRegistrationResponse(
                SendRegistrationResponseInput(
                    id: result.id.toBase64Url(),
                    rawId: result.id.toBase64Url(),
                    response: ResponseInRegistrationResult(
                        attestationObject: result.attestation.toBase64Url(),
                        clientDataJSON: result.clientDataJson.toBase64Url()
                    ),
                    type: "public-key"
                )
            )
            if let error = rejection(of: response) { return .failure(error) }
            resultHolder.token = response.accessJwt
            resultHolder.credentialId = result.id.toBase64Url()
            resultHolder.userVerified = true
            return .success(true)
        } catch {
            return .failure(error)
        }
    }

    func getAuthenticationData(
    _ options: LineAuthenticationOptions
    ) async -> Result<PublicKeyRequestOptionsDTO, Error> {
        do {
            let response = try await api.getAuthenticationChallenge(
                GetAuthenticationChallengeInput(
                    userVerification: options.userVerification.rawValue,
                    username: options.username
                )
            )

            let errorMessage = response.errorMessage ?? ""
            let looksFailed = (response.status?.caseInsensitiveCompare("failed") == .orderedSame)
            || response.credentialRequestOptions?.publicKey == nil
            if looksFailed && !errorMessage.isEmpty && (
            errorMessage.range(of: "User not registered", options: .caseInsensitive) != nil ||
            errorMessage.contains("USER_NOT_REGISTERED")
            ) {
                return .failure(LineFidoError.userNotRegistered(errorMessage))
            }

            guard let pk = response.credentialRequestOptions?.publicKey else {
                return .failure(malformedResponseError("assertion/options"))
            }
            return .success(pk)
        } catch {
            return .failure(error)
        }
    }

    func verifyAuthentication(
    _ result: PublicKeyCredentialGetResult
    ) async -> Result<Bool, Error> {
        do {
            let response = try await api.sendAuthenticationResponse(
                SendAuthenticationResponseInput(
                    id: result.id.toBase64Url(),
                    rawId: result.id.toBase64Url(),
                    response: ResponseInAuthenticationResult(
                        authenticatorData: result.authenticatorData.toBase64Url(),
                        clientDataJSON: result.clientDataJson.toBase64Url(),
                        signature: result.signature.toBase64Url(),
                        userHandle: result.userHandle
                    ),
                    type: "public-key"
                )
            )
            if let error = rejection(of: response) { return .failure(error) }
            resultHolder.token = response.accessJwt
            resultHolder.credentialId = result.id.toBase64Url()
            resultHolder.userVerified = true
            return .success(true)
        } catch {
            return .failure(error)
        }
    }

    // The library reports `.success(false)` as a success, so a ceremony the server
    // rejected in an HTTP 200 body has to be returned as a failure instead.
    private func rejection(of response: SendResponseResult) -> Error? {
        let failed = response.status?.caseInsensitiveCompare("failed") == .orderedSame
        guard failed || (response.status != "ok" && response.accessJwt == nil) else { return nil }
        let message = response.errorMessage ?? ""
        return LineFidoError.underlying(NSError(
            domain: "LineFido",
            code: -2,
            userInfo: [NSLocalizedDescriptionKey:
                       message.isEmpty ? "FIDO server rejected the response" : message]
        ))
    }

    private func malformedResponseError(_ endpoint: String) -> Error {
        Fido2ApiError.decodingFailed(
            underlying: NSError(
                domain: "LineFido",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey:
                           "Malformed /\(endpoint) response: missing publicKey fields"]
            )
        )
    }
}
