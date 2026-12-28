package dev.heymel.budctl

import android.content.ComponentName
import android.content.Context
import android.service.quicksettings.TileService
import org.json.JSONArray
import java.io.IOException

/**
 * Native copy of the presets (pushed from Flutter via "syncState") and the logic to apply one.
 * Used by the Quick Settings tiles so they work without starting the Flutter UI.
 */
internal object PresetEngine {
    private const val PREFS = "budctl_native"

    /** values: (side, type, action). icon: shape id, e.g. "circle", "star". */
    class Preset(val name: String, val icon: String?, val values: List<Triple<Int, Int, Int>>)

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun saveState(ctx: Context, presetsJson: String?, address: String?, deviceName: String?, active: String?, hasActive: Boolean) {
        prefs(ctx).edit().apply {
            if (presetsJson != null) putString("presets", presetsJson)
            if (address != null) putString("address", address)
            if (deviceName != null) putString("deviceName", deviceName)
            if (hasActive) {
                if (active == null) remove("active") else putString("active", active)
            }
        }.apply()
    }

    fun address(ctx: Context): String? = prefs(ctx).getString("address", null)
    fun active(ctx: Context): String? = prefs(ctx).getString("active", null)

    private fun setActive(ctx: Context, name: String?) {
        prefs(ctx).edit().apply { if (name == null) remove("active") else putString("active", name) }.apply()
    }

    fun presets(ctx: Context): List<Preset> {
        val raw = prefs(ctx).getString("presets", null) ?: return emptyList()
        return try {
            val arr = JSONArray(raw)
            (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                val v = o.getJSONObject("values")
                val values = v.keys().asSequence().mapNotNull { k ->
                    val parts = k.split(":")
                    if (parts.size != 2) null
                    else Triple(parts[0].toInt(), parts[1].toInt(), v.getInt(k))
                }.toList()
                Preset(o.getString("name"), if (o.has("icon")) o.getString("icon") else null, values)
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private val applyLock = Any()

    /** Applies [p]; returns how many gestures the buds rejected. Throws IOException if unreachable. */
    fun apply(ctx: Context, p: Preset): Int = synchronized(applyLock) {
        val address = address(ctx) ?: throw IOException("Open the app once to pick your earbuds")
        BudsLink.acquire(ctx, address)
        try {
            val table = Opo.parseTable(BudsLink.request(Opo.TOUCH_GET, Opo.TOUCH_GET_PAYLOAD).payload)
            var rejected = 0
            for ((side, type, action) in p.values) {
                if (Opo.same(Opo.value(table, side, type), action)) continue
                val ok = set(side, type, action) || (action == Opo.VOICE && set(side, type, Opo.VOICE_ALT))
                if (!ok) rejected++
            }
            setActive(ctx, p.name)
            rejected
        } finally {
            BudsLink.release()
            BudsLink.onChanged?.invoke()
        }
    }

    private fun set(side: Int, type: Int, action: Int): Boolean {
        val r = BudsLink.request(Opo.TOUCH_SET, Opo.touchSet(side, type, action))
        return r.payload.isNotEmpty() && r.payload[0].toInt() == 0
    }

    fun refreshTiles(ctx: Context) {
        for (cls in PresetTiles.ALL) {
            try {
                TileService.requestListeningState(ctx, ComponentName(ctx, cls))
            } catch (_: Exception) {
            }
        }
    }
}
