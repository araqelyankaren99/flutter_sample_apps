package com.example.flutter_sample_apps.fido

import android.content.Context
import androidx.biometric.BiometricPrompt
import androidx.fragment.app.FragmentActivity
import com.linecorp.webauthn.exceptions.WebAuthnException
import com.linecorp.webauthn.handler.AuthenticationHandler
import com.linecorp.webauthn.model.AttestationConveyancePreference
import com.linecorp.webauthn.model.AttestationStatementFormat
import com.linecorp.webauthn.model.AuthenticationMethod
import com.linecorp.webauthn.model.AuthenticatorSelectionCriteria
import com.linecorp.webauthn.model.Fido2PromptInfo
import com.linecorp.webauthn.model.UserVerificationRequirement
import com.linecorp.webauthn.publickeycredential.PublicKeyCredential
import com.linecorp.webauthn.rp.AuthenticationOptions
import com.linecorp.webauthn.rp.RegistrationOptions
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

data class FidoCeremonyResult(
    val accessJwt: String?,
    val credentialId: String?,
    val userVerified: Boolean,
    val alreadyRegistered: Boolean,
)

sealed class LineFidoException(message: String?, cause: Throwable? = null) :
    Exception(message, cause) {

    class InvalidArguments(message: String) : LineFidoException(message)

    class Cancelled(message: String? = null, cause: Throwable? = null) :
        LineFidoException(message, cause)

    class Back(message: String? = null, cause: Throwable? = null) :
        LineFidoException(message, cause)

    class KeyInvalidated(message: String? = null, cause: Throwable? = null) :
        LineFidoException(message, cause)

    class CredentialNotFound(message: String? = null, cause: Throwable? = null) :
        LineFidoException(message, cause)

    class NoBiometric(message: String? = null, cause: Throwable? = null) :
        LineFidoException(message, cause)

    class BiometricLockout(message: String? = null, cause: Throwable? = null) :
        LineFidoException(message, cause)

    class UserNotRegistered(message: String? = null, cause: Throwable? = null) :
        LineFidoException(message, cause)

    class Server(val statusCode: Int, val body: String) :
        LineFidoException("HTTP $statusCode: $body")

    // Raised when the FIDO server host could not be reached
    // (DNS failure, connection refused, timeout, offline, TLS handshake fail).
    class ServerUnreachable(cause: Throwable) :
        LineFidoException(cause.message ?: cause::class.java.simpleName, cause)

    class Underlying(cause: Throwable) :
        LineFidoException(cause.message, cause)

    val legacyChannelCode: String get() = when (this) {
        is InvalidArguments, is Underlying, is Server -> "RED"
        is Cancelled -> "13"
        is Back -> "10"
        is KeyInvalidated -> "KEY_INVALIDATED"
        is CredentialNotFound -> "CREDENTIAL_NOT_FOUND"
        is NoBiometric -> "11"
        is BiometricLockout -> "BIOMETRIC_LOCKOUT"
        is UserNotRegistered -> "USER_NOT_REGISTERED"
        is ServerUnreachable -> "SERVER_UNAVAILABLE"
    }
}

data class FidoPromptStrings(
    val title: String = "Your approval is required",
    val subtitle: String = "Approve",
    val description: String = "Use your biometric to approve",
    val negativeButton: String = "Cancel",
)

