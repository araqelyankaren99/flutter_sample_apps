package com.example.flutter_sample_apps.fido

import androidx.fragment.app.FragmentActivity
import org.json.JSONObject

object LineFidoMethod {
    const val REGISTER = "PLATFORM_CHANNEL_FIDO_REG"
    const val AUTHENTICATE = "PLATFORM_CHANNEL_FIDO_AUTH"
    const val DELETE_DEVICE = "PLATFORM_CHANNEL_DELETE_DEVICE"
    const val DELETE_ALL_DEVICES = "PLATFORM_CHANNEL_DELETE_ALL_DEVICES"
}

object LineFidoArgKey {
    const val SERVER_URL = "FIDO_IN_PARAM_SERVER_URL"
    const val USERNAME = "DIX_USER_DIGITAL_ADDRESS"
    const val DISPLAY_NAME = "DIX_USER_DISPLAY_NAME"
    const val DEVICE_ID = "DIX_DEVICE_ID"
    const val ACCESS_JWT = "DIX_ACCESS_JWT"
    const val CANCEL_TEXT = "CANCEL_TEXT"
    const val APPROVE_TEXT = "APPROVE_TEXT"
    const val APPROVAL_REQUIRED_TEXT = "APPROVAL_REQUIRED_TEXT"
    const val USE_BIOMETRIC_TEXT = "USE_BIOMETRIC_TEXT"
}

class LineFidoLegacyDispatcher(
    private val getActivity: () -> FragmentActivity?,
) {

    suspend fun dispatch(method: String, args: Map<String, Any?>): String {
        val activity = getActivity()
            ?: throw LineFidoException.InvalidArguments("Activity unavailable")

        val serverUrl = (args[LineFidoArgKey.SERVER_URL] as? String)?.takeIf { it.isNotBlank() }
            ?: throw LineFidoException.InvalidArguments("Missing server url")
        val username = (args[LineFidoArgKey.USERNAME] as? String)?.takeIf { it.isNotBlank() }
            ?: throw LineFidoException.InvalidArguments("Missing username")

        val client = LineFidoClient(
            context = activity.applicationContext,
            serverUrl = serverUrl,
            promptStrings = FidoPromptStrings(
                title = (args[LineFidoArgKey.APPROVAL_REQUIRED_TEXT] as? String)
                    ?: "Your approval is required",
                subtitle = (args[LineFidoArgKey.APPROVE_TEXT] as? String) ?: "Approve",
                description = (args[LineFidoArgKey.USE_BIOMETRIC_TEXT] as? String)
                    ?: "Use your biometric to approve",
                negativeButton = (args[LineFidoArgKey.CANCEL_TEXT] as? String) ?: "Cancel",
            ),
        )

        return when (method) {
            LineFidoMethod.REGISTER -> {
                val displayName = (args[LineFidoArgKey.DISPLAY_NAME] as? String)
                    ?.takeIf { it.isNotBlank() } ?: username
                client.register(activity, username = username, displayName = displayName)
                    .toLegacyJsonString()
            }
            LineFidoMethod.AUTHENTICATE ->
                client.authenticate(activity, username = username).toLegacyJsonString()
            LineFidoMethod.DELETE_DEVICE -> {
                val deviceId = (args[LineFidoArgKey.DEVICE_ID] as? String)?.takeIf { it.isNotBlank() }
                    ?: throw LineFidoException.InvalidArguments("Missing deviceId")
                client.deleteDevice(activity, username = username, deviceId = deviceId)
                """{"ok":true}"""
            }
            LineFidoMethod.DELETE_ALL_DEVICES -> {
                client.deleteAllDevices(
                    activity,
                    username = username,
                    providedAccessJwt = (args[LineFidoArgKey.ACCESS_JWT] as? String)?.takeIf { it.isNotBlank() },
                    credentialId = (args[LineFidoArgKey.DEVICE_ID] as? String)?.takeIf { it.isNotBlank() },
                )
                """{"ok":true}"""
            }
            else -> throw LineFidoException.InvalidArguments("Unknown method: $method")
        }
    }
}

fun FidoCeremonyResult.toLegacyJsonString(): String = JSONObject().apply {
    put("ok", true)
    put("accessJwt", accessJwt ?: "")
    put("deviceID", credentialId ?: "")
    put("aaguid", "00000000-0000-0000-0000-000000000000")
    put("userVerified", userVerified)
    put("alreadyRegistered", alreadyRegistered)
}.toString()
