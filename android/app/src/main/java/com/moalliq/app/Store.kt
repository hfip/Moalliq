package com.moalliq.app

import android.content.Context
import android.content.SharedPreferences
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.security.KeyStore
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** سجل مشاكل منقّح: مضيف فقط، بلا روابط كاملة ولا أسرار. */
object ProblemLog {
    private const val MAX = 300
    private val entries = ArrayDeque<String>()
    private var prefs: SharedPreferences? = null

    fun init(context: Context) {
        prefs = context.getSharedPreferences("moalliq_log", Context.MODE_PRIVATE)
        val saved = prefs?.getString("entries", null) ?: return
        saved.split("\n").filter { it.isNotBlank() }.takeLast(MAX).forEach { entries.addLast(it) }
    }

    @Synchronized
    fun log(category: String, message: String) {
        val stamp = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).format(Date())
        entries.addLast("[$stamp] [$category] ${redact(message)}")
        while (entries.size > MAX) entries.removeFirst()
        prefs?.edit()?.putString("entries", entries.joinToString("\n"))?.apply()
    }

    fun text(): String = buildString {
        appendLine("سجل مشاكل معلّق Moalliq (Android)")
        appendLine("إصدار التطبيق: 3.4.0 (23)")
        appendLine("نظام Android: ${android.os.Build.VERSION.RELEASE}")
        appendLine("طراز الجهاز: ${android.os.Build.MODEL}")
        appendLine("عدد الأحداث: ${entries.size}")
        appendLine("---")
        entries.forEach { appendLine(it) }
    }

    fun clear() {
        entries.clear()
        prefs?.edit()?.remove("entries")?.apply()
    }

    private fun redact(message: String): String {
        var out = message
        out = out.replace(Regex("https?://([^/\\s?#]+)[^\\s]*")) { "https://${it.groupValues[1]}/…" }
        out = out.replace(Regex("(?i)(token|password|username|auth)=([^&\\s]+)")) { "${it.groupValues[1]}=•••" }
        return out.take(400)
    }
}

/** أسرار مشفرة بمفتاح AES-GCM داخل Android Keystore، لا تخرج من الجهاز. */
class SecretStore(context: Context) {
    private val prefs = context.getSharedPreferences("moalliq_secrets", Context.MODE_PRIVATE)

