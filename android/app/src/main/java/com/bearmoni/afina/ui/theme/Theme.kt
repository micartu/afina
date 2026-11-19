package com.bearmoni.afina.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import com.bearmoni.afina.ui.common.ExpenseRed
import com.bearmoni.afina.ui.common.IncomeGreen

private val LightColors = lightColorScheme(
    primary = Color(0xFF2E7D32),
    onPrimary = Color.White,
    primaryContainer = Color(0xFFB7EFB8),
    onPrimaryContainer = Color(0xFF00210A),
    secondary = Color(0xFF4F6354),
    error = ExpenseRed,
    background = Color(0xFFFBFDF7),
    surface = Color(0xFFFBFDF7)
)

private val DarkColors = darkColorScheme(
    primary = Color(0xFF8BD68F),
    onPrimary = Color(0xFF00390E),
    primaryContainer = Color(0xFF11521D),
    onPrimaryContainer = Color(0xFFB7EFB8),
    secondary = Color(0xFFB7CCB8),
    error = Color(0xFFEF9A9A),
    background = Color(0xFF101410),
    surface = Color(0xFF101410),
    tertiary = IncomeGreen
)

/** the app theme; the accent equals the green the iOS app uses for income */
@Composable
fun AfinaTheme(
    darkTheme: Boolean = isSystemInDarkTheme(),
    content: @Composable () -> Unit
) {
    MaterialTheme(
        colorScheme = if (darkTheme) DarkColors else LightColors,
        typography = Typography(),
        content = content
    )
}
