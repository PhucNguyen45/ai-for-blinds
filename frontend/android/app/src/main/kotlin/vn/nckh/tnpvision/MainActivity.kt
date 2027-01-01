package vn.nckh.tnpvision

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.view.KeyEvent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/**
 * Những việc phía Android mà Flutter không tự làm được:
 * 1. Nút âm lượng = nút chụp (màn hình chính) / nút nói (màn hình Hỏi). Chỉ giữ nút lại khi
 *    Flutter đang lắng nghe (volumeSink khác null); ở màn hình khác nút chỉnh âm lượng bình thường.
 * 2. Mở trang cài đặt giọng đọc (TTS) của hệ thống khi máy thiếu giọng tiếng Việt.
 * 3. Nhận giọng nói tiếng Việt: mặc định ngay trên máy (TinyAsr.kt, không cần mạng); máy không chạy được
 *    hoặc người dùng chọn Google thì dùng dịch vụ có sẵn của Android (SpeechRecognizer).
 */
class MainActivity : FlutterActivity() {
    private var volumeSink: EventChannel.EventSink? = null

    private var recognizer: SpeechRecognizer? = null
    private var sttPending: MethodChannel.Result? = null
    private var sttPartials: EventChannel.EventSink? = null
    private var sttLevels: EventChannel.EventSink? = null
    private var waitingMic: MethodChannel.Result? = null
    private var waitingLang = "vi-VN"
    private var waitingTrenMay = false
    private var waitingPermission: MethodChannel.Result? = null
    private var luotNghe: TinyAsr.LuotNghe? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        EventChannel(messenger, "vn.nckh.tnpvision/volume_keys").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    volumeSink = events
                }

                override fun onCancel(arguments: Any?) {
                    volumeSink = null
                }
            },
        )

        MethodChannel(messenger, "vn.nckh.tnpvision/system").setMethodCallHandler { call, result ->
            when (call.method) {
                "openTtsSettings" -> {
                    try {
                        startActivity(Intent("com.android.settings.TTS_SETTINGS").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("UNAVAILABLE", e.message, null)
                    }
                }
                "keepAwake" -> {
                    if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, "vn.nckh.tnpvision/stt_partial").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    sttPartials = events
                }

                override fun onCancel(arguments: Any?) {
                    sttPartials = null
                }
            },
        )

        // Độ to của giọng nói, 0 tới 1, chỉ để vẽ quả cầu trên màn hình Hỏi.
        EventChannel(messenger, "vn.nckh.tnpvision/stt_level").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    sttLevels = events
                }

                override fun onCancel(arguments: Any?) {
                    sttLevels = null
                }
            },
        )

        MethodChannel(messenger, "vn.nckh.tnpvision/stt").setMethodCallHandler { call, result ->
            when (call.method) {
                "available" -> {
                    val trenMay = call.argument<Boolean>("trenMay") == true && TinyAsr.coSan
                    if (trenMay) TinyAsr.napTruoc(this)
                    result.success(trenMay || SpeechRecognizer.isRecognitionAvailable(this))
                }
                "hasPermission" -> result.success(coQuyenMicro())
                "askPermission" -> when {
                    coQuyenMicro() -> result.success(true)
                    waitingMic != null || waitingPermission != null -> result.success(false)
                    else -> {
                        waitingPermission = result
                        requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQ_MIC)
                    }
                }
                "listen" -> listen(
                    result,
                    call.argument<String>("lang") ?: "vi-VN",
                    call.argument<Boolean>("trenMay") == true,
                )
                "stop" -> {
                    // Dừng thu âm, vẫn trả về phần đã nghe được.
                    luotNghe?.dungLai() ?: recognizer?.stopListening()
                    result.success(null)
                }
                "cancel" -> {
                    luotNghe?.huyBo() ?: recognizer?.cancel()
                    luotNghe = null
                    waitingMic?.success(null)
                    waitingMic = null
                    finishStt { it.success(null) }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun listen(result: MethodChannel.Result, lang: String, trenMay: Boolean) {
        if (sttPending != null || waitingMic != null) {
            result.error("BUSY", "Đang nghe", null)
            return
        }
        if (!(trenMay && TinyAsr.coSan) && !SpeechRecognizer.isRecognitionAvailable(this)) {
            result.error("UNAVAILABLE", "Máy không có dịch vụ nhận giọng nói", null)
            return
        }
        if (!coQuyenMicro()) {
            waitingMic = result
            waitingLang = lang
            waitingTrenMay = trenMay
            requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQ_MIC)
            return
        }
        startStt(result, lang, trenMay)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != REQ_MIC) return
        val duoc = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        waitingPermission?.success(duoc)
        waitingPermission = null
        val r = waitingMic ?: return
        waitingMic = null
        if (duoc) {
            startStt(r, waitingLang, waitingTrenMay)
        } else {
            r.error("PERMISSION", "Chưa được phép dùng micro", null)
        }
    }

    private fun coQuyenMicro() = Build.VERSION.SDK_INT < 23 ||
        checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    private fun startStt(result: MethodChannel.Result, lang: String, trenMay: Boolean) {
        sttPending = result
        if (trenMay && TinyAsr.coSan) ngheTrenMay(lang) else ngheGoogle(lang)
    }

    private fun ngheTrenMay(lang: String) {
        luotNghe = TinyAsr.LuotNghe(
            applicationContext,
            tamThoi = { sttPartials?.success(it) },
            doTo = { sttLevels?.success(it) },
            xong = { text ->
                luotNghe = null
                finishStt { it.success(text) }
            },
            loi = { ma ->
                luotNghe = null
                if (ma == "UNAVAILABLE" && SpeechRecognizer.isRecognitionAvailable(this)) {
                    ngheGoogle(lang) // nạp mô hình lỗi: lần này và các lần sau dùng Google
                } else {
                    finishStt { it.error(ma, null, null) }
                }
            },
        ).also { it.batDau() }
    }

    private fun ngheGoogle(lang: String) {
        val rec = recognizer ?: SpeechRecognizer.createSpeechRecognizer(this).also { recognizer = it }
        rec.setRecognitionListener(object : RecognitionListener {
            override fun onResults(results: Bundle?) {
                val text = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull() ?: ""
                finishStt { it.success(text) }
            }

            override fun onPartialResults(partialResults: Bundle?) {
                val text = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()
                if (!text.isNullOrBlank()) sttPartials?.success(text)
            }

            // Mã lỗi của Android (1 mạng chậm, 2 mạng, 6 im lặng, 7 không khớp, 9 quyền, 12-13 ngôn ngữ...)
            override fun onError(error: Int) = finishStt { it.error(error.toString(), null, null) }

            override fun onReadyForSpeech(params: Bundle?) {}
            override fun onBeginningOfSpeech() {}
            // Google báo khoảng -2 (im lặng) tới 10 (nói to).
            override fun onRmsChanged(rmsdB: Float) {
                sttLevels?.success(((rmsdB + 2) / 12).coerceIn(0f, 1f).toDouble())
            }
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEndOfSpeech() {}
            override fun onEvent(eventType: Int, params: Bundle?) {}
        })
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, lang)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, lang)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, packageName)
        }
        rec.startListening(intent)
    }

    /** Trả kết quả đúng một lần (Android có thể gọi onError sau onResults khi huỷ). */
    private fun finishStt(block: (MethodChannel.Result) -> Unit) {
        val r = sttPending ?: return
        sttPending = null
        block(r)
    }

    override fun onDestroy() {
        luotNghe?.huyBo()
        luotNghe = null
        recognizer?.destroy()
        recognizer = null
        super.onDestroy()
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent): Boolean {
        val sink = volumeSink
        val isVolume = keyCode == KeyEvent.KEYCODE_VOLUME_DOWN || keyCode == KeyEvent.KEYCODE_VOLUME_UP
        if (sink != null && isVolume) {
            // Giữ nút lâu chỉ tính một lần, tránh chụp liên tục.
            if (event.repeatCount == 0) {
                sink.success(if (keyCode == KeyEvent.KEYCODE_VOLUME_UP) "up" else "down")
            }
            return true
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onKeyUp(keyCode: Int, event: KeyEvent): Boolean {
        val isVolume = keyCode == KeyEvent.KEYCODE_VOLUME_DOWN || keyCode == KeyEvent.KEYCODE_VOLUME_UP
        if (volumeSink != null && isVolume) return true
        return super.onKeyUp(keyCode, event)
    }

    private companion object {
        const val REQ_MIC = 4201
    }
}
