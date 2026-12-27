package dev.stride.hud

internal fun matchesCarbonPrompt(message: String?, button: String?): Boolean =
    message == "Allow the app STRIDE to access the USB device?" &&
        button.equals("OK", ignoreCase = true)

internal fun inCarbonStartupWindow(requestedAt: Long, now: Long): Boolean =
    requestedAt > 0L && now <= 120_000L && now - requestedAt in 0L..20_000L
