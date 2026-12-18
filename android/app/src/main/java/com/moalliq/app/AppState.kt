package com.moalliq.app

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

enum class Tab(val title: String) {
    MATCHES("المباريات"),
    CHANNELS("القنوات"),
    PLAYER("المشغّل"),
    MERGED("المدمجة"),
    SETTINGS("الإعدادات")
}

class AppState(private val appContext: Context) {
    private val store = AppStore(appContext)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    var tab by mutableStateOf(Tab.MATCHES)
    var message by mutableStateOf<String?>(null)
    var busy by mutableStateOf(false)

    val sources = mutableStateListOf<IptvSource>()
    val favorites = mutableStateListOf<SavedChannel>()
    val recent = mutableStateListOf<SavedChannel>()
    val merged = mutableStateListOf<MergedChannel>()
    val libraries = mutableStateListOf<AudioLibrary>()
    var settings by mutableStateOf(AppSettings())

    /** قنوات كل مصدر في الذاكرة فقط؛ روابط الاشتراك لا تُحفظ. */
    val channelsBySource = mutableMapOf<String, List<Channel>>()
    var channelsVersion by mutableStateOf(0)
    var matches by mutableStateOf<List<MatchGroup>>(emptyList())
    var matchesLoading by mutableStateOf(false)

    var videoRef by mutableStateOf<ChannelRef?>(null)
    var audioRef by mutableStateOf<ChannelRef?>(null)
    var videoName by mutableStateOf<String?>(null)
    var audioName by mutableStateOf<String?>(null)
    var videoUrl by mutableStateOf<String?>(null)
    var audioUrl by mutableStateOf<String?>(null)
    var videoReady by mutableStateOf(false)
    var audioReady by mutableStateOf(false)
    var videoError by mutableStateOf<String?>(null)
    var audioError by mutableStateOf<String?>(null)
    var isPlaying by mutableStateOf(false)
    var offsetSeconds by mutableStateOf(0.0)
    var syncNote by mutableStateOf<String?>(null)
    var playerGeneration by mutableStateOf(0)

    /** تأكيد معلّق لفتح بث ثانٍ من مصدر حدّه اتصال واحد. */
    var pendingSingleConnection by mutableStateOf<(() -> Unit)?>(null)

    private var videoPlayer: SidePlayer? = null
    private var audioPlayer: SidePlayer? = null
    private var videoTimeout: Job? = null
    private var audioTimeout: Job? = null
    private var recheckJob: Job? = null

    init {
        ProblemLog.init(appContext)
        val saved = store.load()
        sources += saved.sources
        favorites += saved.favorites
        recent += saved.recent
        merged += saved.merged
        libraries += saved.libraries
        settings = saved.settings
        ProblemLog.log("إقلاع", "فتح التطبيق، مصادر محفوظة ${sources.size}")
        sources.forEach { loadChannels(it, silent = true) }
    }

    private fun persist() {
        store.save(
            PersistedState(
                sources = sources.toList(),
                favorites = favorites.toList(),
                recent = recent.toList(),
                merged = merged.toList(),
                libraries = libraries.toList(),
                settings = settings
            )
        )
    }

    fun updateSettings(transform: (AppSettings) -> AppSettings) {
        val before = settings
        settings = transform(settings)
        persist()
        if (before.videoEngine != settings.videoEngine && videoUrl != null) {
            ProblemLog.log("محركات", "محرك الصورة صار ${settings.videoEngine.title}")
            startSide(Side.VIDEO, videoUrl!!, videoName)
        }
        if (before.audioEngine != settings.audioEngine && audioUrl != null) {
            ProblemLog.log("محركات", "محرك الصوت صار ${settings.audioEngine.title}")
            startSide(Side.AUDIO, audioUrl!!, audioName)
        }
        applyVolumes()
    }

    // MARK: المصادر

