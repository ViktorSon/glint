package io.github.orphytype.glint

import android.app.Application
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

class GlintApp : Application() {
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onCreate() {
        super.onCreate()
        System.loadLibrary("glint")
        nativeInitAndroidContext(this)
    }

    fun haptic(durationMs: Int, amplitude: Int) {
        try {
            val vib = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                vm?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            }
            if (vib != null && vib.hasVibrator()) {
                val ms = durationMs.coerceIn(1, 150).toLong()
                val amp = amplitude.coerceIn(1, 255)
                vib.vibrate(VibrationEffect.createOneShot(ms, amp))
            }
        } catch (_: Throwable) {
        }
    }

    fun mediaUpdateTrack(title: String, artist: String, album: String, durationMs: Long) {
        GlintMediaService.cachedTitle = title
        GlintMediaService.cachedArtist = artist
        GlintMediaService.cachedAlbum = album
        GlintMediaService.cachedDurationMs = durationMs.coerceAtLeast(0L)
        GlintMediaService.cachedCover = null
        syncMediaService(startIfStopped = true)
    }

    fun mediaUpdateCover(coverPng: ByteArray) {
        val bmp = GlintMediaService.decodeCover(coverPng) ?: return
        GlintMediaService.cachedCover = bmp
        syncMediaService(startIfStopped = false)
    }

    fun mediaUpdateState(playing: Boolean, positionMs: Long, canNext: Boolean) {
        GlintMediaService.cachedPlaying = playing
        GlintMediaService.cachedPositionMs = positionMs.coerceAtLeast(0L)
        GlintMediaService.cachedCanNext = canNext
        syncMediaService(startIfStopped = playing && GlintMediaService.cachedTitle.isNotEmpty())
    }

    fun mediaClear() {
        GlintMediaService.cachedTitle = ""
        GlintMediaService.cachedArtist = ""
        GlintMediaService.cachedAlbum = ""
        GlintMediaService.cachedDurationMs = 0L
        GlintMediaService.cachedCover = null
        GlintMediaService.cachedPlaying = false
        GlintMediaService.cachedPositionMs = 0L
        mainHandler.post {
            GlintMediaService.instance?.stopMedia()
        }
    }

    private fun syncMediaService(startIfStopped: Boolean) {
        mainHandler.post {
            val svc = GlintMediaService.instance
            if (svc != null) {
                svc.applyCurrent()
            } else if (startIfStopped) {
                try {
                    val intent = Intent(this, GlintMediaService::class.java)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        startForegroundService(intent)
                    } else {
                        startService(intent)
                    }
                } catch (_: Throwable) {
                }
            }
        }
    }

    private external fun nativeInitAndroidContext(context: Context)
}
