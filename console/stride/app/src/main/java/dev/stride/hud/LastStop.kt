package dev.stride.hud

/**
 * The stop STRIDE sends on its way out, when it has crashed or its poll loop has frozen.
 *
 * Letting go of the USB interface is not a stop. It stopped an X22i, but a C 2450 ran on
 * until STRIDE came back and told it to (GHSA-9758-f87j-99xv), and a FitPro 1 board holds
 * its speed. So the board is told, in as few steps as possible, because whatever called
 * this is already broken. It can't help if Android kills the process outright: only the
 * safety key covers that.
 */
object LastStop {
    /** Said twice: the second follows anything the poll loop was already sending. */
    const val TIMES = 2
    private const val TRIES = 4

    fun frame(fitPro2: Boolean, deviceId: Byte): ByteArray =
        if (fitPro2) FitPro2.write(FitPro2.Id.WORKOUT_STATE, FitPro2.WorkoutState.PAUSED.toFloat())
        else FitPro.readWrite(deviceId, emptyList(),
            mapOf(FitPro.Field.WORKOUT_MODE to FitPro.Mode.PAUSE.toDouble()))

    /** [write] sends the frame once and says whether it went. True if any did. */
    fun send(write: () -> Boolean): Boolean {
        var sent = 0
        var tries = 0
        while (sent < TIMES && tries < TRIES) {
            tries++
            if (write()) sent++
        }
        return sent > 0
    }
}
