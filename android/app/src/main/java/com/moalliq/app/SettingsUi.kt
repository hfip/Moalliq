package com.moalliq.app

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.material3.OutlinedTextField
import androidx.compose.foundation.shape.RoundedCornerShape

@Composable
private fun Field(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    password: Boolean = false
) {
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        label = { Text(label) },
        singleLine = true,
        visualTransformation = if (password) PasswordVisualTransformation() else
            androidx.compose.ui.text.input.VisualTransformation.None,
        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
        shape = RoundedCornerShape(14.dp)
    )
}

@Composable
private fun ToggleRow(title: String, subtitle: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    FocusCard(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(title, fontWeight = FontWeight.Bold, color = TextMain)
                Text(subtitle, color = TextDim, fontSize = 13.sp)
            }
            Switch(checked = checked, onCheckedChange = onChange)
        }
    }
}

@Composable
fun SettingsScreen(state: AppState, isTv: Boolean) {
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current

    var sourceKind by remember { mutableIntStateOf(0) } // 0 Xtream 1 M3U
    var sourceName by remember { mutableStateOf("") }
    var host by remember { mutableStateOf("") }
    var username by remember { mutableStateOf("") }
    var password by remember { mutableStateOf("") }
    var playlistUrl by remember { mutableStateOf("") }

    var voiceName by remember { mutableStateOf("") }
    var voiceLink by remember { mutableStateOf("") }
    var token by remember { mutableStateOf("") }
    var tokenParam by remember { mutableStateOf(state.settings.tokenParamName) }
    var showLog by remember { mutableStateOf(false) }
    var confirmClear by remember { mutableStateOf(false) }

    val voiceFileLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument()
    ) { uri: Uri? ->
        if (uri != null) {
            val text = runCatching {
                context.contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
            }.getOrNull()
            if (text.isNullOrBlank()) {
                state.message = "تعذّرت قراءة الملف."
                ProblemLog.log("منتقي الملفات", "فشل قراءة ملف أصوات")
            } else {
                ProblemLog.log("منتقي الملفات", "اختير ملف أصوات بحجم ${text.length} حرفاً")
                state.importVoices(voiceName.ifBlank { "أصوات من ملف" }, text)
            }
        }
    }
    val exportLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.CreateDocument("application/json")
    ) { uri: Uri? ->
        if (uri != null) {
            val ok = runCatching {
                context.contentResolver.openOutputStream(uri)?.use {
                    it.write(state.exportJson().toByteArray(Charsets.UTF_8))
                }
            }.isSuccess
            state.message = if (ok) {
                "صُدّر ملف المزامنة. كلمات المرور والتوكن لا تُصدَّر أبداً."
            } else {
                "فشل تصدير ملف المزامنة."
            }
        }
    }
    val importLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument()
    ) { uri: Uri? ->
        if (uri != null) {
            val text = runCatching {
                context.contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
            }.getOrNull()
            if (text.isNullOrBlank()) state.message = "تعذّرت قراءة ملف المزامنة."
            else state.importJson(text)
        }
    }

    Column(Modifier.fillMaxSize()) {
        PageTitle("الإعدادات", "المصادر والمحركات والأصوات والمزامنة", isTv)
        LazyColumn(Modifier.fillMaxSize()) {
            item {
                Text(
                    "محركات التشغيل",
                    fontSize = 20.sp, fontWeight = FontWeight.Bold, color = TextMain,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)
                )
                EngineChoiceBox(
                    title = "محرك الصورة",
                    selected = state.settings.videoEngine,
                    androidLabel = "مشغّل أندرويد"
                ) { engine -> state.updateSettings { it.copy(videoEngine = engine) } }
                EngineChoiceBox(
                    title = "محرك الصوت",
                    selected = state.settings.audioEngine,
                    androidLabel = "مشغّل أندرويد"
                ) { engine -> state.updateSettings { it.copy(audioEngine = engine) } }
            }
            item {
                Text(
                    "إضافة مصدر",
                    fontSize = 20.sp, fontWeight = FontWeight.Bold, color = TextMain,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)
                )
                ChipRow(listOf("اشتراك Xtream", "قائمة M3U"), sourceKind) { sourceKind = it }
                Field(sourceName, { sourceName = it }, "اسم المصدر (اختياري)")
                if (sourceKind == 0) {
                    Field(host, { host = it }, "رابط الخادم")
                    Field(username, { username = it }, "اسم المستخدم")
                    Field(password, { password = it }, "كلمة المرور", password = true)
                } else {
                    Field(playlistUrl, { playlistUrl = it }, "رابط قائمة M3U")
                }
                Row(Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) {
                    PrimaryButton("إضافة المصدر") {
                        val ok = state.addSource(
                            name = sourceName,
                            kind = if (sourceKind == 0) SourceKind.XTREAM else SourceKind.M3U,
                            host = host, username = username,
                            password = password, playlistUrl = playlistUrl
                        )
                        if (ok) {
                            sourceName = ""; host = ""; username = ""
                            password = ""; playlistUrl = ""
                        }
                    }
                }
            }
            item {
                Text(
                    "مصادري (${state.sources.size})",
                    fontSize = 20.sp, fontWeight = FontWeight.Bold, color = TextMain,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)
                )
                if (state.sources.isEmpty()) EmptyNote("لا مصادر محفوظة بعد.")
            }
            items(state.sources.size) { index ->
                val source = state.sources[index]
                FocusCard(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp)) {
                    Column {
                        Text(source.name, fontWeight = FontWeight.Bold, color = TextMain, fontSize = 17.sp)
                        Text(
                            buildString {
                                append(source.kind.title)
                                append(" • ${state.channelsOf(source.id).size} قناة")
                                source.maxConnections?.let { append(" • حد الاتصالات $it") }
                                if (source.id == state.settings.defaultVideoSourceId) append(" • صورة افتراضي")
                                if (source.id == state.settings.defaultAudioSourceId) append(" • صوت افتراضي")
                            },
                            color = TextDim
                        )
                        Spacer(Modifier.height(8.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            GhostButton("تحديث") { state.loadChannels(source) }
                            GhostButton("صورة افتراضي") {
                                state.updateSettings { it.copy(defaultVideoSourceId = source.id) }
                            }
                            GhostButton("صوت افتراضي") {
                                state.updateSettings { it.copy(defaultAudioSourceId = source.id) }
                            }
                            GhostButton("حذف") { state.deleteSource(source) }
                        }
                    }
                }
            }
            item {
                Text(
                    "مصدر ملف خارجي من الجوال",
                    fontSize = 20.sp, fontWeight = FontWeight.Bold, color = TextMain,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)
                )
                Field(voiceName, { voiceName = it }, "اسم مكتبة الأصوات (اختياري)")
                Row(
                    Modifier.padding(horizontal = 16.dp, vertical = 6.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    PrimaryButton("استيراد ملف M3U") {
                        voiceFileLauncher.launch(arrayOf("*/*"))
                    }
                }
                Field(voiceLink, { voiceLink = it }, "رابط قائمة أصوات أو صوت مباشر")
                Row(Modifier.padding(horizontal = 16.dp, vertical = 6.dp)) {
                    PrimaryButton("حفظ كل صوتيات الرابط") {
                        state.importVoicesFromLink(voiceName.ifBlank { "أصوات من رابط" }, voiceLink)
                    }
                }
                FocusCard(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
                    Text(
                        "صوتياتي المحفوظة (${state.totalVoices} صوتاً)",
                        fontWeight = FontWeight.Bold, color = TextMain, fontSize = 17.sp
                    )
                }
            }
            items(state.libraries.size) { index ->
                val library = state.libraries[index]
                FocusCard(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(library.name, fontWeight = FontWeight.Bold, color = TextMain)
                            Text("${library.voices.size} صوتاً", color = TextDim)
                        }
                        GhostButton("حذف") { state.deleteLibrary(library) }
                    }
                }
            }
            item {
                Text(
                    "توكن الصوتيات",
                    fontSize = 20.sp, fontWeight = FontWeight.Bold, color = TextMain,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)
                )
                Text(
                    "توكنك الخاص يُحفظ مشفراً على جهازك فقط ويُضاف لروابط الأصوات عند الحاجة. لا تشاركه مع أحد.",
                    color = TextDim,
                    modifier = Modifier.padding(horizontal = 16.dp)
                )
                Field(token, { token = it }, "التوكن", password = true)
                Field(tokenParam, { tokenParam = it }, "اسم معامل التوكن")
                Row(
                    Modifier.padding(horizontal = 16.dp, vertical = 6.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    PrimaryButton("حفظ التوكن") {
                        state.saveAudioToken(token)
                        state.updateSettings {
                            it.copy(tokenParamName = tokenParam.ifBlank { "token" })
                        }
                        token = ""
                        state.message = "حُفظ التوكن مشفراً."
                    }
                    GhostButton("حذف التوكن") {
                        state.saveAudioToken("")
                        state.message = "حُذف التوكن."
                    }
                }
            }
            item {
                Text(
                    "المزامنة والحماية",
                    fontSize = 20.sp, fontWeight = FontWeight.Bold, color = TextMain,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)
                )
                ToggleRow(
                    "حماية الاتصال الواحد",
                    "تحذير قبل فتح صوت من نفس اشتراك الصورة إن كان حدّه اتصالاً واحداً",
                    state.settings.singleConnectionProtection
                ) { value -> state.updateSettings { it.copy(singleConnectionProtection = value) } }
                ToggleRow(
                    "إعادة فحص المزامنة كل دقيقة",
                    "بعد مزامنة تلقائية ناجحة من حافة HLS",
                    state.settings.autoSyncRecheck
                ) { value -> state.updateSettings { it.copy(autoSyncRecheck = value) } }
                ToggleRow(
                    "إظهار كل البرامج في المباريات",
                    "بدل برامج المباريات فقط من دليل EPG",
                    state.settings.showAllProgrammes
                ) { value -> state.updateSettings { it.copy(showAllProgrammes = value) } }
                FocusCard(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
                    Column {
                        Text("مزامنة البيانات بين الأجهزة", fontWeight = FontWeight.Bold, color = TextMain)
                        Text(
                            "iCloud غير متاح على أندرويد، فالمزامنة هنا بملف تصدير/استيراد: " +
                                "الاشتراكات والمفضلة والمدمجة والأصوات والإعدادات، بلا كلمات مرور ولا توكن.",
                            color = TextDim
                        )
                        Spacer(Modifier.height(8.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            PrimaryButton("تصدير ملف مزامنة") {
                                exportLauncher.launch("moalliq-sync.json")
                            }
                            GhostButton("استيراد ملف مزامنة") {
                                importLauncher.launch(arrayOf("application/json", "*/*"))
                            }
                        }
                    }
                }
            }
            item {
                Text(
                    "سجل المشاكل",
                    fontSize = 20.sp, fontWeight = FontWeight.Bold, color = TextMain,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)
                )
                Row(
                    Modifier.padding(horizontal = 16.dp, vertical = 6.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    PrimaryButton("نسخ السجل") {
                        clipboard.setText(AnnotatedString(ProblemLog.text()))
                        state.message = "نُسخ سجل المشاكل المنقّح."
                    }
                    GhostButton("عرض السجل") { showLog = true }
                    GhostButton("مسح السجل") {
                        ProblemLog.clear()
                        state.message = "مُسح سجل المشاكل."
                    }
                }
                Spacer(Modifier.height(16.dp))
                Row(Modifier.padding(horizontal = 16.dp)) {
                    GhostButton("مسح كل البيانات") { confirmClear = true }
                }
                Spacer(Modifier.height(24.dp))
                Text(
                    "معلّق Moalliq 3.4.0 — صورة من اشتراكك وتعليق عربي من مصدرك، بلا قنوات مدمجة.",
                    color = TextDim,
                    modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp)
                )
                Spacer(Modifier.height(32.dp))
            }
        }
    }

    if (showLog) {
        AlertDialog(
            onDismissRequest = { showLog = false },
            title = { Text("سجل المشاكل") },
            text = {
                LazyColumn(Modifier.height(420.dp)) {
                    item { Text(ProblemLog.text(), fontSize = 12.sp) }
                }
            },
            confirmButton = {
                TextButton(onClick = {
                    clipboard.setText(AnnotatedString(ProblemLog.text()))
                }) { Text("نسخ") }
            },
            dismissButton = {
                TextButton(onClick = { showLog = false }) { Text("إغلاق") }
            }
        )
    }
    if (confirmClear) {
        AlertDialog(
            onDismissRequest = { confirmClear = false },
            title = { Text("مسح كل البيانات؟") },
            text = { Text("ستُحذف المصادر والأصوات والمفضلة والمدمجة وكلمات المرور والتوكن من هذا الجهاز.") },
            confirmButton = {
                TextButton(onClick = {
                    state.clearAllData()
                    confirmClear = false
                    state.message = "مُسحت كل البيانات."
                }) { Text("مسح") }
            },
            dismissButton = {
                TextButton(onClick = { confirmClear = false }) { Text("إلغاء") }
            }
        )
    }
}
