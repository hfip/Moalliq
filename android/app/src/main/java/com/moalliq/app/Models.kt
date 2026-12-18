package com.moalliq.app

import java.util.UUID

enum class SourceKind(val title: String) {
    XTREAM("اشتراك IPTV (Xtream)"),
    M3U("قائمة M3U")
}

enum class EngineKind(val title: String, val subtitle: String) {
    ANDROID("مشغّل أندرويد", "ExoPlayer / Media3"),
    VLC("VLC", "libVLC للروابط الصعبة")
}

enum class Side { VIDEO, AUDIO }

data class IptvSource(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val kind: SourceKind,
    val host: String? = null,
    val username: String? = null,
    val playlistUrl: String? = null,
    val maxConnections: Int? = null
)

data class Channel(
    val sourceId: String,
    val key: String,
    val name: String,
    val group: String? = null,
    val streamId: Int? = null,
    val number: Int? = null,
    val epgChannelId: String? = null,
    val directUrl: String? = null
) {
    val id: String get() = "$sourceId|$key"
    val numberLabel: String?
        get() = number?.let { "رقم $it" } ?: streamId?.let { "معرّف $it" }
}

/** مرجع قناة محفوظ بلا رابط اشتراك كامل، فلا تتسرب كلمة المرور للتخزين العادي. */
data class ChannelRef(
    val sourceId: String? = null,
    val channelKey: String? = null,
    val channelName: String? = null,
    val directUrl: String? = null,
    val voiceUrl: String? = null
)

data class SavedChannel(
    val sourceId: String,
    val channelKey: String,
    val name: String,
    val group: String? = null
) {
    val id: String get() = "$sourceId|$channelKey"
}

data class MergedChannel(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val videoRef: ChannelRef,
    val audioRef: ChannelRef,
    val offsetSeconds: Double = 0.0,
    val videoDelayMs: Int = 0,
    val audioDelayMs: Int = 0,
    val useInternalAudio: Boolean = false
)

data class AudioVoice(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val url: String
)

data class AudioLibrary(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val voices: List<AudioVoice>
)

data class Programme(
    val channelId: String,
    val title: String,
    val description: String,
    val startMillis: Long,
    val stopMillis: Long
) {
    val isLiveNow: Boolean
        get() {
            val now = System.currentTimeMillis()
            return now in startMillis until stopMillis
        }
}

/** مباراة مجمعة من برامج EPG المتطابقة عنواناً ووقتاً مع قنواتها الناقلة. */
data class MatchGroup(
    val title: String,
    val startMillis: Long,
    val stopMillis: Long,
    val channels: List<Channel>
) {
    val isLiveNow: Boolean
        get() {
            val now = System.currentTimeMillis()
            return now in startMillis until stopMillis
        }
}

data class AppSettings(
    val videoEngine: EngineKind = EngineKind.ANDROID,
    val audioEngine: EngineKind = EngineKind.ANDROID,
    val defaultVideoSourceId: String? = null,
    val defaultAudioSourceId: String? = null,
    val singleConnectionProtection: Boolean = true,
    val autoSyncRecheck: Boolean = false,
    val showAllProgrammes: Boolean = false,
    val originalVolume: Float = 0f,
    val commentaryVolume: Float = 1f,
    val tokenParamName: String = "token"
)

fun normalizeDigits(text: String): String = buildString {
    for (c in text) {
        append(
            when (c) {
                in '٠'..'٩' -> ('0' + (c - '٠'))
                in '۰'..'۹' -> ('0' + (c - '۰'))
                else -> c
            }
        )
    }
}

fun isSportsChannel(channel: Channel): Boolean {
    val hay = (channel.name + " " + (channel.group.orEmpty())).lowercase()
    val words = listOf(
        "sport", "sports", "football", "soccer", "beinsport", "bein sport",
        "رياض", "رياضية", "كرة", "مباراة", "الدوري", "ssc", "alkass", "الكأس",
        "thmanyah", "ثمانية", "abu dhabi sports", "dubai sports", "on sport"
    )
    return words.any { hay.contains(it) }
}

fun hostOnly(url: String): String = try {
    java.net.URI(url.trim()).host ?: "رابط"
} catch (_: Exception) {
    "رابط"
}
