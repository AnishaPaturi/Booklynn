package com.example.reading_sanctuary_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadata
import android.net.Uri
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.IBinder
import android.os.PowerManager

class ReaderSpeechService : Service() {
    private lateinit var session: MediaSession
    private lateinit var wakeLock: PowerManager.WakeLock
    private var title = "Booklynn"
    private var sourceLabel = "Read aloud"
    private var subtitle: String? = null
    private var artworkUri: String? = null
    private var artwork: Bitmap? = null
    private var position = 0L
    private var duration = 0L

    companion object {
        const val UPDATE = "readerSpeech.update"
        const val PLAY = "readerSpeech.play"
        const val PAUSE = "readerSpeech.pause"
        const val PREVIOUS = "readerSpeech.previous"
        const val NEXT = "readerSpeech.next"
        const val STOP = "readerSpeech.stop"
        private const val CHANNEL_ID = "reader_speech"
        private const val NOTIFICATION_ID = 42422
        internal var sendAction: ((String) -> Unit)? = null
    }

    override fun onCreate() {
        super.onCreate()
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "Booklynn:ReaderSpeech")
        session = MediaSession(this, "ReaderSpeech").apply {
            setCallback(object : MediaSession.Callback() {
                override fun onPlay() = dispatch("play")
                override fun onPause() = dispatch("pause")
                override fun onSkipToPrevious() = dispatch("previous")
                override fun onSkipToNext() = dispatch("next")
                override fun onStop() = dispatch("stop")
            })
            isActive = true
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "Read aloud", NotificationManager.IMPORTANCE_LOW)
            )
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            UPDATE -> {
                title = intent.getStringExtra("title") ?: title
                sourceLabel = intent.getStringExtra("source") ?: sourceLabel
                subtitle = intent.getStringExtra("subtitle") ?: subtitle
                val nextArtwork = intent.getStringExtra("artwork")
                if (artworkUri != nextArtwork) {
                    artworkUri = nextArtwork
                    artwork = nextArtwork?.let(::loadArtwork)
                }
                position = intent.getLongExtra("position", 0L)
                duration = intent.getLongExtra("duration", 0L)
                val playing = intent.getBooleanExtra("playing", false)
                if (playing && !wakeLock.isHeld) wakeLock.acquire(20 * 60 * 1000L)
                if (!playing && wakeLock.isHeld) wakeLock.release()
                showControls(playing)
            }
            PLAY -> dispatch("play")
            PAUSE -> dispatch("pause")
            PREVIOUS -> dispatch("previous")
            NEXT -> dispatch("next")
            STOP -> dispatch("stop")
            else -> stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun dispatch(action: String) {
        val callback = sendAction
        if (callback == null) stopSelf() else callback(action)
    }

    @Suppress("DEPRECATION")
    private fun showControls(playing: Boolean) {
        session.setMetadata(MediaMetadata.Builder()
            .putString(MediaMetadata.METADATA_KEY_TITLE, title)
            .putString(MediaMetadata.METADATA_KEY_ARTIST, sourceLabel)
            .putString(MediaMetadata.METADATA_KEY_ALBUM, subtitle ?: sourceLabel)
            .apply {
                if (duration > 0) putLong(MediaMetadata.METADATA_KEY_DURATION, duration)
                artwork?.let {
                    putBitmap(MediaMetadata.METADATA_KEY_ART, it)
                    putBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON, it)
                }
                artworkUri?.let { putString(MediaMetadata.METADATA_KEY_ART_URI, it) }
            }.build())
        session.setPlaybackState(PlaybackState.Builder()
            .setActions(PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PAUSE or
                PlaybackState.ACTION_PLAY_PAUSE or PlaybackState.ACTION_STOP or
                PlaybackState.ACTION_SKIP_TO_PREVIOUS or PlaybackState.ACTION_SKIP_TO_NEXT)
            .setState(if (playing) PlaybackState.STATE_PLAYING else PlaybackState.STATE_PAUSED,
                position.coerceIn(0L, duration.coerceAtLeast(0L)), 0f)
            .build())

        val openApp = PendingIntent.getActivity(this, 0,
            Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        session.setSessionActivity(openApp)
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else Notification.Builder(this)
        val notification = builder
            .setLargeIcon(artwork)
            .setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle(title)
            .setContentText(if (subtitle.isNullOrBlank()) sourceLabel else "$sourceLabel · $subtitle")
            .setContentIntent(openApp)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOnlyAlertOnce(true)
            .setOngoing(true)
            .addAction(Notification.Action.Builder(
                android.graphics.drawable.Icon.createWithResource(this, android.R.drawable.ic_media_previous),
                "Previous passage", actionIntent(PREVIOUS)).build())
            .addAction(Notification.Action.Builder(
                android.graphics.drawable.Icon.createWithResource(this,
                    if (playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play),
                if (playing) "Pause" else "Resume",
                actionIntent(if (playing) PAUSE else PLAY)).build())
            .addAction(Notification.Action.Builder(
                android.graphics.drawable.Icon.createWithResource(this, android.R.drawable.ic_menu_close_clear_cancel),
                "Stop", actionIntent(STOP)).build())
            .addAction(Notification.Action.Builder(
                android.graphics.drawable.Icon.createWithResource(this, android.R.drawable.ic_media_next),
                "Next passage", actionIntent(NEXT)).build())
            .setStyle(Notification.MediaStyle().setMediaSession(session.sessionToken)
                .setShowActionsInCompactView(0, 1, 3))
            .build()
        startForeground(NOTIFICATION_ID, notification)
    }

    private fun loadArtwork(value: String): Bitmap? = runCatching {
        val uri = Uri.parse(value)
        if (uri.scheme != "file" && uri.scheme != "content") return null
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        val options = BitmapFactory.Options()
        while (maxOf(bounds.outWidth, bounds.outHeight) / options.inSampleSize.coerceAtLeast(1) > 512) {
            options.inSampleSize = options.inSampleSize.coerceAtLeast(1) * 2
        }
        contentResolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, options) }
    }.getOrNull()

    private fun actionIntent(action: String): PendingIntent =
        PendingIntent.getService(this, 0, Intent(this, ReaderSpeechService::class.java).setAction(action),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

    override fun onDestroy() {
        if (wakeLock.isHeld) wakeLock.release()
        session.release()
        @Suppress("DEPRECATION")
        stopForeground(true)
        getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)
        super.onDestroy()
    }
}
