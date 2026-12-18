package com.moalliq.app

import android.app.Application
import android.app.UiModeManager
import android.content.Context
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

class MoalliqApplication : Application()

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val isTv = isTelevision(this)
        setContent {
            MaterialTheme(colorScheme = MoalliqScheme) {
                CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Rtl) {
                    MoalliqApp(isTv)
                }
            }
        }
    }

    private fun isTelevision(context: Context): Boolean {
        val uiMode = context.getSystemService(Context.UI_MODE_SERVICE) as? UiModeManager
        if (uiMode?.currentModeType == Configuration.UI_MODE_TYPE_TELEVISION) return true
        return context.packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK)
    }
}

@Composable
private fun MoalliqApp(isTv: Boolean) {
    val context = LocalContext.current
    val state = remember { AppState(context.applicationContext) }
    var showAudioSwitch by remember { mutableStateOf(false) }
    val snackbar = remember { SnackbarHostState() }

    DisposableEffect(Unit) {
        onDispose { state.release() }
    }
    LaunchedEffect(state.message) {
        val text = state.message ?: return@LaunchedEffect
        snackbar.showSnackbar(text)
        state.message = null
    }

    val content: @Composable () -> Unit = {
        when (state.tab) {
            Tab.MATCHES -> MatchesScreen(state, isTv) { showAudioSwitch = true }
            Tab.CHANNELS -> ChannelsScreen(state, isTv)
            Tab.PLAYER -> PlayerScreen(state, isTv) { showAudioSwitch = true }
            Tab.MERGED -> MergedScreen(state, isTv)
            Tab.SETTINGS -> SettingsScreen(state, isTv)
        }
    }

    Scaffold(
        containerColor = Bg,
        snackbarHost = { SnackbarHost(snackbar) },
        bottomBar = {
            if (!isTv) {
                NavigationBar(containerColor = CardBg) {
                    Tab.entries.forEach { tab ->
                        NavigationBarItem(
                            selected = state.tab == tab,
                            onClick = { state.tab = tab },
                            icon = {
                                Text(
                                    when (tab) {
                                        Tab.MATCHES -> "⚽"
                                        Tab.CHANNELS -> "📺"
                                        Tab.PLAYER -> if (state.videoUrl != null) "●" else "▶"
                                        Tab.MERGED -> "🔀"
                                        Tab.SETTINGS -> "⚙"
                                    },
                                    color = if (state.tab == tab) AccentPink else TextDim
                                )
                            },
                            label = {
                                Text(
                                    if (tab == Tab.PLAYER && state.videoUrl != null) {
                                        "المشغّل • مباشر"
                                    } else {
                                        tab.title
                                    },
                                    color = if (state.tab == tab) TextMain else TextDim
                                )
                            }
                        )
                    }
                }
            }
        }
    ) { padding ->
        Box(Modifier.fillMaxSize().padding(padding).background(Bg)) {
            if (isTv) {
                Row(Modifier.fillMaxSize()) {
                    Column(
                        Modifier
                            .width(230.dp)
                            .fillMaxHeight()
                            .background(CardBg)
                            .padding(16.dp)
                    ) {
                        Text(
                            "معلّق",
                            fontSize = 34.sp,
                            fontWeight = FontWeight.Bold,
                            color = TextMain,
                            modifier = Modifier.padding(bottom = 20.dp)
                        )
                        Tab.entries.forEach { tab ->
                            val selected = state.tab == tab
                            Box(
                                Modifier
                                    .fillMaxWidth()
                                    .padding(vertical = 4.dp)
                                    .background(if (selected) AccentPink else Color.Transparent)
                                    .clickable { state.tab = tab }
                                    .padding(horizontal = 16.dp, vertical = 14.dp)
                            ) {
                                Text(
                                    if (tab == Tab.PLAYER && state.videoUrl != null) {
                                        "المشغّل • مباشر"
                                    } else {
                                        tab.title
                                    },
                                    fontSize = 20.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = if (selected) Color.White else TextDim
                                )
                            }
                        }
                        Box(Modifier.weight(1f))
                        Text(
                            "Moalliq 3.4.0",
                            color = TextDim,
                            fontSize = 13.sp
                        )
                    }
                    Box(Modifier.weight(1f).fillMaxHeight()) { content() }
                }
            } else {
                content()
            }
            if (state.busy) {
                Box(
                    Modifier.fillMaxSize().background(Color(0x66000000)),
                    contentAlignment = Alignment.Center
                ) {
                    Text("جارٍ العمل…", color = TextMain, fontWeight = FontWeight.Bold)
                }
            }
        }
    }

    if (showAudioSwitch) {
        AudioSwitchDialog(state, isTv) { showAudioSwitch = false }
    }
    SingleConnectionDialog(state)
}
