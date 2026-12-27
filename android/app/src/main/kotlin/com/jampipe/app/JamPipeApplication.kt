package com.jampipe.app

import android.app.Application
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor

/**
 * Guarda o motor do Flutter no processo.
 *
 * O motor é criado uma vez e reaproveitado pela Activity. Quando a tarefa do
 * app é fechada, a Activity é destruída, mas o motor (e o player) continua
 * rodando em segundo plano enquanto o PlaybackService estiver ativo.
 */
class JamPipeApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        val engine = FlutterEngine(this)
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint.createDefault(),
        )
        NewPipeChannel.register(engine, this)
        SettingsChannel.register(engine, this)
        FlutterEngineCache.getInstance().put(ENGINE_ID, engine)
    }

    companion object {
        const val ENGINE_ID = "jampipe-main"
    }
}