    fun addSource(
        name: String, kind: SourceKind, host: String,
        username: String, password: String, playlistUrl: String
    ): Boolean {
        val source: IptvSource = when (kind) {
            SourceKind.XTREAM -> {
                val normalized = Net.normalizeHost(host)
                if (normalized == null || username.isBlank() || password.isBlank()) {
                    message = "أكمل بيانات الاشتراك: الخادم واسم المستخدم وكلمة المرور."
                    return false
                }
                IptvSource(
                    name = name.ifBlank { hostOnly(normalized) },
                    kind = kind, host = normalized, username = username.trim()
                ).also { store.secrets.save("source:${it.id}", password) }
            }
            SourceKind.M3U -> {
                val url = playlistUrl.trim()
                if (!url.startsWith("http://", true) && !url.startsWith("https://", true)) {
                    message = "رابط قائمة M3U غير صالح. الصق رابطاً يبدأ بـ http أو https."
                    return false
                }
                IptvSource(name = name.ifBlank { hostOnly(url) }, kind = kind, playlistUrl = url)
            }
        }
        sources += source
        if (settings.defaultVideoSourceId == null) {
            settings = settings.copy(defaultVideoSourceId = source.id)
        }
        if (sources.size >= 2 && settings.defaultAudioSourceId == null &&
            source.id != settings.defaultVideoSourceId
        ) {
            settings = settings.copy(defaultAudioSourceId = source.id)
            message = "عيّنت «${source.name}» مصدر الصوت الافتراضي: اتصال واحد في كل اشتراك."
        }
        persist()
        ProblemLog.log("مصادر", "أُضيف مصدر ${kind.title}، مضيف ${hostOnly(source.host ?: source.playlistUrl.orEmpty())}")
        loadChannels(source)
        return true
    }

    fun deleteSource(source: IptvSource) {
        if (videoRef?.sourceId == source.id) stopSide(Side.VIDEO)
        if (audioRef?.sourceId == source.id) stopSide(Side.AUDIO)
        sources.removeAll { it.id == source.id }
        channelsBySource.remove(source.id)
        favorites.removeAll { it.sourceId == source.id }
        recent.removeAll { it.sourceId == source.id }
        store.secrets.delete("source:${source.id}")
        settings = settings.copy(
            defaultVideoSourceId = settings.defaultVideoSourceId.takeIf { it != source.id },
            defaultAudioSourceId = settings.defaultAudioSourceId.takeIf { it != source.id }
        )
        channelsVersion++
        persist()
    }

    fun loadChannels(source: IptvSource, silent: Boolean = false) {
        scope.launch {
            if (!silent) busy = true
            try {
                val password = store.secrets.load("source:${source.id}")
                val result = Net.loadSource(source, password)
                channelsBySource[source.id] = result.channels
                channelsVersion++
                if (result.maxConnections != null && result.maxConnections != source.maxConnections) {
                    val index = sources.indexOfFirst { it.id == source.id }
                    if (index >= 0) {
                        sources[index] = source.copy(maxConnections = result.maxConnections)
                        persist()
                    }
                }
                ProblemLog.log("مصادر", "حُمّلت قنوات مصدر: ${result.channels.size} قناة")
                if (!silent) message = "حُمّلت ${result.channels.size} قناة من «${source.name}»."
            } catch (e: Exception) {
                ProblemLog.log("مصادر", "فشل تحميل قنوات مصدر: ${e.message}")
                if (!silent) message = e.message ?: "فشل تحميل القنوات."
            } finally {
                if (!silent) busy = false
            }
        }
    }

    fun channelsOf(sourceId: String?): List<Channel> =
        sourceId?.let { channelsBySource[it] }.orEmpty()

    fun sourceById(id: String?): IptvSource? = sources.firstOrNull { it.id == id }

    fun resolveUrl(ref: ChannelRef): String? {
        ref.voiceUrl?.let { return Net.applyToken(it, audioToken(), settings.tokenParamName) }
        ref.directUrl?.let { return it }
        val source = sourceById(ref.sourceId) ?: return null
        val channel = channelsOf(source.id).firstOrNull { it.key == ref.channelKey } ?: return null
        return Net.streamUrl(source, store.secrets.load("source:${source.id}"), channel)
    }

    // MARK: المباريات

    fun loadMatches() {
        if (matchesLoading) return
        matchesLoading = true
        scope.launch {
            try {
                val programmes = ArrayList<Programme>()
                for (source in sources.filter { it.kind == SourceKind.XTREAM }) {
                    runCatching {
                        programmes += Net.loadEpg(source, store.secrets.load("source:${source.id}"))
                    }
                }
                val byEpg = HashMap<String, MutableList<Channel>>()
                for (source in sources) {
                    for (channel in channelsOf(source.id)) {
                        channel.epgChannelId?.let { byEpg.getOrPut(it) { ArrayList() } += channel }
                    }
                }
                matches = Net.groupMatches(programmes, byEpg, settings.showAllProgrammes)
                ProblemLog.log("مباريات", "حُمّل دليل اليوم: ${matches.size} مباراة/برنامج")
                if (matches.isEmpty()) {
                    message = "لا مباريات في دليل اليوم. تأكد أن اشتراكك يوفر EPG وحُمّلت قنواته."
                }
            } catch (e: Exception) {
                message = e.message ?: "فشل تحميل دليل المباريات."
                ProblemLog.log("مباريات", "فشل تحميل الدليل: ${e.message}")
            } finally {
                matchesLoading = false
            }
        }
    }

