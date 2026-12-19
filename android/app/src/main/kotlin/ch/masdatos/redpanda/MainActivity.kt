package ch.masdatos.redpanda

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Native half of `red_panda/app_group` (see lib/platform/ and ios/Runner/AppDelegate.swift).
 *
 * Phase 1 (issue #21): only storage, device and link methods. Everything else answers
 * notImplemented, which Dart sees as MissingPluginException and treats as "not available"
 * (no reminders, no recording, no leave basket, no iCloud).
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "red_panda/app_group")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Notes, categories, settings: the app's private files. Widgets, tiles and
                    // services run in the same process, so there is no shared container.
                    "containerPath" -> result.success(filesDir.absolutePath)
                    // Tablet layout: the same breakpoint Android uses for large screens.
                    "isPad" -> result.success(resources.configuration.smallestScreenWidthDp >= 600)
                    "openAppSettings" -> {
                        startActivity(
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                                .setData(Uri.fromParts("package", packageName, null)),
                        )
                        result.success(null)
                    }
                    "openUrl" -> result.success(open(call.argument<String>("url")))
                    "share" -> {
                        val text = call.argument<String>("text") ?: ""
                        val send = Intent(Intent.ACTION_SEND).setType("text/plain")
                            .putExtra(Intent.EXTRA_TEXT, text)
                        startActivity(Intent.createChooser(send, null))
                        result.success(null)
                    }
                    // Nothing waiting until the Quick Settings tiles exist (phase 2).
                    "takeCompose", "takeBasket" -> result.success(false)
                    else -> result.notImplemented()
                }
            }
    }

    /** Opens http(s) links; `shortcuts://` (iOS only) has no handler and returns false. */
    private fun open(url: String?): Boolean {
        if (url == null) return false
        return try {
            startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }
}