    private fun key(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getEntry(ALIAS, null) as? KeyStore.SecretKeyEntry)?.let { return it.secretKey }
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        gen.init(
            KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
        )
        return gen.generateKey()
    }

    fun save(name: String, value: String) {
        if (value.isEmpty()) { delete(name); return }
        try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, key())
            val iv = Base64.encodeToString(cipher.iv, Base64.NO_WRAP)
            val body = Base64.encodeToString(cipher.doFinal(value.toByteArray(Charsets.UTF_8)), Base64.NO_WRAP)
            prefs.edit().putString(name, "$iv:$body").apply()
        } catch (e: Exception) {
            ProblemLog.log("أسرار", "فشل حفظ سر مشفر: ${e.javaClass.simpleName}")
        }
    }

    fun load(name: String): String? {
        val stored = prefs.getString(name, null) ?: return null
        return try {
            val (ivB64, bodyB64) = stored.split(":", limit = 2)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(
                Cipher.DECRYPT_MODE, key(),
                GCMParameterSpec(128, Base64.decode(ivB64, Base64.NO_WRAP))
            )
            String(cipher.doFinal(Base64.decode(bodyB64, Base64.NO_WRAP)), Charsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }

    fun delete(name: String) = prefs.edit().remove(name).apply()

    companion object { private const val ALIAS = "moalliq_secrets_key" }
}

data class PersistedState(
    val sources: List<IptvSource> = emptyList(),
    val favorites: List<SavedChannel> = emptyList(),
    val recent: List<SavedChannel> = emptyList(),
    val merged: List<MergedChannel> = emptyList(),
    val libraries: List<AudioLibrary> = emptyList(),
    val settings: AppSettings = AppSettings()
)

/** تخزين عادي JSON + تصدير/استيراد ملف للمزامنة بين الأجهزة (بلا أسرار). */
class AppStore(context: Context) {
    private val prefs = context.getSharedPreferences("moalliq_data", Context.MODE_PRIVATE)
    val secrets = SecretStore(context)

    fun load(): PersistedState {
        val raw = prefs.getString("state", null) ?: return PersistedState()
        return try { decode(JSONObject(raw)) } catch (_: Exception) { PersistedState() }
    }

    fun save(state: PersistedState) {
        prefs.edit().putString("state", encode(state).toString()).apply()
    }

    /** ملف مزامنة: كل البيانات عدا كلمات المرور والتوكن، تُدخل مجدداً على الجهاز الآخر. */
    fun exportJson(state: PersistedState): String = JSONObject().apply {
        put("app", "Moalliq")
        put("format", 1)
        put("exportedAt", System.currentTimeMillis())
        put("state", encode(state))
    }.toString(2)

    fun importJson(text: String): PersistedState? = try {
        val root = JSONObject(text)
        decode(root.optJSONObject("state") ?: root)
    } catch (_: Exception) {
        null
    }

    private fun encode(state: PersistedState): JSONObject = JSONObject().apply {
        put("sources", JSONArray().apply {
            state.sources.forEach { s ->
                put(JSONObject().apply {
                    put("id", s.id); put("name", s.name); put("kind", s.kind.name)
                    put("host", s.host ?: JSONObject.NULL)
                    put("username", s.username ?: JSONObject.NULL)
                    put("playlistUrl", s.playlistUrl ?: JSONObject.NULL)
                    put("maxConnections", s.maxConnections ?: JSONObject.NULL)
                })
            }
        })
        fun saved(list: List<SavedChannel>) = JSONArray().apply {
            list.forEach { c ->
                put(JSONObject().apply {
                    put("sourceId", c.sourceId); put("channelKey", c.channelKey)
                    put("name", c.name); put("group", c.group ?: JSONObject.NULL)
                })
            }
        }
        put("favorites", saved(state.favorites))
        put("recent", saved(state.recent))
        fun ref(r: ChannelRef) = JSONObject().apply {
            put("sourceId", r.sourceId ?: JSONObject.NULL)
            put("channelKey", r.channelKey ?: JSONObject.NULL)
            put("channelName", r.channelName ?: JSONObject.NULL)
            put("directUrl", r.directUrl ?: JSONObject.NULL)
            put("voiceUrl", r.voiceUrl ?: JSONObject.NULL)
        }
        put("merged", JSONArray().apply {
            state.merged.forEach { m ->
                put(JSONObject().apply {
                    put("id", m.id); put("name", m.name)
                    put("videoRef", ref(m.videoRef)); put("audioRef", ref(m.audioRef))
                    put("offsetSeconds", m.offsetSeconds)
                    put("videoDelayMs", m.videoDelayMs); put("audioDelayMs", m.audioDelayMs)
                    put("useInternalAudio", m.useInternalAudio)
                })
            }
        })
        put("libraries", JSONArray().apply {
            state.libraries.forEach { lib ->
                put(JSONObject().apply {
                    put("id", lib.id); put("name", lib.name)
                    put("voices", JSONArray().apply {
                        lib.voices.forEach { v ->
                            put(JSONObject().apply {
                                put("id", v.id); put("name", v.name); put("url", v.url)
                            })
                        }
                    })
                })
            }
        })
        put("settings", JSONObject().apply {
            val s = state.settings
            put("videoEngine", s.videoEngine.name); put("audioEngine", s.audioEngine.name)
            put("defaultVideoSourceId", s.defaultVideoSourceId ?: JSONObject.NULL)
            put("defaultAudioSourceId", s.defaultAudioSourceId ?: JSONObject.NULL)
            put("singleConnectionProtection", s.singleConnectionProtection)
            put("autoSyncRecheck", s.autoSyncRecheck)
            put("showAllProgrammes", s.showAllProgrammes)
            put("originalVolume", s.originalVolume.toDouble())
            put("commentaryVolume", s.commentaryVolume.toDouble())
            put("tokenParamName", s.tokenParamName)
        })
    }

    private fun JSONObject.str(key: String): String? =
        if (isNull(key)) null else optString(key).ifBlank { null }

    private fun decode(root: JSONObject): PersistedState {
        fun <T> arr(key: String, map: (JSONObject) -> T?): List<T> {
            val a = root.optJSONArray(key) ?: return emptyList()
            return (0 until a.length()).mapNotNull { i -> a.optJSONObject(i)?.let(map) }
        }
        fun refOf(o: JSONObject?) = ChannelRef(
            sourceId = o?.str("sourceId"), channelKey = o?.str("channelKey"),
            channelName = o?.str("channelName"), directUrl = o?.str("directUrl"),
            voiceUrl = o?.str("voiceUrl")
        )
        val sources = arr("sources") { o ->
            IptvSource(
                id = o.str("id") ?: return@arr null,
                name = o.optString("name", "مصدر محفوظ"),
                kind = runCatching { SourceKind.valueOf(o.optString("kind")) }.getOrDefault(SourceKind.M3U),
                host = o.str("host"), username = o.str("username"),
                playlistUrl = o.str("playlistUrl"),
                maxConnections = if (o.isNull("maxConnections")) null else o.optInt("maxConnections").takeIf { it > 0 }
            )
        }
        fun saved(key: String) = arr(key) { o ->
            SavedChannel(
                sourceId = o.str("sourceId") ?: return@arr null,
                channelKey = o.str("channelKey") ?: return@arr null,
                name = o.optString("name"), group = o.str("group")
            )
        }
        val merged = arr("merged") { o ->
            MergedChannel(
                id = o.str("id") ?: java.util.UUID.randomUUID().toString(),
                name = o.optString("name", "قناة مدمجة"),
                videoRef = refOf(o.optJSONObject("videoRef")),
                audioRef = refOf(o.optJSONObject("audioRef")),
                offsetSeconds = o.optDouble("offsetSeconds", 0.0).coerceIn(-120.0, 120.0),
                videoDelayMs = o.optInt("videoDelayMs").coerceIn(-120_000, 120_000),
                audioDelayMs = o.optInt("audioDelayMs").coerceIn(-120_000, 120_000),
                useInternalAudio = o.optBoolean("useInternalAudio")
            )
        }
        val libraries = arr("libraries") { o ->
            val voicesArr = o.optJSONArray("voices") ?: JSONArray()
            AudioLibrary(
                id = o.str("id") ?: java.util.UUID.randomUUID().toString(),
                name = o.optString("name", "أصوات محفوظة"),
                voices = (0 until voicesArr.length()).mapNotNull { i ->
                    voicesArr.optJSONObject(i)?.let { v ->
                        AudioVoice(
                            id = v.str("id") ?: java.util.UUID.randomUUID().toString(),
                            name = v.optString("name", "صوت"),
                            url = v.str("url") ?: return@let null
                        )
                    }
                }
            )
        }
        val so = root.optJSONObject("settings")
        val settings = AppSettings(
            videoEngine = runCatching { EngineKind.valueOf(so?.optString("videoEngine") ?: "") }
                .getOrDefault(EngineKind.ANDROID),
            audioEngine = runCatching { EngineKind.valueOf(so?.optString("audioEngine") ?: "") }
                .getOrDefault(EngineKind.ANDROID),
            defaultVideoSourceId = so?.str("defaultVideoSourceId"),
            defaultAudioSourceId = so?.str("defaultAudioSourceId"),
            singleConnectionProtection = so?.optBoolean("singleConnectionProtection", true) ?: true,
            autoSyncRecheck = so?.optBoolean("autoSyncRecheck", false) ?: false,
            showAllProgrammes = so?.optBoolean("showAllProgrammes", false) ?: false,
            originalVolume = (so?.optDouble("originalVolume", 0.0) ?: 0.0).toFloat().coerceIn(0f, 1f),
            commentaryVolume = (so?.optDouble("commentaryVolume", 1.0) ?: 1.0).toFloat().coerceIn(0f, 1f),
            tokenParamName = so?.str("tokenParamName") ?: "token"
        )
        return PersistedState(sources, saved("favorites"), saved("recent"), merged, libraries, settings)
    }
}