    // MARK: التشغيل

    /** اختيار قناة صورة يشغّلها مباشرة دون زر تشغيل. */
    fun selectPicture(channel: Channel) {
        val ref = ChannelRef(channel.sourceId, channel.key, channel.name)
        val url = resolveUrl(ref)
        if (url == null) {
            message = "تعذّر بناء رابط القناة. حدّث المصدر وحاول مجدداً."
            return
        }
        videoRef = ref
        rememberRecent(channel)
        startSide(Side.VIDEO, url, channel.name)
        tab = Tab.PLAYER
    }

    fun selectPictureUrl(url: String, name: String = "رابط مباشر") {
        val clean = url.trim()
        if (clean.isBlank()) return
        videoRef = ChannelRef(directUrl = clean, channelName = name)
        startSide(Side.VIDEO, clean, name)
        tab = Tab.PLAYER
    }

    /** اختيار صوت: حماية الاتصال الواحد قبل فتح بث ثانٍ من نفس المصدر. */
    fun selectAudio(channel: Channel) {
        val ref = ChannelRef(channel.sourceId, channel.key, channel.name)
        val url = resolveUrl(ref)
        if (url == null) {
            message = "تعذّر بناء رابط قناة الصوت."
            return
        }
        val action = {
            audioRef = ref
            startSide(Side.AUDIO, url, channel.name)
        }
        if (needsSingleConnectionWarning(channel.sourceId)) {
            pendingSingleConnection = action
        } else {
            action()
        }
    }

    fun selectVoice(voice: AudioVoice) {
        val ref = ChannelRef(channelName = voice.name, voiceUrl = voice.url)
        val url = resolveUrl(ref) ?: return
        audioRef = ref
        startSide(Side.AUDIO, url, voice.name)
    }

    fun selectAudioUrl(url: String, name: String = "صوت مباشر") {
        val clean = url.trim()
        if (clean.isBlank()) return
        audioRef = ChannelRef(directUrl = clean, channelName = name)
        startSide(Side.AUDIO, clean, name)
    }

    private fun needsSingleConnectionWarning(audioSourceId: String): Boolean {
        if (!settings.singleConnectionProtection) return false
        val videoSourceId = videoRef?.sourceId ?: return false
        if (videoSourceId != audioSourceId || videoUrl == null) return false
        val max = sourceById(audioSourceId)?.maxConnections ?: return false
        return max <= 1
    }

    fun confirmPendingSingleConnection() {
        val action = pendingSingleConnection
        pendingSingleConnection = null
        ProblemLog.log("اتصال", "أكّد المستخدم فتح بث ثانٍ من مصدر حدّه اتصال واحد")
        action?.invoke()
    }

    fun cancelPendingSingleConnection() {
        pendingSingleConnection = null
    }

