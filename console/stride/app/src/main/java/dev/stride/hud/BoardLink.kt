package dev.stride.hud

/**
 * Whether there is a treadmill to start, and if not, why not.
 *
 * A workout chosen with no board used to be accepted anyway: the start was
 * queued, nothing on screen changed, and the belt would have moved whenever
 * the board finally connected. Every start now asks [canStart] first.
 *
 * A board that connected and then fell asleep is still READY. Waking it is a
 * separate question with its own screen, see MainActivity.wakeState.
 */
enum class BoardLink(val key: String) {
    /** Not on the USB bus. */
    MISSING("missing"),
    /** Android's permission box has been asked for and has not answered. */
    ASKING("asking"),
    /** No permission, and nothing outstanding that could grant it. */
    PERMISSION("permission"),
    /** Android granted permission, but opening the device or claiming its interface failed. */
    OPEN_FAILED("openfailed"),
    /** Permission is there; the board's start-up has not finished. */
    STARTING("starting"),
    /** The board was opened and never answered its start-up. */
    SILENT("silent"),
    READY("ready");

    val canStart: Boolean get() = this == READY

    companion object {
        fun of(present: Boolean, permitted: Boolean, asking: Boolean,
               up: Boolean, failed: Boolean, openFailed: Boolean = false): BoardLink = when {
            !present -> MISSING
            !permitted -> if (asking) ASKING else PERMISSION
            up -> READY
            openFailed -> OPEN_FAILED
            failed -> SILENT
            else -> STARTING
        }
    }
}
