package io.github.orphytype.glint

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadata
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.IBinder
import android.os.SystemClock

/**
 * Foreground playback service exposing Glint to Android's system media controls
 * (notification shade, lockscreen player, Quick Settings, and Bluetooth/headset buttons).
 */
class GlintMediaService : Service() {

    private var mediaSession: MediaSession? = null

    override fun onCreate() {
        super.onCreate()
        ensureChannel()
        val session = MediaSession(this, "GlintMediaSession")
        session.setCallback(object : MediaSession.Callback() {
            override fun onPlay() = nativeOnCommand(CMD_PLAY, 0L)
            override fun onPause() = nativeOnCommand(CMD_PAUSE, 0L)
            override fun onSkipToNext() = nativeOnCommand(CMD_NEXT, 0L)
            override fun onSkipToPrevious() = nativeOnCommand(CMD_PREV, 0L)
            override fun onStop() = nativeOnCommand(CMD_STOP, 0L)
            override fun onSeekTo(pos: Long) = nativeOnCommand(CMD_SEEK, pos.coerceAtLeast(0L))
        })
        session.isActive = true
        mediaSession = session
        instance = this
        applyCurrent()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_PLAY -> nativeOnCommand(CMD_PLAY, 0L)
            ACTION_PAUSE -> nativeOnCommand(CMD_PAUSE, 0L)
            ACTION_NEXT -> nativeOnCommand(CMD_NEXT, 0L)
            ACTION_PREV -> nativeOnCommand(CMD_PREV, 0L)
            ACTION_STOP -> {
                nativeOnCommand(CMD_STOP, 0L)
                stopMedia()
                return START_NOT_STICKY
            }
            else -> applyCurrent()
        }
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        instance = null
        mediaSession?.isActive = false
        mediaSession?.release()
        mediaSession = null
        super.onDestroy()
    }

    fun applyCurrent() {
        val session = mediaSession ?: return
        val title = cachedTitle
        if (title.isEmpty()) {
            postNotification("Glint", "", false, null)
            return
        }
        val meta = MediaMetadata.Builder()
            .putString(MediaMetadata.METADATA_KEY_TITLE, title)
            .putString(MediaMetadata.METADATA_KEY_ARTIST, cachedArtist)
            .putString(MediaMetadata.METADATA_KEY_ALBUM, cachedAlbum)
            .putLong(MediaMetadata.METADATA_KEY_DURATION, cachedDurationMs)
        val bmp = cachedCover
        if (bmp != null) {
            meta.putBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART, bmp)
            meta.putBitmap(MediaMetadata.METADATA_KEY_ART, bmp)
        }
        session.setMetadata(meta.build())

        var actions = PlaybackState.ACTION_PLAY or
            PlaybackState.ACTION_PAUSE or
            PlaybackState.ACTION_PLAY_PAUSE or
            PlaybackState.ACTION_SKIP_TO_PREVIOUS or
            PlaybackState.ACTION_SEEK_TO or
            PlaybackState.ACTION_STOP
        if (cachedCanNext) {
            actions = actions or PlaybackState.ACTION_SKIP_TO_NEXT
        }
        val pbState = when {
            cachedPlaying -> PlaybackState.STATE_PLAYING
            else -> PlaybackState.STATE_PAUSED
        }
        val state = PlaybackState.Builder()
            .setActions(actions)
            .setState(
                pbState,
                cachedPositionMs,
                if (cachedPlaying) 1.0f else 0.0f,
                SystemClock.elapsedRealtime()
            )
            .build()
        session.setPlaybackState(state)
        postNotification(title, cachedArtist, cachedPlaying, bmp)
    }

    fun stopMedia() {
        try {
            mediaSession?.setPlaybackState(
                PlaybackState.Builder()
                    .setState(PlaybackState.STATE_STOPPED, 0L, 0.0f, SystemClock.elapsedRealtime())
                    .build()
            )
            stopForeground(STOP_FOREGROUND_REMOVE)
        } catch (_: Throwable) {
        }
        stopSelf()
    }

    private fun actionIntent(action: String, reqCode: Int): PendingIntent {
        val intent = Intent(this, GlintMediaService::class.java).setAction(action)
        return PendingIntent.getService(
            this,
            reqCode,
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
    }

    @Suppress("DEPRECATION")
    private fun postNotification(title: String, artist: String, isPlaying: Boolean, cover: Bitmap?) {
        val session = mediaSession ?: return
        val launch = packageManager.getLaunchIntentForPackage(packageName)
        val contentIntent = launch?.let {
            PendingIntent.getActivity(
                this,
                0,
                it,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
        }
        val prevAction = Notification.Action.Builder(
            android.R.drawable.ic_media_previous,
            "Previous",
            actionIntent(ACTION_PREV, 1)
        ).build()
        val playPauseAction = if (isPlaying) {
            Notification.Action.Builder(
                android.R.drawable.ic_media_pause,
                "Pause",
                actionIntent(ACTION_PAUSE, 2)
            ).build()
        } else {
            Notification.Action.Builder(
                android.R.drawable.ic_media_play,
                "Play",
                actionIntent(ACTION_PLAY, 2)
            ).build()
        }
        val nextAction = Notification.Action.Builder(
            android.R.drawable.ic_media_next,
            "Next",
            actionIntent(ACTION_NEXT, 3)
        ).build()

        val smallIcon = if (applicationInfo.icon != 0) applicationInfo.icon else android.R.drawable.ic_media_play
        val builder = Notification.Builder(this, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(artist)
            .setSmallIcon(smallIcon)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(isPlaying)
            .addAction(prevAction)
            .addAction(playPauseAction)
            .addAction(nextAction)
            .setStyle(
                Notification.MediaStyle()
                    .setMediaSession(session.sessionToken)
                    .setShowActionsInCompactView(0, 1, 2)
            )
        if (cover != null) {
            builder.setLargeIcon(cover)
        }
        if (contentIntent != null) {
            builder.setContentIntent(contentIntent)
        }
        val notif = builder.build()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(
                    NOTIFICATION_ID,
                    notif,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
                )
            } else {
                startForeground(NOTIFICATION_ID, notif)
            }
        } catch (_: Throwable) {
            try {
                val nm = getSystemService(NotificationManager::class.java)
                nm?.notify(NOTIFICATION_ID, notif)
            } catch (_: Throwable) {
            }
        }
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val nm = getSystemService(NotificationManager::class.java) ?: return
            if (nm.getNotificationChannel(CHANNEL_ID) == null) {
                val ch = NotificationChannel(CHANNEL_ID, "Playback", NotificationManager.IMPORTANCE_LOW)
                ch.setShowBadge(false)
                ch.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                nm.createNotificationChannel(ch)
            }
        }
    }

    companion object {
        private const val CHANNEL_ID = "glint_playback"
        private const val NOTIFICATION_ID = 1001

        private const val ACTION_PLAY = "io.github.orphytype.glint.ACTION_PLAY"
        private const val ACTION_PAUSE = "io.github.orphytype.glint.ACTION_PAUSE"
        private const val ACTION_NEXT = "io.github.orphytype.glint.ACTION_NEXT"
        private const val ACTION_PREV = "io.github.orphytype.glint.ACTION_PREV"
        private const val ACTION_STOP = "io.github.orphytype.glint.ACTION_STOP"

        private const val CMD_PLAY = 1
        private const val CMD_PAUSE = 2
        private const val CMD_TOGGLE = 3
        private const val CMD_NEXT = 4
        private const val CMD_PREV = 5
        private const val CMD_STOP = 6
        private const val CMD_SEEK = 7

        @Volatile
        var instance: GlintMediaService? = null
            private set

        @Volatile
        var cachedTitle: String = ""

        @Volatile
        var cachedArtist: String = ""

        @Volatile
        var cachedAlbum: String = ""

        @Volatile
        var cachedDurationMs: Long = 0L

        @Volatile
        var cachedCover: Bitmap? = null

        @Volatile
        var cachedPlaying: Boolean = false

        @Volatile
        var cachedPositionMs: Long = 0L

        @Volatile
        var cachedCanNext: Boolean = true

        fun decodeCover(png: ByteArray?): Bitmap? {
            if (png == null || png.isEmpty()) return null
            return try {
                BitmapFactory.decodeByteArray(png, 0, png.size)
            } catch (_: Throwable) {
                null
            }
        }

        @JvmStatic
        external fun nativeOnCommand(code: Int, arg: Long)
    }
}