    private fun startSide(side: Side, url: String, name: String?) {
        val isVideo = side == Side.VIDEO
        val engine = if (isVideo) settings.videoEngine else settings.audioEngine
        if (isVideo) {
            videoTimeout?.cancel()
            videoPlayer?.release()
            videoUrl = url; videoName = name; videoReady = false; videoError = null
        } else {
            audioTimeout?.cancel()
            audioPlayer?.release()
            audioUrl = url; audioName = name; audioReady = false; audioError = null
        }
        playerGeneration++
        val player = createSidePlayer(appContext, engine, isVideo)
        player.onReady = {
            scope.launch {
                if (isVideo) { videoReady = true; videoTimeout?.cancel() }
                else { audioReady = true; audioTimeout?.cancel() }
                isPlaying = true
                ProblemLog.log("تشغيل", "جاهز طرف ${if (isVideo) "الصورة" else "الصوت"} بمحرك ${engine.title}")
            }
        }
        player.onError = { text ->
            scope.launch {
                if (isVideo) videoError = text else audioError = text
                ProblemLog.log("تشغيل", "فشل طرف ${if (isVideo) "الصورة" else "الصوت"} بمحرك ${engine.title}")
            }
        }
        if (isVideo) videoPlayer = player else audioPlayer = player
        applyVolumes()
        ProblemLog.log(
            "تشغيل",
            "تحميل ${if (isVideo) "الصورة" else "الصوت"} بمحرك ${engine.title} من مضيف ${hostOnly(url)}"
        )
        player.play(url)
        isPlaying = true
        val timeout = scope.launch {
            delay(30_000)
            val ready = if (isVideo) videoReady else audioReady
            if (!ready) {
                val text = "تأخر بدء ${if (isVideo) "الصورة" else "الصوت"} بمحرك ${engine.title}. أعد المحاولة أو بدّل المحرك من الإعدادات."
                if (isVideo) videoError = text else audioError = text
                ProblemLog.log("تشغيل", "مهلة طرف ${if (isVideo) "الصورة" else "الصوت"} بمحرك ${engine.title}")
            }
        }
        if (isVideo) videoTimeout = timeout else audioTimeout = timeout
    }

    fun retrySide(side: Side) {
        val url = (if (side == Side.VIDEO) videoUrl else audioUrl) ?: return
        val name = if (side == Side.VIDEO) videoName else audioName
        startSide(side, url, name)
    }

    fun stopSide(side: Side) {
        if (side == Side.VIDEO) {
            videoTimeout?.cancel(); videoPlayer?.release(); videoPlayer = null
            videoUrl = null; videoName = null; videoReady = false; videoRef = null
        } else {
            audioTimeout?.cancel(); audioPlayer?.release(); audioPlayer = null
            audioUrl = null; audioName = null; audioReady = false; audioRef = null
        }
        if (videoUrl == null && audioUrl == null) isPlaying = false
    }

    fun stopAll() {
        stopSide(Side.VIDEO)
        stopSide(Side.AUDIO)
        recheckJob?.cancel()
    }

    fun togglePlayPause() {
        if (isPlaying) {
            videoPlayer?.pause(); audioPlayer?.pause(); isPlaying = false
        } else {
            videoPlayer?.resume(); audioPlayer?.resume(); isPlaying = true
        }
    }

    fun videoSurfacePlayer(): SidePlayer? = videoPlayer

    private fun applyVolumes() {
        videoPlayer?.setVolume(settings.originalVolume)
        audioPlayer?.setVolume(settings.commentaryVolume)
    }

    /** صوت عربي داخلي من قناة الصورة نفسها إن توفر: اتصال واحد. */
    fun useInternalArabicAudio() {
        val player = videoPlayer as? ExoSidePlayer
        if (player == null) {
            message = "الصوت الداخلي يحتاج محرك صورة أندرويد (ExoPlayer). بدّله من الإعدادات."
            return
        }
        val found = player.preferArabicInternalAudio()
        if (found) {
            stopSide(Side.AUDIO)
            updateSettings { it.copy(originalVolume = 1f) }
            message = "فعّلت المسار الصوتي العربي الداخلي: اتصال واحد."
            ProblemLog.log("تشغيل", "اختير مسار صوت عربي داخلي")
        } else {
            message = "لا مسار صوت عربي داخلي في هذه القناة. اختر صوتاً من اشتراك ثانٍ أو صوتاً محفوظاً."
        }
    }

    // MARK: المزامنة

    /** إزاحة يدوية ±120: تقديم/تأخير الصوت نسبة للصورة. */
    fun setOffset(seconds: Double) {
        val clamped = seconds.coerceIn(-120.0, 120.0)
        val delta = clamped - offsetSeconds
        offsetSeconds = clamped
        if (delta == 0.0) return
        // إزاحة موجبة تعني تأخير التعليق: نرجع بالصوت للخلف إن أمكن،
        // وإلا نوقف الطرف المتقدم مؤقتاً بمقدار الفرق الصغير.
        val seeked = audioPlayer?.seekBySeconds(-delta) == true
        if (!seeked && kotlin.math.abs(delta) <= 30.0) {
            val ahead = if (delta > 0) audioPlayer else videoPlayer
            ahead?.pause()
            scope.launch {
                delay((kotlin.math.abs(delta) * 1000).toLong())
                if (isPlaying) ahead?.resume()
            }
        }
        syncNote = "إزاحة المزامنة ${clamped.toInt()} ثانية"
        ProblemLog.log("مزامنة", "إزاحة يدوية ${clamped.toInt()} ثانية")
    }

