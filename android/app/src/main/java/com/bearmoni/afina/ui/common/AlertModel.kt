package com.bearmoni.afina.ui.common

/**
 * Alert model, port of `CustomAlert` / `AlertButton` / `AlertPath`.
 * Coordinators push an [AlertModel] into their navigation state; the screen
 * renders it with a Material `AlertDialog`.
 */
data class AlertButton(
    val title: String,
    val role: AlertButtonRole = AlertButtonRole.DEFAULT,
    val onClick: () -> Unit = {}
)

enum class AlertButtonRole { DEFAULT, CANCEL, DESTRUCTIVE }

data class AlertModel(
    val title: String,
    val message: String? = null,
    val buttons: List<AlertButton>
) {
    companion object {
        fun ok(title: String, message: String? = null) = AlertModel(
            title = title,
            message = message,
            buttons = listOf(AlertButton("OK", AlertButtonRole.CANCEL))
        )
    }
}
