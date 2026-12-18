package com.moalliq.app

import android.content.Context
import android.net.Uri
import android.view.View
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.PlayerView
import org.videolan.libvlc.LibVLC
import org.videolan.libvlc.Media
import org.videolan.libvlc.MediaPlayer
import org.videolan.libvlc.util.VLCVideoLayout

/**
 * طرف تشغيل واحد (صورة أو صوت) بمحرك قابل للتبديل.
 * الصورة تبقى شغالة أثناء تحميل الصوت؛ كل طرف مستقل تماماً.
 */
interface SidePlayer {
    val engine: EngineKind
    var onReady: (() -> Unit)?
    var onError: ((String) -> Unit)?
    fun play(url: String)
    fun stop()
    fun pause()
    fun resume()
    fun setVolume(volume: Float)
    fun seekBySeconds(seconds: Double): Boolean
    fun positionSeconds(): Double
    fun release()
    /** سطح العرض لطرف الصورة فقط. */
    fun createSurface(context: Context): View?
}

class ExoSidePlayer(
    private val context: Context,
    private val isVideo: Boolean
) : SidePlayer {
    override val engine = EngineKind.ANDROID
    override var onReady: (() -> Unit)? = null
    override var onError: ((String) -> Unit)? = null

    val player: ExoPlayer = ExoPlayer.Builder(context).build().apply {
        addListener(object : Player.Listener {
            override fun onPlaybackStateChanged(state: Int) {
                if (state == Player.STATE_READY) onReady?.invoke()
            }

            override fun onPlayerError(error: PlaybackException) {
                onError?.invoke("تعذّر التشغيل بمشغّل أندرويد (${error.errorCodeName}). جرّب محرك VLC لهذا الطرف.")
            }
        })
    }

    override fun play(url: String) {
        player.setMediaItem(MediaItem.fromUri(Uri.parse(url)))
        player.prepare()
        player.playWhenReady = true
    }

    override fun stop() {
        player.stop()
        player.clearMediaItems()
    }

    override fun pause() { player.pause() }
    override fun resume() { player.play() }

    override fun setVolume(volume: Float) {
        player.volume = volume.coerceIn(0f, 1f)
    }

    override fun seekBySeconds(seconds: Double): Boolean {
        if (!player.isCurrentMediaItemSeekable) return false
        val target = (player.currentPosition + (seconds * 1000).toLong()).coerceAtLeast(0)
        player.seekTo(target)
        return true
    }

    override fun positionSeconds(): Double = player.currentPosition / 1000.0

    /** اختيار مسار صوت عربي داخلي إن وُجد: اتصال واحد بلا بث صوت ثانٍ. */
    fun preferArabicInternalAudio(): Boolean {
        player.trackSelectionParameters = player.trackSelectionParameters.buildUpon()
            .setPreferredAudioLanguage("ar")
            .build()
        val tracks = player.currentTracks
        return tracks.groups.any { group ->
            group.type == androidx.media3.common.C.TRACK_TYPE_AUDIO &&
                (0 until group.length).any { i ->
                    group.getTrackFormat(i).language?.startsWith("ar", true) == true
                }
        }
    }

    override fun createSurface(context: Context): View? {
        if (!isVideo) return null
        return PlayerView(context).apply {
            player = this@ExoSidePlayer.player
            useController = false
            resizeMode = androidx.media3.ui.AspectRatioFrameLayout.RESIZE_MODE_FIT
            setShutterBackgroundColor(android.graphics.Color.BLACK)
        }
    }

    override fun release() { player.release() }
}

class VlcSidePlayer(
    context: Context,
    private val isVideo: Boolean
) : SidePlayer {
    override val engine = EngineKind.VLC
    override var onReady: (() -> Unit)? = null
    override var onError: ((String) -> Unit)? = null

    private val libVlc = LibVLC(
        context,
        arrayListOf(
            "--no-drop-late-frames",
            "--no-skip-frames",
            "--network-caching=1500",
            "--live-caching=1500"
        )
    )
    private val mediaPlayer = MediaPlayer(libVlc).apply {
        setEventListener { event ->
            when (event.type) {
                MediaPlayer.Event.Playing -> onReady?.invoke()
                MediaPlayer.Event.EncounteredError ->
                    onError?.invoke("تعذّر التشغيل بمحرك VLC. تأكد من الرابط والاتصال ثم أعد المحاولة.")
            }
        }
    }
    private var layout: VLCVideoLayout? = null

    override fun play(url: String) {
        val media = Media(libVlc, Uri.parse(url)).apply {
            setHWDecoderEnabled(true, false)
            addOption(":network-caching=1500")
            if (!isVideo) addOption(":no-video")
        }
        mediaPlayer.media = media
        media.release()
        mediaPlayer.play()
    }

    override fun stop() { mediaPlayer.stop() }
    override fun pause() { mediaPlayer.pause() }
    override fun resume() { mediaPlayer.play() }

    override fun setVolume(volume: Float) {
        mediaPlayer.setVolume((volume.coerceIn(0f, 1f) * 100).toInt())
    }

    override fun seekBySeconds(seconds: Double): Boolean {
        if (!mediaPlayer.isSeekable) return false
        val target = (mediaPlayer.time + (seconds * 1000).toLong()).coerceAtLeast(0)
        mediaPlayer.setTime(target)
        return true
    }

    override fun positionSeconds(): Double = mediaPlayer.time / 1000.0

    override fun createSurface(context: Context): View? {
        if (!isVideo) return null
        val view = VLCVideoLayout(context)
        layout = view
        mediaPlayer.attachViews(view, null, false, false)
        return view
    }

    fun detachSurface() {
        mediaPlayer.detachViews()
        layout = null
    }

    override fun release() {
        detachSurface()
        mediaPlayer.release()
        libVlc.release()
    }
}

fun createSidePlayer(context: Context, engine: EngineKind, isVideo: Boolean): SidePlayer =
    when (engine) {
        EngineKind.ANDROID -> ExoSidePlayer(context, isVideo)
        EngineKind.VLC -> VlcSidePlayer(context, isVideo)
    }
