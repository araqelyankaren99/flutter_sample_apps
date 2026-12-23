package com.example.flutter_sample_apps.fido

import com.linecorp.webauthn.model.AuthenticatorSelectionCriteria
import com.linecorp.webauthn.model.ClientExtensionInput
import com.linecorp.webauthn.model.CredentialProtection
import com.linecorp.webauthn.model.PublicKeyCredentialDescriptor
import okhttp3.JavaNetCookieJar
import okhttp3.OkHttpClient
import okhttp3.logging.HttpLoggingInterceptor
import retrofit2.Retrofit
import retrofit2.converter.gson.GsonConverterFactory
import retrofit2.http.Body
import retrofit2.http.DELETE
import retrofit2.http.Header
import retrofit2.http.POST
import retrofit2.http.Path
import retrofit2.http.Query
import java.net.CookieManager
import java.net.CookiePolicy

interface Fido2Api {
    @POST("attestation/options")
    suspend fun getRegistrationChallenge(@Body body: GetRegistrationChallengeInput): GetRegistrationChallengeResult

    @POST("attestation/result")
    suspend fun sendRegistrationResponse(@Body body: SendRegistrationResponseInput): SendResponseResult

    @POST("assertion/options")
    suspend fun getAuthenticationChallenge(@Body body: GetAuthenticationChallengeInput): GetAuthenticationChallengeResult

    @POST("assertion/result")
    suspend fun sendAuthenticationResponse(@Body body: SendAuthenticationResponseInput): SendResponseResult

    @DELETE("credentials")
    suspend fun deleteAllCredentials(
        @Query("username") username: String,
        @Header("Authorization") authorization: String,
    ): retrofit2.Response<Unit>

    @DELETE("credentials/{credentialId}")
    suspend fun deleteCredential(
        @Path("credentialId") credentialId: String,
        @Header("Authorization") authorization: String,
    ): retrofit2.Response<Unit>
}

data class GetRegistrationChallengeInput(
    val attestation: String?,
    val authenticatorSelection: AuthenticatorSelectionCriteria?,
    val credProtect: CredentialProtection?,
    val displayName: String,
    val username: String,
)

data class GetRegistrationChallengeResult(
    val status: String?,
    val sessionId: String?,
    val errorMessage: String?,
    val accessJwt: String?,
    val credentialCreationOptions: CredentialCreationOptionsNested?,
)

data class CredentialCreationOptionsNested(
    val mediation: String?,
    val publicKey: PublicKeyCreationOptions?,
)

data class PublicKeyCreationOptions(
    val rp: Rp?,
    val user: User?,
    val challenge: String?,
    val pubKeyCredParams: List<PubKeyCredParams>?,
    val authenticatorSelection: AuthenticatorSelectionCriteria?,
    val attestation: String?,
    val excludeCredentials: List<PublicKeyCredentialDescriptor>?,
    val extensions: ClientExtensionInput?,
    val timeout: Long?,
)

data class PubKeyCredParams(val alg: Long, val type: String)
data class Rp(val icon: String?, val id: String, val name: String)
data class User(val displayName: String, val icon: String?, val id: String, val name: String)

data class SendRegistrationResponseInput(
    val id: String,
    val rawId: String,
    val response: ResponseInRegistrationResult,
    val type: String,
)

data class ResponseInRegistrationResult(
    val attestationObject: String,
    val clientDataJSON: String,
)

data class GetAuthenticationChallengeInput(
    val userVerification: String?,
    val username: String?,
)

data class GetAuthenticationChallengeResult(
    val status: String?,
    val sessionId: String?,
    val errorMessage: String?,
    val credentialRequestOptions: CredentialRequestOptionsNested?,
)

data class CredentialRequestOptionsNested(
    val mediation: String?,
    val publicKey: PublicKeyRequestOptions?,
)

data class PublicKeyRequestOptions(
    val challenge: String?,
    val rpId: String?,
    val allowCredentials: List<PublicKeyCredentialDescriptor>?,
    val userVerification: String?,
    val extensions: ClientExtensionInput?,
    val timeout: Long?,
)

data class SendAuthenticationResponseInput(
    val id: String,
    val rawId: String,
    val response: ResponseInAuthenticationResult,
    val type: String,
)

data class ResponseInAuthenticationResult(
    val authenticatorData: String,
    val clientDataJSON: String,
    val signature: String,
    val userHandle: String?,
)

data class SendResponseResult(
    val status: String?,
    val sessionId: String?,
    val errorMessage: String?,
    val accessJwt: String?,
)

internal class CredentialResultHolder {
    @Volatile var token: String? = null
    @Volatile var credentialId: String? = null
    @Volatile var userVerified: Boolean = false
}

internal object Fido2ApiFactory {
    fun create(baseUrl: String): Fido2Api {
        val cookieManager = CookieManager().apply {
            setCookiePolicy(CookiePolicy.ACCEPT_ALL)
        }
        val client = OkHttpClient.Builder()
            .cookieJar(JavaNetCookieJar(cookieManager))
            .addInterceptor(
                HttpLoggingInterceptor().apply {
                    level = HttpLoggingInterceptor.Level.BASIC
                }
            )
            .build()
        return Retrofit.Builder()
            .baseUrl(if (baseUrl.endsWith("/")) baseUrl else "$baseUrl/")
            .client(client)
            .addConverterFactory(GsonConverterFactory.create())
            .build()
            .create(Fido2Api::class.java)
    }
}
