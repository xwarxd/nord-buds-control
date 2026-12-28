package dev.heymel.budctl

import android.Manifest
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import kotlin.concurrent.thread

object PresetTiles {
    val ALL = listOf(CycleTile::class.java)

    /** Shape id (stored with each preset) -> tile icon. */
    fun iconRes(shape: String?): Int = when (shape) {
        "circle" -> R.drawable.ic_shape_circle
        "square" -> R.drawable.ic_shape_square
        "triangle" -> R.drawable.ic_shape_triangle
        "diamond" -> R.drawable.ic_shape_diamond
        "pentagon" -> R.drawable.ic_shape_pentagon
        "hexagon" -> R.drawable.ic_shape_hexagon
        "star" -> R.drawable.ic_shape_star
        "plus" -> R.drawable.ic_shape_plus
        else -> R.drawable.ic_tile_buds
    }
}

/**
 * The one Quick Settings tile. Each tap loads the next preset (in Presets-tab order).
 * Label + icon show the active preset (its shape); the subtitle shows what comes next.
 */
class CycleTile : TileService() {
    private val main = Handler(Looper.getMainLooper())
    @Volatile private var status: String? = null
    @Volatile private var working = false

    override fun onStartListening() {
        super.onStartListening()
        render()
    }

    override fun onStopListening() {
        super.onStopListening()
        if (!working) status = null
    }

    override fun onClick() {
        super.onClick()
        if (working) return
        val presets = PresetEngine.presets(this)
        val target = next(presets)
        when {
            target == null -> status = "No presets"
            !hasPermission() -> status = "Open app first"
            else -> {
                working = true
                status = "Loading ${target.name}…"
                render(preview = target)
                val ctx = applicationContext
                thread(isDaemon = true, name = "budctl-tile") {
                    val msg = try {
                        val rejected = PresetEngine.apply(ctx, target)
                        if (rejected == 0) null else "$rejected change(s) rejected"
                    } catch (_: Exception) {
                        "Can't reach buds"
                    }
                    main.post {
                        working = false
                        status = msg
                        render()
                    }
                }
                return
            }
        }
        render()
    }

    private fun next(presets: List<PresetEngine.Preset>): PresetEngine.Preset? {
        if (presets.isEmpty()) return null
        val i = presets.indexOfFirst { it.name == PresetEngine.active(this) }
        return presets[(i + 1) % presets.size]
    }

    private fun hasPermission(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED

    /** [preview] shows the preset being loaded before the buds confirm it. */
    private fun render(preview: PresetEngine.Preset? = null) {
        val tile = qsTile ?: return
        val presets = PresetEngine.presets(this)
        val activeName = PresetEngine.active(this)
        val shown = preview ?: presets.firstOrNull { it.name == activeName }
        tile.label = shown?.name ?: if (presets.isEmpty()) "Buds presets" else "Buds: custom"
        tile.icon = Icon.createWithResource(this, PresetTiles.iconRes(shown?.icon))
        tile.state = when {
            presets.isEmpty() -> Tile.STATE_UNAVAILABLE
            shown != null -> Tile.STATE_ACTIVE
            else -> Tile.STATE_INACTIVE
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            tile.subtitle = status ?: when {
                presets.isEmpty() -> "Save one in the app"
                presets.size == 1 && shown != null -> "Only preset"
                else -> "Next: ${next(presets)?.name}"
            }
        }
        tile.updateTile()
    }
}
