package com.moalliq.app

import android.util.Xml
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import org.xmlpull.v1.XmlPullParser
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone

class SourceException(message: String) : Exception(message)

object Net {
    private const val UA = "Moalliq/3.4.0 (Android)"

    suspend fun getText(url: String, maxBytes: Int = 32 * 1024 * 1024): String =
        withContext(Dispatchers.IO) {
            val conn = (URL(url).openConnection() as HttpURLConnection).apply {
                connectTimeout = 15_000
                readTimeout = 30_000
                setRequestProperty("User-Agent", UA)
                instanceFollowRedirects = true
            }
            try {
                val code = conn.responseCode
                if (code !in 200..299) {
                    throw SourceException(
                        when (code) {
                            401, 403 -> "رفض الخادم الدخول ($code). تأكد من بيانات الاشتراك أو التوكن."
                            404, 410 -> "الرابط غير موجود ($code)."
                            else -> "رد الخادم بخطأ $code."
                        }
                    )
                }
                val sb = StringBuilder()
                BufferedReader(InputStreamReader(conn.inputStream, Charsets.UTF_8)).use { reader ->
                    val buf = CharArray(16_384)
                    var total = 0
                    while (true) {
                        val n = reader.read(buf)
                        if (n < 0) break
                        total += n
                        if (total > maxBytes) throw SourceException("الملف أكبر من الحد المسموح.")
                        sb.append(buf, 0, n)
                    }
                }
                sb.toString()
            } catch (e: SourceException) {
                throw e
            } catch (e: Exception) {
                throw SourceException("الخادم لا يرد. تأكد من رابط الخادم واتصالك ثم حاول مرة أخرى.")
            } finally {
                conn.disconnect()
            }
        }

    fun enc(value: String): String =
        URLEncoder.encode(value, "UTF-8").replace("+", "%20")

    fun normalizeHost(raw: String): String? {
        var host = raw.trim().trimEnd('/')
        if (host.isBlank()) return null
        if (!host.startsWith("http://", true) && !host.startsWith("https://", true)) {
            host = "http://$host"
        }
        return try {
            val url = URL(host)
            if (url.host.isNullOrBlank()) null else host
        } catch (_: Exception) {
            null
        }
    }

    private fun apiUrl(source: IptvSource, password: String, action: String?): String {
        val base = "${source.host}/player_api.php?username=${enc(source.username.orEmpty())}" +
            "&password=${enc(password)}"
        return if (action == null) base else "$base&action=$action"
    }

    data class SourceLoad(val channels: List<Channel>, val maxConnections: Int?)

    suspend fun loadSource(source: IptvSource, password: String?): SourceLoad = when (source.kind) {
        SourceKind.M3U -> {
            val text = getText(source.playlistUrl.orEmpty())
            SourceLoad(parseM3u(text, source.id), null)
        }
        SourceKind.XTREAM -> {
            val pass = password ?: throw SourceException("كلمة مرور الاشتراك غير محفوظة. أعد إدخالها من الإعدادات.")
            val account = JSONObject(getText(apiUrl(source, pass, null)))
            val userInfo = account.optJSONObject("user_info")
            val maxConn = userInfo?.optString("max_connections")?.toIntOrNull()
                ?: userInfo?.optInt("max_connections")?.takeIf { it > 0 }
            val categories = HashMap<String, String>()
            runCatching {
                val cats = JSONArray(getText(apiUrl(source, pass, "get_live_categories")))
                for (i in 0 until cats.length()) {
                    val c = cats.optJSONObject(i) ?: continue
                    categories[c.optString("category_id")] = c.optString("category_name")
                }
            }
            val streams = JSONArray(getText(apiUrl(source, pass, "get_live_streams")))
            val channels = ArrayList<Channel>(streams.length())
            for (i in 0 until streams.length()) {
                val s = streams.optJSONObject(i) ?: continue
                val streamId = s.optInt("stream_id").takeIf { it > 0 } ?: continue
                channels += Channel(
                    sourceId = source.id,
                    key = streamId.toString(),
                    name = s.optString("name", "قناة $streamId"),
                    group = categories[s.optString("category_id")],
                    streamId = streamId,
                    number = s.optInt("num").takeIf { it > 0 },
                    epgChannelId = s.optString("epg_channel_id").ifBlank { null }
                )
            }
            SourceLoad(channels, maxConn)
        }
    }

    /** رابط قناة الاشتراك يُبنى عند التشغيل فقط ولا يُحفظ. */
    fun streamUrl(source: IptvSource, password: String?, channel: Channel): String? = when (source.kind) {
        SourceKind.M3U -> channel.directUrl
        SourceKind.XTREAM -> {
            val pass = password ?: return null
            val id = channel.streamId ?: channel.key.toIntOrNull() ?: return null
            "${source.host}/live/${enc(source.username.orEmpty())}/${enc(pass)}/$id.m3u8"
        }
    }

