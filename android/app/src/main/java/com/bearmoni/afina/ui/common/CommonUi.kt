package com.bearmoni.afina.ui.common

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ShowChart
import androidx.compose.material.icons.filled.AccountBalance
import androidx.compose.material.icons.filled.AccountBalanceWallet
import androidx.compose.material.icons.filled.CreditCard
import androidx.compose.material.icons.filled.Paid
import androidx.compose.material.icons.filled.ShowChart
import androidx.compose.material.icons.filled.SouthWest
import androidx.compose.material.icons.filled.SwapHoriz
import androidx.compose.material.icons.filled.NorthEast
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import com.bearmoni.afina.data.model.AccountKind
import com.bearmoni.afina.data.model.TransactionKind

/** the icon of an account kind (`AccountKind.image` on iOS) */
val AccountKind.icon: ImageVector
    get() = when (this) {
        AccountKind.CHECKING -> Icons.Filled.AccountBalance
        AccountKind.SAVINGS -> Icons.Filled.Paid
        AccountKind.CASH -> Icons.Filled.AccountBalanceWallet
        AccountKind.CREDIT_CARD -> Icons.Filled.CreditCard
        AccountKind.INVESTMENT -> Icons.AutoMirrored.Filled.ShowChart
    }

/** the icon of a transaction kind (`TransactionKind.symbolName` on iOS) */
val TransactionKind.icon: ImageVector
    get() = when (this) {
        TransactionKind.INCOME -> Icons.Filled.SouthWest
        TransactionKind.EXPENSE -> Icons.Filled.NorthEast
        TransactionKind.TRANSFER -> Icons.Filled.SwapHoriz
    }

/** the amount colour of a transaction kind */
@Composable
fun TransactionKind.amountColor(): Color = when (this) {
    TransactionKind.INCOME -> IncomeGreen
    TransactionKind.EXPENSE -> ExpenseRed
    TransactionKind.TRANSFER -> MaterialTheme.colorScheme.onSurfaceVariant
}

val IncomeGreen = Color(0xFF2E7D32)
val ExpenseRed = Color(0xFFC62828)
val PendingOrange = Color(0xFFEF6C00)

/** small round badge with the initials of a family member (`AvatarBadge`) */
@Composable
fun AvatarBadge(initials: String, modifier: Modifier = Modifier) {
    Surface(
        modifier = modifier.size(28.dp),
        shape = CircleShape,
        color = MaterialTheme.colorScheme.primary
    ) {
        Box(contentAlignment = Alignment.Center) {
            Text(
                text = initials,
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.onPrimary
            )
        }
    }
}

/** Renders the alert the active coordinator pushed into its navigation state. */
@Composable
fun AlertHost(alert: AlertModel?, onDismiss: () -> Unit) {
    if (alert == null) return
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(alert.title) },
        text = alert.message?.let { message -> { Text(message) } },
        confirmButton = {
            val primary = alert.buttons.firstOrNull { it.role != AlertButtonRole.CANCEL }
                ?: alert.buttons.firstOrNull()
            if (primary != null) {
                TextButton(onClick = {
                    onDismiss()
                    primary.onClick()
                }) {
                    Text(
                        primary.title,
                        color = if (primary.role == AlertButtonRole.DESTRUCTIVE) {
                            MaterialTheme.colorScheme.error
                        } else {
                            MaterialTheme.colorScheme.primary
                        }
                    )
                }
            }
        },
        dismissButton = {
            val cancel = alert.buttons.firstOrNull { it.role == AlertButtonRole.CANCEL }
            if (cancel != null && alert.buttons.size > 1) {
                TextButton(onClick = {
                    onDismiss()
                    cancel.onClick()
                }) {
                    Text(cancel.title)
                }
            }
        }
    )
}

/** "no data yet" placeholder, the `ContentUnavailableView` counterpart */
@Composable
fun EmptyState(
    title: String,
    description: String,
    icon: ImageVector,
    modifier: Modifier = Modifier
) {
    Column(
        modifier = modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Icon(icon, contentDescription = null, modifier = Modifier.size(48.dp), tint = MaterialTheme.colorScheme.outline)
        Text(title, style = MaterialTheme.typography.titleMedium)
        Text(
            description,
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

/** a labelled value row used by the statistics and settings forms */
@Composable
fun ValueRow(title: String, value: String) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(title, style = MaterialTheme.typography.bodyMedium)
        Text(value, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

/**
 * A rounded card with a tinted header, shared by the statistics and settings
 * tabs (a grouped `Form` section on iOS).
 */
@Composable
fun SettingsSection(title: String, content: @Composable () -> Unit) {
    Surface(
        shape = RoundedCornerShape(14.dp),
        color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.4f),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(
            modifier = Modifier.padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Text(
                title,
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.primary
            )
            content()
        }
    }
}
