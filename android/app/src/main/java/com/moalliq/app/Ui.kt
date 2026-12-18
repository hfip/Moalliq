package com.moalliq.app

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

val Bg = Color(0xFF0B0B12)
val CardBg = Color(0xFF171724)
val CardBg2 = Color(0xFF1F1F30)
val AccentOrange = Color(0xFFFF7A18)
val AccentPink = Color(0xFFFF2E88)
val AccentPurple = Color(0xFF7B3FF2)
val TextMain = Color(0xFFF5F3FA)
val TextDim = Color(0xFFB9B4C9)
val OkGreen = Color(0xFF35D07F)
val WarnRed = Color(0xFFFF5A5A)

val MoalliqScheme = darkColorScheme(
    primary = AccentPink,
    secondary = AccentOrange,
    tertiary = AccentPurple,
    background = Bg,
    surface = CardBg,
    onBackground = TextMain,
    onSurface = TextMain,
    onPrimary = Color.White
)

val AccentBrush = Brush.horizontalGradient(listOf(AccentOrange, AccentPink, AccentPurple))

@Composable
fun PageTitle(title: String, subtitle: String? = null, isTv: Boolean) {
    Column(Modifier.padding(horizontal = 16.dp, vertical = 12.dp)) {
        Text(title, fontSize = if (isTv) 34.sp else 26.sp, fontWeight = FontWeight.Bold, color = TextMain)
        if (subtitle != null) {
            Text(subtitle, fontSize = if (isTv) 17.sp else 14.sp, color = TextDim)
        }
    }
}

/** بطاقة قابلة للتركيز بالريموت: حدود مضيئة واضحة عند التركيز، ولمس على الموبايل. */
@Composable
fun FocusCard(
    modifier: Modifier = Modifier,
    selected: Boolean = false,
    onClick: (() -> Unit)? = null,
    content: @Composable () -> Unit
) {
    var focused by remember { mutableStateOf(false) }
    val shape = RoundedCornerShape(16.dp)
    Box(
        modifier
            .clip(shape)
            .background(if (selected) CardBg2 else CardBg)
            .border(
                width = if (focused) 3.dp else if (selected) 2.dp else 1.dp,
                color = when {
                    focused -> AccentPink
                    selected -> AccentOrange
                    else -> Color(0xFF2A2A3D)
                },
                shape = shape
            )
            .onFocusChanged { focused = it.isFocused }
            .then(if (onClick != null) Modifier.clickable { onClick() } else Modifier)
            .padding(14.dp)
    ) { content() }
}

@Composable
fun PrimaryButton(text: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Button(
        onClick = onClick,
        modifier = modifier.height(52.dp),
        shape = RoundedCornerShape(14.dp),
        colors = ButtonDefaults.buttonColors(containerColor = AccentPink, contentColor = Color.White)
    ) { Text(text, fontWeight = FontWeight.Bold) }
}

@Composable
fun GhostButton(text: String, modifier: Modifier = Modifier, onClick: () -> Unit) {
    OutlinedButton(
        onClick = onClick,
        modifier = modifier.height(52.dp),
        shape = RoundedCornerShape(14.dp)
    ) { Text(text, color = TextMain) }
}

@Composable
fun SearchField(value: String, onValueChange: (String) -> Unit, label: String) {
    OutlinedTextField(
        value = value,
        onValueChange = onValueChange,
        label = { Text(label) },
        singleLine = true,
        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp),
        shape = RoundedCornerShape(14.dp)
    )
}

@Composable
fun ChipRow(options: List<String>, selectedIndex: Int, onSelect: (Int) -> Unit) {
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        options.forEachIndexed { index, label ->
            val selected = index == selectedIndex
            Box(
                Modifier
                    .clip(RoundedCornerShape(999.dp))
                    .background(if (selected) AccentPink else CardBg)
                    .border(1.dp, if (selected) AccentPink else Color(0xFF2A2A3D), RoundedCornerShape(999.dp))
                    .clickable { onSelect(index) }
                    .padding(horizontal = 16.dp, vertical = 10.dp)
            ) {
                Text(label, color = if (selected) Color.White else TextDim, fontWeight = FontWeight.Bold)
            }
        }
    }
}

/** خانة محرك بخيارين واضحين كما طلب المستخدم: آبل/أندرويد وVLC. */
@Composable
fun EngineChoiceBox(
    title: String,
    selected: EngineKind,
    androidLabel: String,
    onSelect: (EngineKind) -> Unit
) {
    FocusCard(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
        Column {
            Text(title, fontSize = 18.sp, fontWeight = FontWeight.Bold, color = TextMain)
            Spacer(Modifier.height(10.dp))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                EngineKind.entries.forEach { engine ->
                    val isSelected = engine == selected
                    Box(
                        Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(14.dp))
                            .background(if (isSelected) AccentPink else CardBg2)
                            .border(
                                if (isSelected) 2.dp else 1.dp,
                                if (isSelected) AccentOrange else Color(0xFF2A2A3D),
                                RoundedCornerShape(14.dp)
                            )
                            .clickable { onSelect(engine) }
                            .padding(14.dp)
                    ) {
                        Column {
                            Text(
                                (if (engine == EngineKind.ANDROID) androidLabel else engine.title) +
                                    if (isSelected) "  ✓" else "",
                                fontWeight = FontWeight.Bold,
                                color = Color.White,
                                fontSize = 17.sp
                            )
                            Text(engine.subtitle, color = if (isSelected) Color.White else TextDim, fontSize = 13.sp)
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun ChannelRow(
    channel: Channel,
    isTv: Boolean,
    isFavorite: Boolean,
    onPicture: () -> Unit,
    onAudio: () -> Unit,
    onFavorite: () -> Unit
) {
    FocusCard(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(
                    channel.name,
                    fontSize = if (isTv) 20.sp else 16.sp,
                    fontWeight = FontWeight.Bold,
                    color = TextMain,
                    maxLines = 2
                )
                val meta = listOfNotNull(channel.numberLabel, channel.group).joinToString(" • ")
                if (meta.isNotBlank()) Text(meta, color = TextDim, fontSize = 13.sp, maxLines = 1)
            }
            Spacer(Modifier.width(8.dp))
            GhostButton(if (isFavorite) "★" else "☆") { onFavorite() }
            Spacer(Modifier.width(8.dp))
            GhostButton("صوت") { onAudio() }
            Spacer(Modifier.width(8.dp))
            PrimaryButton("صورة") { onPicture() }
        }
    }
}

@Composable
fun EmptyNote(text: String) {
    FocusCard(Modifier.fillMaxWidth().padding(16.dp)) {
        Text(text, color = TextDim, fontSize = 16.sp)
    }
}

@Composable
fun StatusDot(ready: Boolean, hasStream: Boolean) {
    val color = when {
        ready -> OkGreen
        hasStream -> AccentOrange
        else -> TextDim
    }
    Box(
        Modifier
            .width(12.dp).height(12.dp)
            .clip(RoundedCornerShape(999.dp))
            .background(color)
    )
}
