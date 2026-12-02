package com.daotrongdung.music_player

import com.ryanheise.audioservice.AudioServiceFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : AudioServiceFragmentActivity() {
    private var youtubeDlChannel: YoutubeDlChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        youtubeDlChannel = YoutubeDlChannel(applicationContext).also {
            it.register(flutterEngine.dartExecutor.binaryMessenger)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        youtubeDlChannel?.dispose()
        youtubeDlChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
