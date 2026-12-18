package com.moalliq.app

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

private fun timeLabel(millis: Long): String =
    SimpleDateFormat("HH:mm", Locale.US).format(Date(millis))

@Composable
fun MatchesScreen(state: AppState, isTv: Boolean, onSwitchAudio: () -> Unit) {
    var query by remember { mutableStateOf("") }
    var filter by remember { mutableIntStateOf(0) } // 0 الكل 1 الآن 2 القادمة
    val shown = remember(state.matches, query, filter) {
        state.matches.filter { match ->
            val matchesQuery = query.isBlank() || match.title.contains(query, true)
            val matchesFilter = when (filter) {
                1 -> match.isLiveNow
                2 -> match.startMillis > System.currentTimeMillis()
                else -> true
            }
            matchesQuery && matchesFilter
        }
    }
    Column(Modifier.fillMaxSize()) {
        PageTitle("مباريات اليوم", "من دليل EPG اشتراكك؛ اختر قناة الصورة ثم بدّل الصوت", isTv)
        Row(Modifier.padding(horizontal = 16.dp)) {
            PrimaryButton(if (state.matchesLoading) "جارٍ التحميل…" else "تحديث الدليل") {
                state.loadMatches()
            }
        }
        SearchField(query, { query = it }, "بحث في المباريات")
        ChipRow(listOf("الكل", "الآن", "القادمة"), filter) { filter = it }
        if (state.matchesLoading) {
            Box(Modifier.fillMaxWidth().padding(24.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(color = AccentPink)
            }
        }
        LazyColumn(Modifier.fillMaxSize()) {
            if (shown.isEmpty() && !state.matchesLoading) {
                item {
                    EmptyNote(
                        if (state.sources.isEmpty()) {
                            "أضف اشتراكك من الإعدادات أولاً، ثم حدّث الدليل."
                        } else {
                            "لا مباريات ظاهرة. حدّث الدليل أو فعّل «إظهار كل البرامج» من الإعدادات."
                        }
                    )
                }
            }
            items(shown, key = { it.title + it.startMillis + (it.channels.firstOrNull()?.id ?: "") }) { match ->
                FocusCard(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
                    Column {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            StatusDot(match.isLiveNow, true)
                            Spacer(Modifier.padding(horizontal = 4.dp))
                            Text(
                                match.title,
                                fontSize = if (isTv) 22.sp else 18.sp,
                                fontWeight = FontWeight.Bold,
                                color = TextMain,
                                modifier = Modifier.weight(1f)
                            )
                            Text(
                                if (match.isLiveNow) "مباشر الآن" else timeLabel(match.startMillis),
                                color = if (match.isLiveNow) OkGreen else TextDim,
                                fontWeight = FontWeight.Bold
                            )
                        }
                        Text(
                            "${timeLabel(match.startMillis)} – ${timeLabel(match.stopMillis)} • ${match.channels.size} قناة ناقلة",
                            color = TextDim, fontSize = 13.sp
                        )
                        Spacer(Modifier.height(8.dp))
                        match.channels.take(12).forEach { channel ->
                            Row(
                                Modifier.fillMaxWidth().padding(vertical = 3.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Column(Modifier.weight(1f)) {
                                    Text(channel.name, color = TextMain, maxLines = 1)
                                    channel.numberLabel?.let {
                                        Text(it, color = TextDim, fontSize = 12.sp)
                                    }
                                }
                                GhostButton("صوت") { state.selectAudio(channel) }
                                Spacer(Modifier.padding(horizontal = 4.dp))
                                PrimaryButton("صورة") { state.selectPicture(channel) }
                            }
                        }
                        if (match.channels.size > 12) {
                            Text("و${match.channels.size - 12} قناة أخرى في صفحة القنوات", color = TextDim)
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun ChannelsScreen(state: AppState, isTv: Boolean) {
    var query by remember { mutableStateOf("") }
    var scope by remember { mutableIntStateOf(0) } // 0 الكل 1 رياضية 2 مفضلة 3 مؤخراً
    var sourceId by remember { mutableStateOf<String?>(null) }
    var category by remember { mutableStateOf<String?>(null) }
    var visibleCount by remember { mutableIntStateOf(200) }

    val activeSourceId = sourceId ?: state.settings.defaultVideoSourceId
        ?: state.sources.firstOrNull()?.id
    val all = state.channelsOf(activeSourceId)
    val categories = remember(all, state.channelsVersion) {
        all.mapNotNull { it.group }.distinct().sorted()
    }
    val filtered = remember(all, query, scope, category, state.favorites.size, state.recent.size) {
        val base = when (scope) {
            1 -> all.filter { isSportsChannel(it) }
            2 -> state.favorites.mapNotNull { state.channelFor(it) }
                .filter { it.sourceId == activeSourceId }
            3 -> state.recent.mapNotNull { state.channelFor(it) }
                .filter { it.sourceId == activeSourceId }
            else -> all
        }
        val q = normalizeDigits(query.trim())
        base.filter { channel ->
            (category == null || channel.group == category) &&
                (q.isBlank() ||
                    channel.name.contains(q, true) ||
                    channel.number?.toString() == q ||
                    channel.streamId?.toString() == q)
        }.sortedWith(
            compareByDescending<Channel> { q.isNotBlank() && it.number?.toString() == q }
                .thenBy { it.number ?: Int.MAX_VALUE }
                .thenBy { it.name }
        )
    }

    Column(Modifier.fillMaxSize()) {
        PageTitle("القنوات", "${all.size} قناة في المصدر الحالي؛ الصورة تشتغل مباشرة عند الاختيار", isTv)
        if (state.sources.isEmpty()) {
            EmptyNote("لا مصادر بعد. أضف اشتراك Xtream أو قائمة M3U من الإعدادات.")
            return@Column
        }
        ChipRow(
            state.sources.map { it.name },
            state.sources.indexOfFirst { it.id == activeSourceId }.coerceAtLeast(0)
        ) { index ->
            sourceId = state.sources[index].id
            category = null
            visibleCount = 200
            if (state.channelsOf(sourceId).isEmpty()) state.loadChannels(state.sources[index])
        }
        SearchField(query, { query = it; visibleCount = 200 }, "بحث بالاسم أو رقم القناة")
        ChipRow(listOf("الكل", "رياضية", "المفضلة", "مؤخراً"), scope) {
            scope = it; visibleCount = 200
        }
        if (categories.isNotEmpty()) {
            ChipRow(
                listOf("كل الفئات") + categories.take(30),
                category?.let { categories.indexOf(it) + 1 }?.takeIf { it > 0 } ?: 0
            ) { index -> category = if (index == 0) null else categories[index - 1] }
        }
        LazyColumn(Modifier.fillMaxSize()) {
            if (filtered.isEmpty()) {
                item { EmptyNote("لا قنوات مطابقة. حدّث المصدر من الإعدادات أو غيّر البحث.") }
            }
            items(filtered.take(visibleCount), key = { it.id }) { channel ->
                ChannelRow(
                    channel = channel,
                    isTv = isTv,
                    isFavorite = state.isFavorite(channel),
                    onPicture = { state.selectPicture(channel) },
                    onAudio = { state.selectAudio(channel) },
                    onFavorite = { state.toggleFavorite(channel) }
                )
            }
            if (filtered.size > visibleCount) {
                item {
                    Box(Modifier.fillMaxWidth().padding(16.dp), contentAlignment = Alignment.Center) {
                        PrimaryButton("عرض المزيد (${filtered.size - visibleCount})") {
                            visibleCount += 200
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun PlayerScreen(state: AppState, isTv: Boolean, onSwitchAudio: () -> Unit) {
    var directVideo by remember { mutableStateOf("") }
    var mergedName by remember { mutableStateOf("") }
    val context = LocalContext.current

    Column(Modifier.fillMaxSize()) {
        PageTitle("المشغّل", "صورة أجنبية مع تعليق عربي من مصدر آخر", isTv)
        LazyColumn(Modifier.fillMaxSize()) {
            item {
                FocusCard(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
                    Column {
                        Box(
                            Modifier
                                .fillMaxWidth()
                                .aspectRatio(16f / 9f)
                                .background(Color.Black),
                            contentAlignment = Alignment.Center
                        ) {
                            if (state.videoUrl != null) {
                                key(state.videoUrl, state.settings.videoEngine, state.playerGeneration) {
                                    AndroidView(
                                        factory = { ctx ->
                                            state.videoSurfacePlayer()?.createSurface(ctx)
                                                ?: android.view.View(ctx)
                                        },
                                        modifier = Modifier.fillMaxSize()
                                    )
                                }
                                if (!state.videoReady) {
                                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                        CircularProgressIndicator(color = AccentPink)
                                        Text("جارٍ تحميل الصورة…", color = TextMain)
                                    }
                                }
                            } else {
                                Text("اختر قناة صورة من المباريات أو القنوات", color = TextDim)
                            }
                        }
                        Spacer(Modifier.height(10.dp))
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            StatusDot(state.videoReady, state.videoUrl != null)
                            Spacer(Modifier.padding(horizontal = 4.dp))
                            Text(
                                "الصورة: ${state.videoName ?: "لا شيء"} • ${state.settings.videoEngine.title}",
                                color = TextMain, modifier = Modifier.weight(1f)
                            )
                        }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            StatusDot(state.audioReady, state.audioUrl != null)
                            Spacer(Modifier.padding(horizontal = 4.dp))
                            Text(
                                "الصوت: ${state.audioName ?: "لا شيء"} • ${state.settings.audioEngine.title}",
                                color = TextMain, modifier = Modifier.weight(1f)
                            )
                        }
                        state.videoError?.let { Text(it, color = WarnRed) }
                        state.audioError?.let { Text(it, color = WarnRed) }
                        state.syncNote?.let { Text(it, color = TextDim) }
                        Spacer(Modifier.height(10.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            PrimaryButton(if (state.isPlaying) "إيقاف مؤقت" else "تشغيل") {
                                state.togglePlayPause()
                            }
                            GhostButton("تبديل الصوت") { onSwitchAudio() }
                            GhostButton("إيقاف الكل") { state.stopAll() }
                        }
                        Spacer(Modifier.height(8.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            GhostButton("إعادة الصورة") { state.retrySide(Side.VIDEO) }
                            GhostButton("إعادة الصوت") { state.retrySide(Side.AUDIO) }
                            GhostButton("صوت عربي داخلي") { state.useInternalArabicAudio() }
                        }
                    }
                }
            }
            item {
                FocusCard(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
                    Column {
                        Text("صوت القناة الأصلي", fontWeight = FontWeight.Bold, color = TextMain)
                        Slider(
                            value = state.settings.originalVolume,
                            onValueChange = { v ->
                                state.updateSettings { it.copy(originalVolume = v) }
                            }
                        )
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            GhostButton("كتم الأصلي") {
                                state.updateSettings { it.copy(originalVolume = 0f) }
                            }
                            GhostButton("الأصلي كامل") {
                                state.updateSettings { it.copy(originalVolume = 1f) }
                            }
                        }
                        Spacer(Modifier.height(8.dp))
                        Text("مستوى التعليق", fontWeight = FontWeight.Bold, color = TextMain)
                        Slider(
                            value = state.settings.commentaryVolume,
                            onValueChange = { v ->
                                state.updateSettings { it.copy(commentaryVolume = v) }
                            }
                        )
                    }
                }
            }
            item {
                FocusCard(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
                    Column {
                        Text(
                            "المزامنة: إزاحة ${state.offsetSeconds.toInt()} ثانية",
                            fontWeight = FontWeight.Bold, color = TextMain
                        )
                        Slider(
                            value = state.offsetSeconds.toFloat(),
                            onValueChange = { state.setOffset(it.toDouble()) },
                            valueRange = -120f..120f
                        )
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            listOf(-10, -1, 1, 10).forEach { step ->
                                GhostButton(if (step > 0) "+$step" else "$step") {
                                    state.setOffset(state.offsetSeconds + step)
                                }
                            }
                            GhostButton("تصفير") { state.setOffset(0.0) }
                        }
                        Spacer(Modifier.height(8.dp))
                        PrimaryButton("مزامنة تلقائية") { state.autoSync() }
                    }
                }
            }
            item {
                FocusCard(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
                    Column {
                        Text("رابط صورة مباشر", fontWeight = FontWeight.Bold, color = TextMain)
                        SearchField(directVideo, { directVideo = it }, "الصق رابط HLS/TS")
                        PrimaryButton("تشغيل الرابط") { state.selectPictureUrl(directVideo) }
                        Spacer(Modifier.height(12.dp))
                        Text("حفظ كقناة مدمجة", fontWeight = FontWeight.Bold, color = TextMain)
                        SearchField(mergedName, { mergedName = it }, "اسم القناة المدمجة (اختياري)")
                        PrimaryButton("حفظ المدمجة") { state.saveMerged(mergedName) }
                    }
                }
            }
        }
    }
    DisposableEffect(Unit) { onDispose { } }
}

@Composable
fun MergedScreen(state: AppState, isTv: Boolean) {
    Column(Modifier.fillMaxSize()) {
        PageTitle("القنوات المدمجة", "صورة وصوت محفوظان مع إزاحة المزامنة", isTv)
        LazyColumn(Modifier.fillMaxSize()) {
            if (state.merged.isEmpty()) {
                item { EmptyNote("لا قنوات مدمجة بعد. شغّل صورة وصوتاً في المشغّل ثم احفظهما.") }
            }
            items(state.merged, key = { it.id }) { item ->
                FocusCard(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
                    Column {
                        Text(item.name, fontSize = 18.sp, fontWeight = FontWeight.Bold, color = TextMain)
                        Text(
                            "الصورة: ${item.videoRef.channelName ?: "رابط"} • الصوت: ${item.audioRef.channelName ?: "رابط"} • إزاحة ${item.offsetSeconds.toInt()} ث",
                            color = TextDim
                        )
                        Spacer(Modifier.height(8.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            PrimaryButton("تشغيل") { state.applyMerged(item) }
                            GhostButton("حذف") { state.deleteMerged(item) }
                        }
                    }
                }
            }
        }
    }
}

/** تبديل الصوت بخطوتين: اشتراكات أولاً ثم قنوات للصوت فقط، مع أصوات محفوظة. */
@Composable
fun AudioSwitchDialog(state: AppState, isTv: Boolean, onDismiss: () -> Unit) {
    var step by remember { mutableIntStateOf(0) } // 0 مصادر 1 قنوات 2 أصوات محفوظة
    var sourceId by remember { mutableStateOf<String?>(null) }
    var query by remember { mutableStateOf("") }
    var sportsOnly by remember { mutableStateOf(true) }
    var directAudio by remember { mutableStateOf("") }

    Dialog(onDismissRequest = onDismiss) {
        Column(
            Modifier
                .fillMaxWidth()
                .background(Bg)
                .padding(16.dp)
        ) {
            Text(
                when (step) {
                    0 -> "تبديل الصوت: اختر اشتراك الصوت"
                    1 -> "اختر قناة الصوت فقط"
                    else -> "صوتياتي المحفوظة (${state.totalVoices} صوتاً)"
                },
                fontSize = 22.sp, fontWeight = FontWeight.Bold, color = TextMain
            )
            Spacer(Modifier.height(10.dp))
            when (step) {
                0 -> {
                    LazyColumn(Modifier.height(420.dp)) {
                        items(state.sources, key = { it.id }) { source ->
                            val isVideoSource = source.id == state.videoRef?.sourceId
                            FocusCard(
                                Modifier.fillMaxWidth().padding(vertical = 4.dp),
                                selected = source.id == state.settings.defaultAudioSourceId,
                                onClick = {
                                    sourceId = source.id
                                    if (state.channelsOf(source.id).isEmpty()) {
                                        state.loadChannels(source)
                                    }
                                    step = 1
                                }
                            ) {
                                Column {
                                    Text(source.name, fontWeight = FontWeight.Bold, color = TextMain)
                                    Text(
                                        buildString {
                                            append(source.kind.title)
                                            append(" • ${state.channelsOf(source.id).size} قناة")
                                            if (isVideoSource) append(" • مصدر الصورة الحالي")
                                            source.maxConnections?.let { append(" • حد الاتصالات $it") }
                                        },
                                        color = TextDim
                                    )
                                }
                            }
                        }
                        item {
                            FocusCard(
                                Modifier.fillMaxWidth().padding(vertical = 4.dp),
                                onClick = { step = 2 }
                            ) {
                                Text(
                                    "صوتياتي المحفوظة (${state.totalVoices} صوتاً)",
                                    fontWeight = FontWeight.Bold, color = TextMain
                                )
                            }
                        }
                        item {
                            Column(Modifier.padding(vertical = 8.dp)) {
                                SearchField(directAudio, { directAudio = it }, "رابط صوت مباشر")
                                PrimaryButton("تشغيل رابط الصوت") {
                                    state.selectAudioUrl(directAudio)
                                    onDismiss()
                                }
                            }
                        }
                    }
                }
                1 -> {
                    SearchField(query, { query = it }, "بحث بالاسم أو رقم القناة")
                    ChipRow(
                        listOf("رياضية فقط", "كل القنوات"),
                        if (sportsOnly) 0 else 1
                    ) { sportsOnly = it == 0 }
                    val q = normalizeDigits(query.trim())
                    val channels = state.channelsOf(sourceId).filter { channel ->
                        (!sportsOnly || isSportsChannel(channel)) &&
                            (q.isBlank() || channel.name.contains(q, true) ||
                                channel.number?.toString() == q ||
                                channel.streamId?.toString() == q)
                    }.sortedWith(
                        compareByDescending<Channel> { q.isNotBlank() && it.number?.toString() == q }
                            .thenBy { it.number ?: Int.MAX_VALUE }
                    )
                    LazyColumn(Modifier.height(380.dp)) {
                        if (channels.isEmpty()) {
                            item { EmptyNote("لا قنوات مطابقة، أو القنوات لم تُحمّل بعد.") }
                        }
                        items(channels.take(300), key = { it.id }) { channel ->
                            FocusCard(
                                Modifier.fillMaxWidth().padding(vertical = 4.dp),
                                onClick = {
                                    state.selectAudio(channel)
                                    onDismiss()
                                }
                            ) {
                                Column {
                                    Text(channel.name, fontWeight = FontWeight.Bold, color = TextMain)
                                    val meta = listOfNotNull(channel.numberLabel, channel.group)
                                        .joinToString(" • ")
                                    if (meta.isNotBlank()) Text(meta, color = TextDim)
                                }
                            }
                        }
                    }
                    GhostButton("رجوع للاشتراكات") { step = 0 }
                }
                else -> {
                    SearchField(query, { query = it }, "بحث في الأصوات المحفوظة")
                    LazyColumn(Modifier.height(420.dp)) {
                        if (state.libraries.isEmpty()) {
                            item { EmptyNote("لا أصوات محفوظة. استورد ملفاً أو رابطاً من الإعدادات.") }
                        }
                        state.libraries.forEach { library ->
                            item(key = "lib-${library.id}") {
                                Text(
                                    "${library.name} (${library.voices.size})",
                                    fontWeight = FontWeight.Bold, color = AccentOrange,
                                    modifier = Modifier.padding(vertical = 8.dp)
                                )
                            }
                            items(
                                library.voices.filter {
                                    query.isBlank() || it.name.contains(query, true)
                                },
                                key = { it.id }
                            ) { voice ->
                                FocusCard(
                                    Modifier.fillMaxWidth().padding(vertical = 4.dp),
                                    onClick = {
                                        state.selectVoice(voice)
                                        onDismiss()
                                    }
                                ) {
                                    Text(voice.name, fontWeight = FontWeight.Bold, color = TextMain)
                                }
                            }
                        }
                    }
                    GhostButton("رجوع") { step = 0 }
                }
            }
            Spacer(Modifier.height(10.dp))
            TextButton(onClick = onDismiss) { Text("إغلاق", color = TextDim) }
        }
    }
}

@Composable
fun SingleConnectionDialog(state: AppState) {
    if (state.pendingSingleConnection == null) return
    AlertDialog(
        onDismissRequest = { state.cancelPendingSingleConnection() },
        title = { Text("حماية الاتصال الواحد") },
        text = {
            Text(
                "الصورة والصوت من نفس الاشتراك وحدّه اتصال واحد؛ فتح بث ثانٍ قد يوقف أحدهما " +
                    "أو يعرّض حسابك للحظر. الأفضل صوت من اشتراك ثانٍ أو صوت محفوظ أو مسار عربي داخلي."
            )
        },
        confirmButton = {
            TextButton(onClick = { state.confirmPendingSingleConnection() }) {
                Text("افتح رغم ذلك")
            }
        },
        dismissButton = {
            TextButton(onClick = { state.cancelPendingSingleConnection() }) { Text("إلغاء") }
        }
    )
}
