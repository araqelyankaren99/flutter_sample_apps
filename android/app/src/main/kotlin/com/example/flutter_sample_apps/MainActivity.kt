package com.example.flutter_sample_apps

import androidx.annotation.NonNull
import com.example.flutter_sample_apps.fido.LineFidoHandler
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterFragmentActivity() {

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LineFidoHandler.CHANNEL,
        ).setMethodCallHandler(
            LineFidoHandler(
                getActivity = { this@MainActivity },
            ),
        )
    }
}
