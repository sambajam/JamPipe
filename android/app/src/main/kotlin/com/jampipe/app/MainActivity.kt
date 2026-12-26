package com.jampipe.app

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor: ExecutorService = Executors.newCachedThreadPool()
    private var wakeLock: PowerManager.WakeLock? = null

    /** Mantém a CPU ligada durante a reprodução, mesmo com a tela apagada. */
    private fun setAwake(enabled: Boolean) {
        if (enabled) {
            val lock = wakeLock ?: (getSystemService(Context.POWER_SERVICE) as PowerManager)
                .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "JamPipe:playback")
                .also {
                    it.setReferenceCounted(false)
                    wakeLock = it
                }
            lock.acquire(6 * 60 * 60 * 1000L)
        } else {
            wakeLock?.takeIf { it.isHeld }?.release()
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                val arguments = call.arguments as? Map<*, *> ?: emptyMap<String, Any?>()
                when (call.method) {
                    "home" -> runAsync(result) {
                        NewPipeGateway.home(arguments["kiosk"] as? String ?: "live")
                    }

                    "search" -> runAsync(result) {
                        NewPipeGateway.search(arguments["query"] as? String ?: "")
                    }

                    "extract" -> runAsync(result) {
                        NewPipeGateway.extract(arguments["url"] as? String ?: "")
                    }

                    "setAwake" -> {
                        setAwake(arguments["enabled"] as? Boolean ?: false)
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

    override fun onDestroy() {
        setAwake(false)
        executor.shutdownNow()
        super.onDestroy()
    }

    private companion object {
        const val CHANNEL = "com.jampipe.app/newpipe"
    }
}
