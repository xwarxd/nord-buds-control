package dev.heymel.budctl

import android.Manifest
import android.annotation.SuppressLint
import android.app.StatusBarManager
import android.bluetooth.BluetoothManager
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/**
 * Bridge between Flutter and [BudsLink]. Protocol logic for the UI lives in Dart (lib/protocol.dart).
 *
 * Methods ("budctl/bt"): ensurePermission, bondedDevices, connect{address}, write{data}, disconnect,
 *                        syncState{presets,address,deviceName,active,hasActive}, requestAddTile{index,label}
 * Events  ("budctl/events"): {t:"data", d:ByteArray} | {t:"closed"} | {t:"changed"}
 */
class MainActivity : FlutterActivity() {
    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()
    private var sink: EventChannel.EventSink? = null
    private var pendingPermission: MethodChannel.Result? = null
    @Volatile private var flutterHolds = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        EventChannel(messenger, "budctl/events").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                sink = events
            }

            override fun onCancel(arguments: Any?) {
                sink = null
            }
        })
        BudsLink.onData = { chunk -> main.post { sink?.success(mapOf("t" to "data", "d" to chunk)) } }
        BudsLink.onClosed = {
            flutterHolds = false
            main.post { sink?.success(mapOf("t" to "closed")) }
        }
        BudsLink.onChanged = { main.post { sink?.success(mapOf("t" to "changed")) } }

        MethodChannel(messenger, "budctl/bt").setMethodCallHandler { call, result ->
            when (call.method) {
                "ensurePermission" -> ensurePermission(result)
                "bondedDevices" -> bondedDevices(result)
                "connect" -> {
                    val address = call.argument<String>("address")!!
                    io.execute {
                        try {
                            if (flutterHolds) {
                                flutterHolds = false
                                BudsLink.release()
                            }
                            BudsLink.acquire(applicationContext, address)
                            flutterHolds = true
                            main.post { result.success(true) }
                        } catch (e: Exception) {
                            main.post { result.error("connect", e.message ?: "Connection failed", null) }
                        }
                    }
                }
                "write" -> {
                    val data = call.argument<ByteArray>("data")!!
                    io.execute {
                        try {
                            BudsLink.write(data)
                            main.post { result.success(null) }
                        } catch (e: Exception) {
                            main.post { result.error("write", e.message, null) }
                        }
                    }
                }
                "disconnect" -> io.execute {
                    if (flutterHolds) {
                        flutterHolds = false
                        BudsLink.release()
                    }
                    main.post { result.success(null) }
                }
                "syncState" -> {
                    PresetEngine.saveState(
                        applicationContext,
                        call.argument<String>("presets"),
                        call.argument<String>("address"),
                        call.argument<String>("deviceName"),
                        call.argument<String>("active"),
                        call.argument<Boolean>("hasActive") ?: false,
                    )
                    PresetEngine.refreshTiles(applicationContext)
                    result.success(null)
                }
                "requestAddTile" -> requestAddTile(call.argument<Int>("index")!!, call.argument<String>("label")!!, result)
                else -> result.notImplemented()
            }
        }
    }

    private fun hasPermission(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED

    private fun ensurePermission(result: MethodChannel.Result) {
        if (hasPermission()) {
            result.success(true)
            return
        }
        pendingPermission?.success(false)
        pendingPermission = result
        requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT), PERMISSION_REQUEST)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == PERMISSION_REQUEST) {
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermission?.success(granted)
            pendingPermission = null
        }
    }

    @SuppressLint("MissingPermission")
    private fun bondedDevices(result: MethodChannel.Result) {
        if (!hasPermission()) {
            result.error("perm", "Bluetooth permission not granted", null)
            return
        }
        val adapter = (getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter
        if (adapter == null) {
            result.error("nobt", "This phone has no Bluetooth adapter", null)
            return
        }
        result.success(adapter.bondedDevices.map { mapOf("name" to (it.name ?: it.address), "address" to it.address) })
    }

    /** Android 13+: ask the system to add one of our tiles to Quick Settings. */
    private fun requestAddTile(index: Int, label: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.error("unsupported", "Needs Android 13+", null)
            return
        }
        val cls = PresetTiles.ALL.getOrNull(index)
        if (cls == null) {
            result.error("index", "No tile $index", null)
            return
        }
        val sbm = getSystemService(StatusBarManager::class.java)
        sbm.requestAddTileService(
            ComponentName(this, cls),
            label,
            Icon.createWithResource(this, R.drawable.ic_tile_buds),
            mainExecutor,
        ) { code -> result.success(code) }
    }

    override fun onDestroy() {
        if (flutterHolds) {
            flutterHolds = false
            io.execute { BudsLink.release() }
        }
        BudsLink.onData = null
        BudsLink.onClosed = null
        BudsLink.onChanged = null
        super.onDestroy()
    }

    companion object {
        private const val PERMISSION_REQUEST = 4201
    }
}
