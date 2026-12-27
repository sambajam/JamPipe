package com.jampipe.app

import android.content.Context
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Guarda as preferências do JamPipe (idioma e filtros) no aparelho.
 *
 * Usa SharedPreferences, sem biblioteca extra e sem enviar dados para fora.
 */
object SettingsChannel {
    private const val CHANNEL = "com.jampipe.app/settings"
    private const val PREFS = "jampipe_settings"
    private const val KEY = "settings"

    fun register(engine: FlutterEngine, context: Context) {
        val prefs = context.applicationContext
            .getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "load" -> result.success(prefs.getString(KEY, null))

                    "save" -> {
                        val arguments = call.arguments as? Map<*, *> ?: emptyMap<String, Any?>()
                        val data = arguments["data"] as? String ?: ""
                        prefs.edit().putString(KEY, data).apply()
                        result.success(null)
                    }

                    else -> result.notImplemented()
                }
            }
    }
}