    fun parseM3u(text: String, sourceId: String): List<Channel> {
        val channels = ArrayList<Channel>()
        var pendingName: String? = null
        var pendingGroup: String? = null
        var pendingEpg: String? = null
        for (rawLine in text.lineSequence()) {
            val line = rawLine.trim()
            when {
                line.startsWith("#EXTINF", true) -> {
                    pendingGroup = attr(line, "group-title")
                    pendingEpg = attr(line, "tvg-id")
                    pendingName = line.substringAfterLast(',').trim()
                        .ifBlank { attr(line, "tvg-name") ?: "قناة" }
                }
                line.isNotBlank() && !line.startsWith("#") -> {
                    val name = pendingName ?: hostOnly(line)
                    channels += Channel(
                        sourceId = sourceId,
                        key = "${channels.size}-${line.hashCode()}",
                        name = name,
                        group = pendingGroup,
                        epgChannelId = pendingEpg,
                        directUrl = line
                    )
                    pendingName = null; pendingGroup = null; pendingEpg = null
                    if (channels.size >= 20_000) break
                }
            }
        }
        return channels
    }

    private fun attr(line: String, name: String): String? =
        Regex("""$name="([^"]*)"""", RegexOption.IGNORE_CASE).find(line)?.groupValues?.get(1)
            ?.ifBlank { null }

    /** أصوات من نص قائمة M3U: كل مدخل صوت محفوظ باسمه ورابطه كما هو. */
    fun parseVoices(text: String): List<AudioVoice> {
        val voices = ArrayList<AudioVoice>()
        var pendingName: String? = null
        for (rawLine in text.lineSequence()) {
            val line = rawLine.trim()
            when {
                line.startsWith("#EXTINF", true) ->
                    pendingName = line.substringAfterLast(',').trim().ifBlank { null }
                line.isNotBlank() && !line.startsWith("#") -> {
                    voices += AudioVoice(
                        name = pendingName ?: "صوت ${voices.size + 1}",
                        url = line
                    )
                    pendingName = null
                    if (voices.size >= 5_000) break
                }
            }
        }
        if (voices.isEmpty()) {
            val single = text.trim()
            if (single.startsWith("http://", true) || single.startsWith("https://", true)) {
                voices += AudioVoice(name = "صوت 1", url = single.lineSequence().first().trim())
            }
        }
        return voices
    }

    fun applyToken(url: String, token: String?, paramName: String): String {
        val value = token?.trim().orEmpty()
        if (value.isEmpty()) return url
        val param = paramName.trim().ifBlank { "token" }
        if (Regex("[?&]${Regex.escape(param)}=").containsMatchIn(url)) return url
        val sep = if (url.contains('?')) "&" else "?"
        return "$url$sep${enc(param)}=${enc(value)}"
    }

    /** دليل اليوم من xmltv.php لاشتراك Xtream، يُبنى الرابط عند الطلب فقط. */
    suspend fun loadEpg(source: IptvSource, password: String?): List<Programme> {
        if (source.kind != SourceKind.XTREAM) return emptyList()
        val pass = password ?: return emptyList()
        val url = "${source.host}/xmltv.php?username=${enc(source.username.orEmpty())}" +
            "&password=${enc(pass)}"
        val text = getText(url, maxBytes = 64 * 1024 * 1024)
        return withContext(Dispatchers.Default) { parseXmltv(text) }
    }

    private fun parseXmltv(text: String): List<Programme> {
        val programmes = ArrayList<Programme>()
        val parser = Xml.newPullParser()
        parser.setInput(text.reader())
        val dayStart = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        val dayEnd = dayStart + 36L * 60 * 60 * 1000
        var event = parser.eventType
        var channelId = ""
        var start = 0L
        var stop = 0L
        var title = ""
        var desc = ""
        var currentTag: String? = null
        while (event != XmlPullParser.END_DOCUMENT) {
            when (event) {
                XmlPullParser.START_TAG -> {
                    currentTag = parser.name
                    if (parser.name == "programme") {
                        channelId = parser.getAttributeValue(null, "channel").orEmpty()
                        start = parseXmltvTime(parser.getAttributeValue(null, "start"))
                        stop = parseXmltvTime(parser.getAttributeValue(null, "stop"))
                        title = ""; desc = ""
                    }
                }
                XmlPullParser.TEXT -> {
                    val value = parser.text?.trim().orEmpty()
                    if (value.isNotEmpty()) {
                        when (currentTag) {
                            "title" -> title = value
                            "desc" -> desc = value
                        }
                    }
                }
                XmlPullParser.END_TAG -> {
                    if (parser.name == "programme" && title.isNotBlank() &&
                        stop > dayStart && start < dayEnd
                    ) {
                        programmes += Programme(channelId, title, desc, start, stop)
                        if (programmes.size >= 20_000) return programmes
                    }
                    currentTag = null
                }
            }
            event = parser.next()
        }
        return programmes
    }

    private fun parseXmltvTime(raw: String?): Long {
        if (raw.isNullOrBlank()) return 0L
        val parts = raw.trim().split(" ")
        val stamp = parts[0]
        val formats = listOf("yyyyMMddHHmmss", "yyyyMMddHHmm")
        for (pattern in formats) {
            try {
                val format = SimpleDateFormat(pattern, Locale.US)
                format.timeZone = if (parts.size > 1) {
                    TimeZone.getTimeZone("GMT" + parts[1].let {
                        if (it.length >= 5) it.substring(0, 3) + ":" + it.substring(3, 5) else it
                    })
                } else {
                    TimeZone.getDefault()
                }
                return format.parse(stamp.take(pattern.length))?.time ?: 0L
            } catch (_: Exception) {
                // جرّب الصيغة التالية
            }
        }
        return 0L
    }

    /** تجميع برامج اليوم المتطابقة في مباريات مع قنواتها الناقلة من كل المصادر. */
    fun groupMatches(
        programmes: List<Programme>,
        channelsByEpgId: Map<String, List<Channel>>,
        showAll: Boolean
    ): List<MatchGroup> {
        val keywords = listOf(
            "vs", "v ", "ضد", "مباراة", "match", "league", "cup", "دوري", "كأس",
            "بطولة", "champions", "premier", "laliga", "serie a", "bundesliga"
        )
        val relevant = programmes.filter { p ->
            showAll || keywords.any { p.title.lowercase().contains(it) }
        }
        val groups = LinkedHashMap<String, MatchGroup>()
        for (p in relevant) {
            val channels = channelsByEpgId[p.channelId].orEmpty()
            if (channels.isEmpty()) continue
            val key = p.title.lowercase().replace(Regex("\\s+"), " ").trim() +
                "|" + (p.startMillis / (30 * 60 * 1000))
            val existing = groups[key]
            groups[key] = if (existing == null) {
                MatchGroup(p.title, p.startMillis, p.stopMillis, channels)
            } else {
                existing.copy(
                    startMillis = minOf(existing.startMillis, p.startMillis),
                    stopMillis = maxOf(existing.stopMillis, p.stopMillis),
                    channels = (existing.channels + channels).distinctBy { it.id }
                )
            }
        }
        return groups.values.sortedWith(
            compareByDescending<MatchGroup> { it.isLiveNow }.thenBy { it.startMillis }
        )
    }

    /**
     * حافة البث الحية من EXT-X-PROGRAM-DATE-TIME إن وُجدت في قائمة HLS.
     * يعيد زمن الحافة بالملي ثانية أو null إن لم تنطبق المزامنة التلقائية.
     */
    suspend fun hlsLiveEdgeMillis(url: String): Long? {
        if (!url.contains(".m3u8", true)) return null
        val text = runCatching { getText(url, maxBytes = 2 * 1024 * 1024) }.getOrNull() ?: return null
        var pdt: Long? = null
        var tailSeconds = 0.0
        var seenPdt = false
        for (raw in text.lineSequence()) {
            val line = raw.trim()
            when {
                line.startsWith("#EXT-X-PROGRAM-DATE-TIME:") -> {
                    val value = line.removePrefix("#EXT-X-PROGRAM-DATE-TIME:").trim()
                    pdt = parseIso(value)
                    tailSeconds = 0.0
                    seenPdt = pdt != null
                }
                seenPdt && line.startsWith("#EXTINF:") -> {
                    tailSeconds += line.removePrefix("#EXTINF:")
                        .substringBefore(',').toDoubleOrNull() ?: 0.0
                }
            }
        }
        val base = pdt ?: return null
        return base + (tailSeconds * 1000).toLong()
    }

    private fun parseIso(value: String): Long? {
        val patterns = listOf(
            "yyyy-MM-dd'T'HH:mm:ss.SSSXXX",
            "yyyy-MM-dd'T'HH:mm:ssXXX",
            "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'",
            "yyyy-MM-dd'T'HH:mm:ss'Z'"
        )
        for (pattern in patterns) {
            try {
                val format = SimpleDateFormat(pattern, Locale.US)
                if (pattern.endsWith("'Z'")) format.timeZone = TimeZone.getTimeZone("UTC")
                return format.parse(value)?.time
            } catch (_: Exception) {
                // جرّب الصيغة التالية
            }
        }
        return null
    }
}
