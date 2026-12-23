package com.example.flutter_sample_apps.fido

import com.linecorp.webauthn.model.AttestationConveyancePreference
import com.linecorp.webauthn.model.COSEAlgorithmIdentifier
import com.linecorp.webauthn.model.ClientExtensionInput
import com.linecorp.webauthn.model.PublicKeyCredentialCreateResult
import com.linecorp.webauthn.model.PublicKeyCredentialGetResult
import com.linecorp.webauthn.model.PublicKeyCredentialParams
import com.linecorp.webauthn.model.PublicKeyCredentialRpEntity
import com.linecorp.webauthn.model.PublicKeyCredentialType
import com.linecorp.webauthn.model.PublicKeyCredentialUserEntity
import com.linecorp.webauthn.model.UserVerificationRequirement
import com.linecorp.webauthn.rp.AuthenticationData
import com.linecorp.webauthn.rp.AuthenticationOptions
import com.linecorp.webauthn.rp.RegistrationData
import com.linecorp.webauthn.rp.RegistrationOptions
import com.linecorp.webauthn.rp.RelyingParty
import com.linecorp.webauthn.util.toBase64url

internal class Fido2RelyingPartyImpl(
    private val api: Fido2Api,
    private val resultHolder: CredentialResultHolder,
) : RelyingParty {

    override suspend fun getRegistrationData(options: RegistrationOptions): RegistrationData {
        val response = api.getRegistrationChallenge(
            GetRegistrationChallengeInput(
                attestation = options.attestation.value,
                authenticatorSelection = options.authenticatorSelection,
                credProtect = options.credProtect,
                displayName = options.displayName,
                username = options.username,
            )
        )
        val pk = response.credentialCreationOptions?.publicKey
            ?: error("Malformed /attestation/options response: missing credentialCreationOptions.publicKey")
        val rp = pk.rp ?: error("Malformed /attestation/options response: missing rp")
        val user = pk.user ?: error("Malformed /attestation/options response: missing user")
        val challenge = pk.challenge ?: error("Malformed /attestation/options response: missing challenge")

        return RegistrationData(
            attestation = pk.attestation?.let { AttestationConveyancePreference.fromValue(it) }
                ?: AttestationConveyancePreference.NONE,
            authenticatorSelection = pk.authenticatorSelection,
            challenge = challenge,
            excludeCredentials = pk.excludeCredentials,
            extensions = ClientExtensionInput(),
            pubKeyCredParams = (pk.pubKeyCredParams ?: emptyList()).mapNotNull {
                val type = PublicKeyCredentialType.fromValue(it.type) ?: return@mapNotNull null
                val alg = COSEAlgorithmIdentifier.fromValue(it.alg) ?: return@mapNotNull null
                PublicKeyCredentialParams(type, alg)
            },
            rp = PublicKeyCredentialRpEntity(id = rp.id, name = rp.name),
            user = PublicKeyCredentialUserEntity(
                id = user.id,
                name = user.name,
                displayName = user.displayName,
            ),
        )
    }

    override suspend fun verifyRegistration(result: PublicKeyCredentialCreateResult) {
        val response = api.sendRegistrationResponse(
            SendRegistrationResponseInput(
                id = result.id,
                rawId = result.id,
                response = ResponseInRegistrationResult(
                    attestationObject = result.authenticatorAttestationResponse.attestationObject.toBase64url(),
                    clientDataJSON = result.authenticatorAttestationResponse.clientDataJSON.toBase64url(),
                ),
                type = result.type,
            )
        )

        response.throwIfFailed()
        resultHolder.token = response.accessJwt
        resultHolder.credentialId = result.id
        resultHolder.userVerified = true
    }

    override suspend fun getAuthenticationData(options: AuthenticationOptions): AuthenticationData {
        val response = api.getAuthenticationChallenge(
            GetAuthenticationChallengeInput(
                userVerification = options.userVerification.value,
                username = options.username,
            )
        )

        val errorMessage = response.errorMessage.orEmpty()
        val looksFailed = response.status.equals("failed", ignoreCase = true)
                || response.credentialRequestOptions?.publicKey == null
        if (looksFailed && errorMessage.isNotEmpty() && (
                    errorMessage.contains("User not registered", ignoreCase = true) ||
                            errorMessage.contains("USER_NOT_REGISTERED")
                    )) {
            throw LineFidoException.UserNotRegistered(errorMessage)
        }

        val pk = response.credentialRequestOptions?.publicKey
            ?: error("Malformed /assertion/options response: missing credentialRequestOptions.publicKey")
        val challenge = pk.challenge ?: error("Malformed /assertion/options response: missing challenge")
        val rpId = pk.rpId ?: error("Malformed /assertion/options response: missing rpId")

        return AuthenticationData(
            allowCredentials = pk.allowCredentials,
            challenge = challenge,
            extensions = pk.extensions,
            rpId = rpId,
            userVerification = pk.userVerification?.let { UserVerificationRequirement.fromValue(it) }
                ?: UserVerificationRequirement.PREFERRED,
        )
    }

    override suspend fun verifyAuthentication(result: PublicKeyCredentialGetResult) {
        val assertionResponse = result.authenticatorAssertionResponse
        val response = api.sendAuthenticationResponse(
            SendAuthenticationResponseInput(
                id = result.id,
                rawId = result.id,
                response = ResponseInAuthenticationResult(
                    authenticatorData = assertionResponse.authenticatorData.toBase64url(),
                    clientDataJSON = assertionResponse.clientDataJSON.toBase64url(),
                    signature = assertionResponse.signature.toBase64url(),
                    userHandle = assertionResponse.userHandle?.toBase64url(),
                ),
                type = result.type,
            )
        )
        response.throwIfFailed()
        resultHolder.token = response.accessJwt
        resultHolder.credentialId = result.id
        resultHolder.userVerified = true
    }

    // The server can report a rejected ceremony in the body of an HTTP 200 response.
    private fun SendResponseResult.throwIfFailed() {
        if (status.equals("failed", ignoreCase = true)) {
            error(errorMessage?.takeIf { it.isNotBlank() } ?: "FIDO server rejected the response")
        }
    }
}
