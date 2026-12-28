package dev.heymel.budctl

import android.annotation.SuppressLint
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.Context
import java.io.IOException
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/**
 * The single RFCOMM link to the earbuds, shared by the Flutter UI and the Quick Settings tiles.
 * The buds accept only one control connection, so everything in the app goes through here.
 * Reference counted: the socket closes when the last holder releases it.
 */
@SuppressLint("MissingPermission")
internal object BudsLink {
    private val OPO_UUID: UUID = UUID.fromString("0000079a-d102-11e1-9b23-00025b00a5a5")

    @Volatile private var socket: BluetoothSocket? = null
    private var holders = 0
    private val writeLock = Any()
    private val parser = Opo.Parser()
    private val waiters = ConcurrentHashMap<Int, LinkedBlockingQueue<Frame>>()
    private val seqLock = Any()
    private var seq = 0xC0 // native requests use 0xC1..0xFE; Dart uses 0x01..0xBF

    /** Raw bytes for the Flutter side (called on the reader thread). */
    @Volatile var onData: ((ByteArray) -> Unit)? = null
    /** The link dropped unexpectedly. */
    @Volatile var onClosed: (() -> Unit)? = null
    /** A tile changed the buds' settings; the UI should re-read them. */
    @Volatile var onChanged: (() -> Unit)? = null

    val isOpen: Boolean get() = socket != null

    @Synchronized
    fun acquire(ctx: Context, address: String) {
        if (socket == null) open(ctx, address)
        holders++
    }

    @Synchronized
    fun release() {
        if (holders > 0) holders--
        if (holders == 0) closeSocket()
    }

    private fun open(ctx: Context, address: String) {
        val adapter = (ctx.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter
        if (adapter == null || !adapter.isEnabled) throw IOException("Bluetooth is off")
        val device = adapter.getRemoteDevice(address)
        var last: Exception? = null
        for (secure in listOf(true, false)) {
            var s: BluetoothSocket? = null
            try {
                s = if (secure) device.createRfcommSocketToServiceRecord(OPO_UUID)
                else device.createInsecureRfcommSocketToServiceRecord(OPO_UUID)
                s.connect()
                synchronized(parser) { parser.reset() }
                socket = s
                startReader(s)
                return
            } catch (e: Exception) {
                last = e
                try {
                    s?.close()
                } catch (_: Exception) {
                }
            }
        }
        throw IOException(last?.message ?: "Connection failed", last)
    }

    private fun startReader(s: BluetoothSocket) {
        thread(isDaemon = true, name = "budctl-reader") {
            val buf = ByteArray(2048)
            try {
                val input = s.inputStream
                while (true) {
                    val n = input.read(buf)
                    if (n < 0) break
                    if (n == 0) continue
                    val chunk = buf.copyOf(n)
                    onData?.invoke(chunk)
                    val frames = synchronized(parser) { parser.add(chunk) }
                    for (f in frames) handle(f)
                }
            } catch (_: IOException) {
            }
            val dropped = synchronized(this) {
                if (socket === s) {
                    socket = null
                    holders = 0
                    true
                } else {
                    false
                }
            }
            if (dropped) onClosed?.invoke()
        }
    }

    private fun handle(f: Frame) {
        if (f.cmd == Opo.AUTH_REQ) {
            try {
                write(Opo.encode(Opo.AUTH_RSP, f.seq, Opo.AUTH_REPLY))
            } catch (_: IOException) {
            }
            return
        }
        waiters[key(f.cmd, f.seq)]?.offer(f)
    }

    fun write(data: ByteArray) {
        synchronized(writeLock) {
            val s = socket ?: throw IOException("Not connected")
            s.outputStream.write(data)
            s.outputStream.flush()
        }
    }

    /** Blocking request/response for native callers (tiles). */
    fun request(cmd: Int, payload: ByteArray, timeoutMs: Long = 3000): Frame {
        val sq = synchronized(seqLock) {
            seq = if (seq >= 0xFE) 0xC1 else seq + 1
            seq
        }
        val k = key(cmd or Opo.REPLY, sq)
        val q = LinkedBlockingQueue<Frame>()
        waiters[k] = q
        try {
            write(Opo.encode(cmd, sq, payload))
            return q.poll(timeoutMs, TimeUnit.MILLISECONDS) ?: throw IOException("No reply from the buds")
        } finally {
            waiters.remove(k)
        }
    }

    private fun key(cmd: Int, seq: Int) = (cmd shl 8) or seq

    private fun closeSocket() {
        val s = socket
        socket = null
        try {
            s?.close()
        } catch (_: Exception) {
        }
    }
}