    /** مزامنة تلقائية من حافة HLS الحية حيث تنطبق على الطرفين. */
    fun autoSync() {
        val vUrl = videoUrl
        val aUrl = audioUrl
        if (vUrl == null || aUrl == null) {
            message = "شغّل الصورة والصوت أولاً ثم اطلب المزامنة التلقائية."
            return
        }
        scope.launch {
            busy = true
            try {
                val videoEdge = Net.hlsLiveEdgeMillis(vUrl)
                val audioEdge = Net.hlsLiveEdgeMillis(aUrl)
                if (videoEdge == null || audioEdge == null) {
                    syncNote = "المزامنة التلقائية لا تنطبق على هذا البث؛ استخدم الإزاحة اليدوية."
                    message = syncNote
                    return@launch
                }
                val diffSeconds = (audioEdge - videoEdge) / 1000.0
                setOffset(diffSeconds)
                syncNote = "مزامنة تلقائية: فرق الحافة ${diffSeconds.toInt()} ثانية"
                ProblemLog.log("مزامنة", "تلقائية من حافة HLS، فرق ${diffSeconds.toInt()} ثانية")
                if (settings.autoSyncRecheck) {
                    recheckJob?.cancel()
                    recheckJob = scope.launch {
                        while (true) {
                            delay(60_000)
                            if (videoUrl == null || audioUrl == null) break
                            autoSync()
                        }
                    }
                }
            } finally {
                busy = false
            }
        }
    }

    // MARK: مفضلة ومؤخراً ومدمجة

    fun toggleFavorite(channel: Channel) {
        val saved = SavedChannel(channel.sourceId, channel.key, channel.name, channel.group)
        if (favorites.any { it.id == saved.id }) {
            favorites.removeAll { it.id == saved.id }
        } else {
            favorites.add(0, saved)
        }
        persist()
    }

    fun isFavorite(channel: Channel): Boolean =
        favorites.any { it.sourceId == channel.sourceId && it.channelKey == channel.key }

    private fun rememberRecent(channel: Channel) {
        val saved = SavedChannel(channel.sourceId, channel.key, channel.name, channel.group)
        recent.removeAll { it.id == saved.id }
        recent.add(0, saved)
        while (recent.size > 30) recent.removeAt(recent.lastIndex)
        persist()
    }

    fun channelFor(saved: SavedChannel): Channel? =
        channelsOf(saved.sourceId).firstOrNull { it.key == saved.channelKey }

    fun saveMerged(name: String) {
        val vRef = videoRef
        val aRef = audioRef
        if (vRef == null || aRef == null) {
            message = "شغّل صورة وصوتاً أولاً ثم احفظهما قناة مدمجة."
            return
        }
        merged.add(
            0,
            MergedChannel(
                name = name.ifBlank { "${videoName.orEmpty()} + ${audioName.orEmpty()}" },
                videoRef = vRef, audioRef = aRef, offsetSeconds = offsetSeconds
            )
        )
        persist()
        message = "حُفظت القناة المدمجة."
    }

    fun applyMerged(item: MergedChannel) {
        val vUrl = resolveUrl(item.videoRef)
        if (vUrl == null) {
            message = "تعذّر حل رابط صورة القناة المدمجة؛ حدّث مصادرها."
            return
        }
        videoRef = item.videoRef
        offsetSeconds = item.offsetSeconds
        startSide(Side.VIDEO, vUrl, item.videoRef.channelName ?: item.name)
        if (item.useInternalAudio) {
            useInternalArabicAudio()
        } else {
            val aUrl = resolveUrl(item.audioRef)
            if (aUrl != null) {
                val action = {
                    audioRef = item.audioRef
                    startSide(Side.AUDIO, aUrl, item.audioRef.channelName)
                }
                val audioSourceId = item.audioRef.sourceId
                if (audioSourceId != null && needsSingleConnectionWarning(audioSourceId)) {
                    pendingSingleConnection = action
                } else {
                    action()
                }
            }
        }
        tab = Tab.PLAYER
    }

    fun deleteMerged(item: MergedChannel) {
        merged.removeAll { it.id == item.id }
        persist()
    }

    // MARK: أصوات محفوظة وتوكن

    fun audioToken(): String? = store.secrets.load("audioToken")

