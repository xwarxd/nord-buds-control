package dev.heymel.budctl

import java.io.ByteArrayOutputStream
import java.io.IOException

/** One decoded control frame. */
internal class Frame(val cmd: Int, val seq: Int, val payload: ByteArray)

/**
 * HeyTap/OPO control protocol (mirror of lib/protocol.dart, used by the Quick Settings tiles).
 *
 *   AA  LEN(varint)  00 00  CMD_lo CMD_hi  SEQ  PLEN_lo PLEN_hi  PAYLOAD
 */
internal object Opo {
    const val TOUCH_GET = 0x0108
    const val TOUCH_SET = 0x0401
    const val AUTH_REQ = 0x0500
    const val AUTH_RSP = 0x8500
    const val REPLY = 0x8000
    const val SLIDE = 0x0501
    const val VOICE = 0x03
    const val VOICE_ALT = 0x04

    /** What HeyMelody answered to the buds' 0x0500 request on this phone. */
    val AUTH_REPLY = byteArrayOf(0x00, 0x9f.toByte(), 0x12, 0xfb.toByte(), 0x6a)
    val TOUCH_GET_PAYLOAD = byteArrayOf(0x02, 0x03, 0x01)

    fun encode(cmd: Int, seq: Int, payload: ByteArray): ByteArray {
        val len = 7 + payload.size
        val out = ByteArrayOutputStream(len + 3)
        out.write(0xAA)
        if (len < 0x80) {
            out.write(len)
        } else {
            out.write((len and 0x7f) or 0x80)
            out.write(len shr 7)
        }
        out.write(0)
        out.write(0)
        out.write(cmd and 0xff)
        out.write((cmd shr 8) and 0xff)
        out.write(seq and 0xff)
        out.write(payload.size and 0xff)
        out.write((payload.size shr 8) and 0xff)
        out.write(payload)
        return out.toByteArray()
    }

    fun touchSet(side: Int, type: Int, action: Int) =
        byteArrayOf(0x01, side.toByte(), (type and 0xff).toByte(), ((type shr 8) and 0xff).toByte(), action.toByte())

    /** Parses a 0x8108 payload into (side << 16 | type) -> action. */
    fun parseTable(p: ByteArray): Map<Int, Int> {
        if (p.size < 2 || p[0].toInt() != 0) throw IOException("Unexpected touch table reply")
        val table = HashMap<Int, Int>()
        var i = 2
        while (i + 4 <= p.size) {
            table[(p[i].u shl 16) or (p[i + 1].u or (p[i + 2].u shl 8))] = p[i + 3].u
            i += 4
        }
        return table
    }

    fun value(table: Map<Int, Int>, side: Int, type: Int): Int? {
        table[(side shl 16) or type]?.let { return it }
        if (type == SLIDE) { // "None" is stored as separate slide-up / slide-down entries
            val up = table[(side shl 16) or 0x0502]
            val down = table[(side shl 16) or 0x0503]
            if (up == 0 && down == 0) return 0
            return up ?: down
        }
        return null
    }

    fun same(a: Int?, b: Int): Boolean =
        a == b || (a != null && (a == VOICE || a == VOICE_ALT) && (b == VOICE || b == VOICE_ALT))

    class Parser {
        private val buf = ArrayList<Int>(256)

        fun reset() = buf.clear()

        fun add(data: ByteArray): List<Frame> {
            for (b in data) buf.add(b.u)
            val out = ArrayList<Frame>()
            while (true) {
                val start = buf.indexOf(0xAA)
                if (start < 0) {
                    buf.clear()
                    break
                }
                if (start > 0) buf.subList(0, start).clear()
                if (buf.size < 2) break
                val len: Int
                val lenBytes: Int
                if (buf[1] and 0x80 == 0) {
                    len = buf[1]
                    lenBytes = 1
                } else {
                    if (buf.size < 3) break
                    len = (buf[1] and 0x7f) or (buf[2] shl 7)
                    lenBytes = 2
                }
                if (len < 7) {
                    buf.removeAt(0)
                    continue
                }
                val total = 1 + lenBytes + len
                if (buf.size < total) break
                val o = 1 + lenBytes
                val cmd = buf[o + 2] or (buf[o + 3] shl 8)
                val seq = buf[o + 4]
                val plen = buf[o + 5] or (buf[o + 6] shl 8)
                if (plen != total - (o + 7)) {
                    buf.removeAt(0)
                    continue
                }
                val payload = ByteArray(plen) { buf[o + 7 + it].toByte() }
                out.add(Frame(cmd, seq, payload))
                buf.subList(0, total).clear()
            }
            return out
        }
    }
}

internal val Byte.u: Int get() = toInt() and 0xff
