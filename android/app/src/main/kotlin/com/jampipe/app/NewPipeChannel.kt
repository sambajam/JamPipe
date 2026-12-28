package com.jampipe.app

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Canal do Flutter com o extrator nativo (NewPipe Extractor).
 *
 * Fica no processo do aplicativo, não na Activity, porque o motor do Flutter
 * continua vivo em segundo plano quando a tela do app é fechada.
 */
object NewPipeChannel {
    private const val CHANNEL = "com.jampipe.app/newpipe"

    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor: ExecutorService = Executors.newCachedThreadPool()
    private var wakeLock: PowerManager.WakeLock? = null

    /** Mantém a CPU ligada e o app em primeiro plano durante a reprodução. */
    private fun setPlaying(context: Context, enabled: Boolean) {
        val app = context.applicationContext
        if (enabled) {
            val lock = wakeLock ?: (app.getSystemService(Context.POWER_SERVICE) as PowerManager)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "JamPipe:playback")
                .also {
                    it.setReferenceCounted(false)
                    wakeLock = it
                }
            lock.acquire(6 * 60 * 60 * 1000L)
            PlaybackService.start(app)
        } else {
            wakeLock?.takeIf { it.isHeld }?.release()
            PlaybackService.stop(app)
        }
    }

    fun register(engine: FlutterEngine, context: Context) {
        val app = context.applicationContext
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                val arguments = call.arguments as? Map<*, *> ?: emptyMap<String, Any?>()
                when (call.method) {
                    "home" -> runAsync(result) {
                        NewPipeGateway.home(arguments["kiosk"] as? String ?: "live")
                    }

                    "search" -> runAsync(result) {
                        NewPipeGateway.search(
                            arguments["query"] as? String ?: "",
                            arguments["page"] as? String,
                            arguments["language"] as? String,
                            arguments["region"] as? String,
                        )
                    }

                    "extract" -> runAsync(result) {
                        NewPipeGateway.extract(arguments["url"] as? String ?: "")
                    }

                    "setAwake" -> {
                        // Aceita {"enabled": true/false} e também um booleano direto.
                        val enabled = (arguments["enabled"] as? Boolean)
                            ?: (call.arguments as? Boolean)
                            ?: false
                        setPlaying(app, enabled)
                        result.success(null)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    /** Extração faz rede; por isso roda fora da thread principal e devolve na thread principal. */
    private fun runAsync(result: MethodChannel.Result, work: () -> Any?) {
        executor.execute {
            try {
                val value = work()
                mainHandler.post { result.success(value) }
            } catch (error: Throwable) {
                mainHandler.post {
                    result.error(
                        "JAMPIPE_ERROR",
                        error.message ?: error.javaClass.simpleName,
                        null,
                    )
                }
            }
        }
    }
}
