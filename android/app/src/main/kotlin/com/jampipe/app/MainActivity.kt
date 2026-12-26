package com.jampipe.app

import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val executor: ExecutorService = Executors.newCachedThreadPool()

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
        executor.shutdownNow()
        super.onDestroy()
    }

    private companion object {
        const val CHANNEL = "com.jampipe.app/newpipe"
    }
}
