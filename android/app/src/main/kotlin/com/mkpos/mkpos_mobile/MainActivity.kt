package com.mkpos.mkpos_mobile

import android.os.Build
import android.os.Bundle
import android.webkit.WebView
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var network: NetworkEvents? = null
    private var printer: PrinterBridge? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        WebView.enableSlowWholeDocumentDraw()
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Flutter paints the final frame at the same coordinates. Avoid an OEM exit zoom.
            splashScreen.setOnExitAnimationListener { it.remove() }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        network = NetworkEvents(this, flutterEngine.dartExecutor.binaryMessenger)
        printer = PrinterBridge(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        if (printer?.permissionResult(code) != true) {
            super.onRequestPermissionsResult(code, permissions, results)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        network?.close()
        network = null
        printer?.close()
        printer = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
