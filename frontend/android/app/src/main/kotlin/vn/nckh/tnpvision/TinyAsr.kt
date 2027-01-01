package vn.nckh.tnpvision

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import android.util.Log
import java.io.File
import java.util.zip.GZIPInputStream
import kotlin.concurrent.thread
import kotlin.math.log10

/**
 * Nhận giọng nói tiếng Việt ngay trên máy (tinyasr), không cần mạng, âm thanh không rời điện thoại.
 *
 * Phần tính toán nằm ở libtnp_asr.so (mã nguồn: frontend/native/tnp_asr). Mô hình là hai tệp trong
 * assets/asr do Gradle tải lúc build. Máy không có libtnp_asr.so (không phải arm64/x86_64) hoặc nạp lỗi
 * thì [coSan] trả về false và app dùng dịch vụ nhận giọng của Google như trước.
 */
object TinyAsr {
    private const val TAG = "TinyAsr"
    private const val MAU_GIAY = 16000
    private const val ASR = "asr/vi.tzf.bin"
    private const val VAD = "asr/silero_vad.onnx.bin"

    private val coThuVien: Boolean = try {
        System.loadLibrary("tnp_asr")
        true
    } catch (e: UnsatisfiedLinkError) {
        Log.w(TAG, "Không có libtnp_asr.so cho loại chip này")
        false
    }

    private val khoa = Any()
    private var bo = 0L
    private var hong = false

    @JvmStatic private external fun nap(asr: ByteArray, vad: ByteArray, luong: Int): Long
    @JvmStatic private external fun moi(bo: Long): Long
    @JvmStatic private external fun them(luot: Long, pcm: ShortArray, n: Int): Int
    @JvmStatic private external fun chu(luot: Long): String
    @JvmStatic private external fun ketThuc(luot: Long): String
    @JvmStatic private external fun xoa(luot: Long)

    val coSan: Boolean get() = coThuVien && !hong

    /** Nạp mô hình ở luồng nền để lần bấm nói đầu tiên không phải chờ. */
    fun napTruoc(context: Context) {
        if (!coSan || bo != 0L) return
        val app = context.applicationContext
        thread(name = "tnp-asr-nap") { layBo(app) }
    }

    /** Mô hình đã nạp, hoặc 0 nếu nạp lỗi. Chỉ gọi ở luồng nền. */
    private fun layBo(context: Context): Long = synchronized(khoa) {
        if (bo == 0L && !hong) {
            try {
                val t = System.currentTimeMillis()
                bo = nap(giaiNen(context, ASR), giaiNen(context, VAD), soLoiManh())
                Log.i(TAG, "Nạp mô hình xong sau ${System.currentTimeMillis() - t} ms")
            } catch (e: Exception) {
                Log.e(TAG, "Nạp mô hình lỗi", e)
                hong = true
            } catch (e: OutOfMemoryError) {
                Log.e(TAG, "Thiếu bộ nhớ để nạp mô hình", e)
                hong = true
            }
        }
        bo
    }

    private fun giaiNen(context: Context, ten: String): ByteArray {
        // 4 byte cuối của tệp gzip là kích thước gốc: cấp phát đúng một lần, không phải nhân đôi bộ đệm.
        val co = context.assets.openFd(ten).use { fd ->
            fd.createInputStream().use { s ->
                s.skip(fd.length - 4)
                (0 until 4).fold(0) { a, i -> a or (s.read() shl (8 * i)) }
            }
        }
        val ra = ByteArray(co)
        GZIPInputStream(context.assets.open(ten), 1 shl 16).use { s ->
            var i = 0
            while (i < co) {
                val n = s.read(ra, i, co - i)
                check(n > 0) { "$ten bị cụt" }
                i += n
            }
        }
        return ra
    }

    /** Số lõi nhanh (tối đa 4): trộn lõi nhanh với lõi tiết kiệm pin thường chậm hơn. */
    private fun soLoiManh(): Int {
        val suc = (0 until Runtime.getRuntime().availableProcessors()).map { i ->
            try {
                File("/sys/devices/system/cpu/cpu$i/cpu_capacity").readText().trim().toInt()
            } catch (e: Exception) {
                0
            }
        }
        val max = suc.maxOrNull() ?: 0
        return if (max == 0) 2 else suc.count { it * 10 >= max * 7 }.coerceIn(1, 4)
    }

    /** Một lần nghe. Kết quả trả về ở luồng giao diện, đúng một lần. */
    class LuotNghe(
        private val context: Context,
        private val tamThoi: (String) -> Unit,
        private val doTo: (Double) -> Unit,
        private val xong: (String) -> Unit,
        private val loi: (String) -> Unit,
    ) {
        private val giaoDien = Handler(Looper.getMainLooper())
        @Volatile private var dung = false
        @Volatile private var huy = false

        fun batDau() {
            thread(name = "tnp-asr-nghe") { chay() }
        }

        /** Ngừng thu, vẫn lấy phần đã nghe. */
        fun dungLai() {
            dung = true
        }

        /** Bỏ hẳn, không trả gì. */
        fun huyBo() {
            huy = true
        }

        /** Độ to của một đoạn thu: -50 dB (phòng yên) là 0, -12 dB (nói to sát máy) là 1. */
        private fun doToCua(dem: ShortArray, n: Int): Double {
            var tong = 0.0
            for (i in 0 until n) tong += dem[i].toDouble() * dem[i]
            val db = 10 * log10(tong / n / (32768.0 * 32768.0) + 1e-10)
            return ((db + 50) / 38).coerceIn(0.0, 1.0)
        }

        private fun tra(viec: () -> Unit) {
            giaoDien.post { if (!huy) viec() }
        }

        @SuppressLint("MissingPermission") // MainActivity đã xin quyền trước khi gọi
        private fun chay() {
            android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_URGENT_AUDIO)
            var mic: AudioRecord? = null
            var luot = 0L
            try {
                // Bộ đệm 10 giây: lúc máy bận nạp mô hình hoặc tính, tiếng nói không bị mất.
                mic = AudioRecord(
                    MediaRecorder.AudioSource.VOICE_RECOGNITION,
                    MAU_GIAY,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    MAU_GIAY * 2 * 10,
                )
                if (mic.state != AudioRecord.STATE_INITIALIZED) return tra { loi("BUSY") }
                mic.startRecording()
                if (mic.recordingState != AudioRecord.RECORDSTATE_RECORDING) return tra { loi("BUSY") }

                val b = layBo(context)
                if (b == 0L) return tra { loi("UNAVAILABLE") }
                luot = moi(b)
                val dem = ShortArray(MAU_GIAY / 10)
                var het = false
                while (!huy && !het) {
                    if (dung) mic.stop() // phần còn trong bộ đệm vẫn đọc tiếp được
                    val n = mic.read(dem, 0, dem.size)
                    if (n < 0) return tra { loi("OTHER") }
                    if (n == 0) break
                    val to = doToCua(dem, n)
                    tra { doTo(to) }
                    when (them(luot, dem, n)) {
                        1 -> chu(luot).let { c -> tra { tamThoi(c) } }
                        2 -> het = true
                    }
                }
                if (huy) return
                val c = ketThuc(luot)
                tra { xong(c) }
            } catch (e: Exception) {
                Log.e(TAG, "Nghe lỗi", e)
                tra { loi("OTHER") }
            } finally {
                mic?.release()
                if (luot != 0L) xoa(luot)
            }
        }
    }
}
