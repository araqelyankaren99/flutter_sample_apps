package com.example.flutter_sample_apps.fido

import androidx.fragment.app.FragmentActivity
import com.sparsa.commonmobile.fido.LineFidoException
import com.sparsa.commonmobile.fido.LineFidoLegacyDispatcher
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class LineFidoHandler(
    getActivity: () -> FragmentActivity?,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "FLUTTER_SPARSA_PLATFORM_CHANNEL"
        private const val CODE_RED = "RED"
    }

    private val scope = CoroutineScope(Dispatchers.IO)
    private val dispatcher = LineFidoLegacyDispatcher(getActivity)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        @Suppress("UNCHECKED_CAST")
        val args = (call.arguments as? Map<String, Any?>) ?: emptyMap()
        scope.launch {
            try {
                val response = dispatcher.dispatch(call.method, args)
                withContext(Dispatchers.Main) {
                    result.success(response)
                }
            } catch (e: LineFidoException) {
                withContext(Dispatchers.Main) {
                    result.error(e.legacyChannelCode, e.message ?: e.toString(), null)
                }
            } catch (t: Throwable) {
                withContext(Dispatchers.Main) {
                    result.error(CODE_RED, t.message ?: "Unknown error", null)
                }
            }
        }
    }
}
