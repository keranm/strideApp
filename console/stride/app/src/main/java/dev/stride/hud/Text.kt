package dev.stride.hud

import java.util.Locale

/**
 * Numbers with a decimal point, whatever language the console is set to.
 *
 * Kotlin's own `format` follows the console, and "6,5" is not a number to the
 * screens, to Home Assistant or to a paired phone.
 */
internal fun String.fmt(vararg args: Any?): String = String.format(Locale.US, this, *args)