class LineFidoClient(
    context: Context,
    serverUrl: String,
    private val promptStrings: FidoPromptStrings = FidoPromptStrings(),
) {

    private val appContext: Context = context.applicationContext
    private val api: Fido2Api

    init {
        val trimmed = serverUrl.trim()
        require(trimmed.isNotBlank()) { "Missing server URL" }
        api = Fido2ApiFactory.create(normalizeUrl(trimmed))
    }

    suspend fun register(
        activity: FragmentActivity,
        username: String,
        displayName: String? = null,
    ): FidoCeremonyResult {
        validateUsername(username)
        return runCeremony(
            activity = activity,
            isRegistration = true,
            username = username,
            displayName = displayName?.takeIf { it.isNotBlank() } ?: username,
        )
    }

    suspend fun authenticate(
        activity: FragmentActivity,
        username: String,
    ): FidoCeremonyResult {
        validateUsername(username)
        return runCeremony(
            activity = activity,
            isRegistration = false,
            username = username,
            displayName = username,
        )
    }

    suspend fun deleteDevice(
        activity: FragmentActivity,
        username: String,
        deviceId: String,
    ) {
        validateUsername(username)
        require(deviceId.isNotBlank()) {
            throw LineFidoException.InvalidArguments("Missing deviceId")
        }

        val holder = CredentialResultHolder()
        val storage = RoomCredentialSourceStorage.build(appContext)
        val rp = Fido2RelyingPartyImpl(api, holder)
        val pkc = PublicKeyCredential(
            rpClient = rp,
            db = storage,
            authenticationMethod = AuthenticationMethod.DeviceCredential,
            attestationStatement = AttestationStatementFormat.NONE,
        )

        val promptInfo = buildPromptInfo()
        val authOptions = AuthenticationOptions(
            userVerification = UserVerificationRequirement.REQUIRED,
            username = username,
        )

        val authResult = runCatching {
            pkc.get(activity, authOptions, promptInfo)
        }.fold(onSuccess = { it }, onFailure = { Result.failure(it) })

        if (authResult.isFailure) {
            throw classify(authResult.exceptionOrNull())
        }

        val accessJwt = holder.token
            ?: throw LineFidoException.InvalidArguments("Missing accessJwt after FIDO ceremony")

        val response = try {
            api.deleteCredential(deviceId, "Bearer $accessJwt")
        } catch (t: Throwable) {
            findNetworkUnreachableCause(t)?.let {
                throw LineFidoException.ServerUnreachable(it)
            }
            throw LineFidoException.Underlying(t)
        }
        if (!response.isSuccessful) {
            val body = response.errorBody()?.string().orEmpty()
            if (isCredentialNotFound(response.code(), body)) {
                try {
                    withContext(Dispatchers.IO) { storage.delete(deviceId) }
                } catch (_: Throwable) { }
                throw LineFidoException.CredentialNotFound(body)
            }
            throw LineFidoException.Server(response.code(), body)
        }

        try {
            withContext(Dispatchers.IO) { storage.delete(deviceId) }
        } catch (_: Throwable) { }
    }

    suspend fun deleteAllDevices(
        activity: FragmentActivity,
        username: String,
        providedAccessJwt: String? = null,
        credentialId: String? = null,
    ) {
        validateUsername(username)

        val holder = CredentialResultHolder()
        val storage = RoomCredentialSourceStorage.build(appContext)

        val accessJwt: String
        if (!providedAccessJwt.isNullOrBlank()) {
            accessJwt = providedAccessJwt
            holder.credentialId = credentialId
        } else {
            val rp = Fido2RelyingPartyImpl(api, holder)
            val pkc = PublicKeyCredential(
                rpClient = rp,
                db = storage,
                authenticationMethod = AuthenticationMethod.DeviceCredential,
                attestationStatement = AttestationStatementFormat.NONE,
            )

            val promptInfo = buildPromptInfo()
            val authOptions = AuthenticationOptions(
                userVerification = UserVerificationRequirement.REQUIRED,
                username = username,
            )

            val authResult = runCatching {
                pkc.get(activity, authOptions, promptInfo)
            }.fold(onSuccess = { it }, onFailure = { Result.failure(it) })

            if (authResult.isFailure) {
                throw classify(authResult.exceptionOrNull())
            }

            accessJwt = holder.token
                ?: throw LineFidoException.InvalidArguments("Missing accessJwt after FIDO ceremony")
        }

        val response = try {
            api.deleteAllCredentials(username, "Bearer $accessJwt")
        } catch (t: Throwable) {
            findNetworkUnreachableCause(t)?.let {
                throw LineFidoException.ServerUnreachable(it)
            }
            throw LineFidoException.Underlying(t)
        }
        if (!response.isSuccessful) {
            val body = response.errorBody()?.string().orEmpty()
            if (!isCredentialNotFound(response.code(), body)) {
                throw LineFidoException.Server(response.code(), body)
            }
        }

        val localCredentialId = holder.credentialId
        if (!localCredentialId.isNullOrEmpty()) {
            try {
                withContext(Dispatchers.IO) { storage.delete(localCredentialId) }
            } catch (_: Throwable) { }
        }
    }

    private fun isCredentialNotFound(statusCode: Int, body: String): Boolean {
        if (statusCode != 400) return false
        return body.contains("CREDENTIAL_NOT_FOUND")
    }

    private suspend fun runCeremony(
        activity: FragmentActivity,
        isRegistration: Boolean,
        username: String,
        displayName: String,
    ): FidoCeremonyResult {
        val holder = CredentialResultHolder()
        val storage = RoomCredentialSourceStorage.build(appContext)
        val rp = Fido2RelyingPartyImpl(api, holder)
        val pkc = PublicKeyCredential(
            rpClient = rp,
            db = storage,
            authenticationMethod = AuthenticationMethod.DeviceCredential,
            attestationStatement = AttestationStatementFormat.NONE,
        )

        val promptInfo = buildPromptInfo()
        val authOptions = AuthenticationOptions(
            userVerification = UserVerificationRequirement.REQUIRED,
            username = username,
        )

        val initial: Result<Unit> = try {
            if (isRegistration) {
                pkc.create(
                    activity = activity,
                    options = RegistrationOptions(
                        attestation = AttestationConveyancePreference.NONE,
                        authenticatorSelection = AuthenticatorSelectionCriteria(
                            authenticatorAttachment = "platform",
                            userVerification = "required",
                        ),
                        credProtect = null,
                        displayName = displayName,
                        username = username,
                    ),
                    fido2PromptInfo = promptInfo,
                )

            } else {
                pkc.get(activity, authOptions, promptInfo)
            }
        } catch (t: Throwable) {
            Result.failure(t)
        }

        var fellThroughFromRegister = false
        val final: Result<Unit> = if (
            isRegistration &&
            initial.isFailure &&
            initial.exceptionOrNull() is WebAuthnException.CoreException.InvalidStateException
        ) {
            fellThroughFromRegister = true
            try {
                pkc.get(activity, authOptions, promptInfo)
            } catch (t: Throwable) {
                Result.failure(t)
            }
        } else {
            initial
        }

        if (final.isFailure) {
            val cause = final.exceptionOrNull()
            if (!isRegistration &&
                cause is WebAuthnException.CoreException.NotAllowedException
            ) {
                // The library uses NotAllowedException both for prompt errors and for
                // "no matching credential"; only the latter has no prompt error as cause.
                if (findPromptError(cause) != null) throw classify(cause)
                throw LineFidoException.CredentialNotFound(cause.message, cause)
            }
            throw classify(cause)
        }
        return FidoCeremonyResult(
            accessJwt = holder.token,
            credentialId = holder.credentialId,
            userVerified = holder.userVerified,
            alreadyRegistered = fellThroughFromRegister,
        )
    }

    private fun buildPromptInfo(): Fido2PromptInfo = Fido2PromptInfo(
        title = promptStrings.title,
        subtitle = promptStrings.subtitle,
        description = promptStrings.description,
        negativeButtonText = promptStrings.negativeButton,
    )

    private fun validateUsername(username: String) {
        if (username.isBlank()) {
            throw LineFidoException.InvalidArguments("Missing username")
        }
    }

    companion object {
        internal fun classify(t: Throwable?): LineFidoException {
            if (t == null) return LineFidoException.Underlying(IllegalStateException("Unknown error"))

            if (t is LineFidoException) return t
            (t.cause as? LineFidoException)?.let { return it }

            findNetworkUnreachableCause(t)?.let {
                return LineFidoException.ServerUnreachable(it)
            }

            val httpBody = findHttpErrorBody(t)

            val joinedMsg = sequenceOf(t.message, t.cause?.message, httpBody)
                .filterNotNull()
                .joinToString(" | ")
            if (joinedMsg.contains("User not registered", ignoreCase = true) ||
                joinedMsg.contains("USER_NOT_REGISTERED")
            ) {
                return LineFidoException.UserNotRegistered(joinedMsg, t)
            }

            when (t) {
                is WebAuthnException.AuthenticationException.KeyPermanentlyInvalidatedException ->
                    return LineFidoException.KeyInvalidated(t.message, t)
                is WebAuthnException.CoreException.NotAllowedException -> {
                    // The library wraps the prompt's error code in the cause.
                    val code = findBiometricErrorCode(t)
                    return if (code == null || isCancellation(code)) {
                        LineFidoException.Cancelled(t.message, t)
                    } else {
                        classifyBiometric(code, t)
                    }
                }
                is WebAuthnException.KeyNotFoundException ->
                    return LineFidoException.KeyInvalidated(t.message, t)
                is WebAuthnException.RpException ->
                    return LineFidoException.Underlying(t)
            }

            val biometricCode = findBiometricErrorCode(t)
            if (biometricCode != null) {
                return classifyBiometric(biometricCode, t)
            }

            if (isAndroidKeyPermanentlyInvalidated(t)) {
                return LineFidoException.KeyInvalidated(t.message, t)
            }

            return LineFidoException.Underlying(t)
        }

        private fun classifyBiometric(code: Int, cause: Throwable): LineFidoException = when (code) {
            BiometricPrompt.ERROR_NEGATIVE_BUTTON,
            BiometricPrompt.ERROR_CANCELED -> LineFidoException.Cancelled(cause.message, cause)
            BiometricPrompt.ERROR_USER_CANCELED -> LineFidoException.Back(cause.message, cause)
            BiometricPrompt.ERROR_LOCKOUT,
            BiometricPrompt.ERROR_LOCKOUT_PERMANENT -> LineFidoException.BiometricLockout(cause.message, cause)
            BiometricPrompt.ERROR_NO_BIOMETRICS,
            BiometricPrompt.ERROR_HW_NOT_PRESENT,
            BiometricPrompt.ERROR_HW_UNAVAILABLE -> LineFidoException.NoBiometric(cause.message, cause)
            else -> LineFidoException.Underlying(cause)
        }

        private fun isCancellation(code: Int): Boolean = when (code) {
            BiometricPrompt.ERROR_CANCELED,
            BiometricPrompt.ERROR_NEGATIVE_BUTTON,
            BiometricPrompt.ERROR_USER_CANCELED -> true
            else -> false
        }

        private fun findPromptError(t: Throwable?): Throwable? =
            generateSequence(t) { it.cause }.take(8).firstOrNull {
                it is AuthenticationHandler.AuthenticationErrorException ||
                    it is AuthenticationHandler.AuthenticationFailedException
            }

        private fun findBiometricErrorCode(t: Throwable?): Int? =
            when (val error = findPromptError(t)) {
                is AuthenticationHandler.AuthenticationErrorException -> error.errorCode
                is AuthenticationHandler.AuthenticationFailedException -> error.errorCode
                else -> null
            }

        private fun isAndroidKeyPermanentlyInvalidated(t: Throwable): Boolean {
            var cur: Throwable? = t
            while (cur != null) {
                if (cur::class.java.name == "android.security.keystore.KeyPermanentlyInvalidatedException") {
                    return true
                }
                cur = cur.cause
            }
            return false
        }

        private fun findNetworkUnreachableCause(t: Throwable?): Throwable? {
            var cur: Throwable? = t
            var hops = 0
            while (cur != null && hops < 8) {
                hops += 1
                when (cur) {
                    is java.net.UnknownHostException,
                    is java.net.ConnectException,
                    is java.net.SocketTimeoutException,
                    is java.net.NoRouteToHostException,
                    is java.net.PortUnreachableException,
                    is javax.net.ssl.SSLException -> return cur
                }
                cur = cur.cause
            }
            return null
        }

        private fun findHttpErrorBody(t: Throwable?): String? {
            var cur: Throwable? = t
            while (cur != null) {
                if (cur is retrofit2.HttpException) {
                    return try {
                        cur.response()?.errorBody()?.string()?.takeIf { it.isNotBlank() }
                    } catch (_: Throwable) {
                        null
                    }
                }
                cur = cur.cause
            }
            return null
        }

        private fun normalizeUrl(raw: String): String {
            val withScheme = if (raw.startsWith("http://") || raw.startsWith("https://")) {
                raw
            } else {
                "https://$raw"
            }

            val rerouted = withScheme.replaceFirst(
                Regex("(://)exchange-api\\."),
                "$1line-fido2-server-rp.",
            )
            return if (rerouted.endsWith("/")) rerouted else "$rerouted/"
        }
    }
}
