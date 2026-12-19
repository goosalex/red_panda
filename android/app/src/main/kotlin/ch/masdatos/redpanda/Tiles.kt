package ch.masdatos.redpanda

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.service.quicksettings.TileService

/**
 * Quick Settings tiles, Android's Control Centre controls (ios/RedPandaControls/Controls.swift).
 * A tap opens Red Panda with a request that Dart takes through `takeCompose` / `takeBasket`.
 * Voice note gets its tile with the recorder (phase 5 of issue #21).
 */
abstract class OpenAppTile(private val action: String) : TileService() {
    override fun onClick() {
        val open = PendingIntent.getActivity(
            this,
            action.hashCode(),
            Intent(this, MainActivity::class.java)
                .setAction(action)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        // From the lock screen, Android asks to unlock first, then opens the app.
        unlockAndRun { startActivityAndCollapse(open) }
    }
}

class TextNoteTile : OpenAppTile(Requests.ACTION_COMPOSE)

class BasketTile : OpenAppTile(Requests.ACTION_BASKET)

/** Requests from tiles, launcher shortcuts and the share sheet, waiting for Dart to take them. */
object Requests {
    const val ACTION_COMPOSE = "ch.masdatos.redpanda.action.COMPOSE"
    const val ACTION_BASKET = "ch.masdatos.redpanda.action.BASKET"

    var compose = false
    var basket = false
    var shared: Map<String, String?>? = null

    /** Takes in what [intent] asks for; true when Dart should be pinged. */
    fun take(intent: Intent?): Boolean {
        when (intent?.action) {
            ACTION_COMPOSE -> compose = true
            ACTION_BASKET -> basket = true
            Intent.ACTION_SEND -> {
                val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString() ?: return false
                shared = mapOf("text" to text, "subject" to intent.getStringExtra(Intent.EXTRA_SUBJECT))
            }
            else -> return false
        }
        // Handled once: a configuration change re-delivers the same intent.
        intent.action = Intent.ACTION_MAIN
        return true
    }

    fun tileComponent(context: Context, tile: String?): ComponentName? = when (tile) {
        "text" -> ComponentName(context, TextNoteTile::class.java)
        "basket" -> ComponentName(context, BasketTile::class.java)
        else -> null
    }
}
