package com.suin.pincheck

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// 유튜브, 인스타에서 공유 → PinCheck로 보낸 글(링크)을 Flutter 화면에 넘김
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pending: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pincheck/share")
        channel?.setMethodCallHandler { call, result ->
            if (call.method == "takeShared") {
                result.success(pending)
                pending = null
            } else {
                result.notImplemented()
            }
        }
        // 앱이 꺼져 있을 때 공유로 켜진 경우, 화면이 준비되면 가져가도록 보관
        pending = sharedText(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        // 앱이 이미 켜져 있을 때 공유하면 바로 화면에 알림
        sharedText(intent)?.let { channel?.invokeMethod("shared", it) }
    }

    private fun sharedText(intent: Intent?): String? {
        if (intent?.action != Intent.ACTION_SEND) return null
        if (intent.type?.startsWith("text/") != true) return null
        return intent.getStringExtra(Intent.EXTRA_TEXT)
    }
}