    fun saveAudioToken(token: String) {
        store.secrets.save("audioToken", token.trim())
        ProblemLog.log("صوتيات", if (token.isBlank()) "حُذف توكن الصوتيات" else "حُفظ توكن الصوتيات مشفراً")
    }

    fun importVoices(name: String, text: String): Int {
        val voices = Net.parseVoices(text)
        if (voices.isEmpty()) {
            message = "لم أجد أصواتاً في الملف/الرابط. تأكد أنه قائمة M3U أو رابط صوت مباشر."
            return 0
        }
        libraries.add(0, AudioLibrary(name = name.ifBlank { "أصوات محفوظة" }, voices = voices))
        persist()
        message = "حُفظت ${voices.size} صوتاً في «صوتياتي المحفوظة»."
        ProblemLog.log("استيراد صوتيات", "نجح استيراد ${voices.size} صوتاً")
        return voices.size
    }

    fun importVoicesFromLink(name: String, link: String) {
        val url = Net.applyToken(link.trim(), audioToken(), settings.tokenParamName)
        scope.launch {
            busy = true
            try {
                val text = Net.getText(url, maxBytes = 8 * 1024 * 1024)
                if (importVoices(name, text) == 0 && (link.startsWith("http://") || link.startsWith("https://"))) {
                    importVoices(name, link.trim())
                }
            } catch (e: Exception) {
                // رابط بث صوت واحد لا يُقرأ كنص: احفظه صوتاً واحداً كما هو.
                if (link.trim().startsWith("http")) {
                    importVoices(name, link.trim())
                } else {
                    message = e.message ?: "فشل جلب رابط الأصوات."
                }
                ProblemLog.log("استيراد صوتيات", "رابط لم يُقرأ كقائمة: ${e.message}")
            } finally {
                busy = false
            }
        }
    }

    fun deleteLibrary(library: AudioLibrary) {
        libraries.removeAll { it.id == library.id }
        persist()
    }

    val totalVoices: Int get() = libraries.sumOf { it.voices.size }

    // MARK: تصدير/استيراد وسجل

    fun exportJson(): String = store.exportJson(
        PersistedState(
            sources.toList(), favorites.toList(), recent.toList(),
            merged.toList(), libraries.toList(), settings
        )
    )

    fun importJson(text: String): Boolean {
        val imported = store.importJson(text) ?: run {
            message = "ملف المزامنة غير صالح."
            return false
        }
        // دمج اتحادي: لا يمسح المحلي، والعنصر المستورد يفوز عند تطابق المعرّف.
        fun <T> merge(current: List<T>, incoming: List<T>, id: (T) -> String): List<T> {
            val map = LinkedHashMap<String, T>()
            current.forEach { map[id(it)] = it }
            incoming.forEach { map[id(it)] = it }
            return map.values.toList()
        }
        val mergedSources = merge(sources.toList(), imported.sources) { it.id }
        sources.clear(); sources += mergedSources
        val mergedFav = merge(favorites.toList(), imported.favorites) { it.id }
        favorites.clear(); favorites += mergedFav
        val mergedRecent = merge(recent.toList(), imported.recent) { it.id }
        recent.clear(); recent += mergedRecent.take(30)
        val mergedMerged = merge(merged.toList(), imported.merged) { it.id }
        merged.clear(); merged += mergedMerged
        val mergedLibs = merge(libraries.toList(), imported.libraries) { it.id }
        libraries.clear(); libraries += mergedLibs
        settings = imported.settings
        persist()
        sources.forEach { if (channelsBySource[it.id] == null) loadChannels(it, silent = true) }
        message = "استُوردت بيانات المزامنة. كلمات المرور والتوكن لا تُصدَّر؛ أعد إدخالها إن لزم."
        ProblemLog.log("مزامنة بيانات", "استُورد ملف مزامنة، مصادر ${sources.size}")
        return true
    }

    fun clearAllData() {
        stopAll()
        sources.forEach { store.secrets.delete("source:${it.id}") }
        store.secrets.delete("audioToken")
        sources.clear(); favorites.clear(); recent.clear()
        merged.clear(); libraries.clear(); channelsBySource.clear()
        settings = AppSettings()
        channelsVersion++
        persist()
        ProblemLog.log("إعدادات", "مُسحت كل البيانات المحلية")
    }

    fun release() {
        recheckJob?.cancel()
        videoPlayer?.release()
        audioPlayer?.release()
    }
}
