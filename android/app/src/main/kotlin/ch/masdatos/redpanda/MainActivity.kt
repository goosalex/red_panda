package ch.masdatos.redpanda

import android.app.StatusBarManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Native half of `red_panda/app_group` (see lib/platform/ and ios/Runner/AppDelegate.swift)
 * and of `red_panda/motion`.
 *
 * Methods not answered here (reminders, recording, leave basket, iCloud: later phases of
 * issue #21) answer notImplemented, which Dart sees as MissingPluginException and treats
 * as "not available".
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Cold start from a tile, shortcut or share: Dart takes it once it has loaded.
        Requests.take(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        // Already running: tell Dart a request is waiting (as iOS pings 'compose').
        if (Requests.take(intent)) channel?.invokeMethod("compose", null)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        EventChannel(messenger, "red_panda/motion").setStreamHandler(MotionStreamHandler(this))
        channel = MethodChannel(messenger, "red_panda/app_group").apply {
            setMethodCallHandler { call, result ->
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
                        val send = Intent(Intent.ACTION_SEND).setType("text/plain")
                            .putExtra(Intent.EXTRA_TEXT, call.argument<String>("text") ?: "")
                        startActivity(Intent.createChooser(send, null))
                        result.success(null)
                    }
                    "takeCompose" -> result.success(Requests.compose.also { Requests.compose = false })
                    "takeBasket" -> result.success(Requests.basket.also { Requests.basket = false })
                    "takeShared" -> result.success(Requests.shared.also { Requests.shared = null })
                    "addTile" -> {
                        addTile(call.argument<String>("tile"))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    /** System dialog "Add tile to Quick Settings?"; Android ignores repeated asks after a refusal. */
    private fun addTile(tile: String?) {
        val component = Requests.tileComponent(this, tile) ?: return
        val (label, icon) = when (tile) {
            "text" -> R.string.tile_text_note to R.drawable.ic_redpanda_note
            else -> R.string.tile_basket to R.drawable.ic_redpanda_basket
        }
        getSystemService(StatusBarManager::class.java).requestAddTileService(
            component,
            getString(label),
            Icon.createWithResource(this, icon),
            mainExecutor,
        ) {}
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
