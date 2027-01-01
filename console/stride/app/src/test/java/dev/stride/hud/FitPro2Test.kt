package dev.stride.hud

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Unit tests for the FitPro 2 (Gen 7) framing and write allow-list.
 */
class FitPro2Test {

    @Test fun write_only_allows_speed_grade_and_workout_state() {
        val kph = FitPro2.write(FitPro2.Id.TARGET_KPH, 5.5f)
        assertEquals(FitPro2.CHANNEL, kph[0])
        assertEquals(FitPro2.Req.WRITE.toByte(), kph[1])
        assertEquals(6.toByte(), kph[2])
        val parsed = FitPro2.parse(kph)
        assertNotNull(parsed)
        assertEquals(FitPro2.Id.TARGET_KPH, FitPro2.u16(parsed!!.payload, 0))
        assertEquals(5.5f, FitPro2.f32(parsed.payload, 2), 1e-6f)
    }

    @Test fun write_refuses_non_allowlisted_features() {
        for (forbidden in listOf(FitPro2.Id.SYSTEM_MODE, FitPro2.Id.CURRENT_KPH, FitPro2.Id.DISTANCE, 999)) {
            try {
                FitPro2.write(forbidden, 1.0f)
                throw AssertionError("expected IllegalArgumentException for feature $forbidden")
            } catch (e: IllegalArgumentException) {
                assertTrue(e.message!!.contains("not writable"))
            }
        }
    }

    @Test fun fan_is_written_as_its_four_levels_only() {
        for (level in listOf(0f, 1f, 2f, 3f)) {
            val parsed = FitPro2.parse(FitPro2.write(FitPro2.Id.FAN_STATE, level))!!
            assertEquals(FitPro2.Id.FAN_STATE, FitPro2.u16(parsed.payload, 0))
            assertEquals(level, FitPro2.f32(parsed.payload, 2), 0f)
        }
        for (bad in listOf(4f, -1f, 1.5f, -0f)) {
            try {
                FitPro2.write(FitPro2.Id.FAN_STATE, bad)
                throw AssertionError("expected IllegalArgumentException for fan $bad")
            } catch (e: IllegalArgumentException) {
                assertTrue(e.message!!.contains("only ever written"))
            }
        }
    }

    @Test fun write_refuses_nan_and_infinity() {
        for (bad in listOf(Float.NaN, Float.POSITIVE_INFINITY, Float.NEGATIVE_INFINITY)) {
            try {
                FitPro2.write(FitPro2.Id.TARGET_KPH, bad)
                throw AssertionError("expected IllegalArgumentException for $bad")
            } catch (e: IllegalArgumentException) {
                assertTrue(e.message!!.contains("not a number"))
            }
        }
    }

    @Test fun supportedFeatures_and_productInfo_frames_are_exact() {
        assertArrayEquals(byteArrayOf(0x02, 0x06, 0x00), FitPro2.supportedFeatures())
        assertArrayEquals(byteArrayOf(0x02, 0x0E, 0x01, 0x02, 0x00), FitPro2.productInfo())
    }

    @Test fun subscribe_validates_batch_size() {
        val batch = FitPro2.subscribe(listOf(FitPro2.Id.SYSTEM_MODE, FitPro2.Id.CURRENT_KPH))
        assertEquals(FitPro2.CHANNEL, batch[0])
        assertEquals(FitPro2.Req.SUBSCRIBE.toByte(), batch[1])
        assertEquals(4.toByte(), batch[2])

        try {
            FitPro2.subscribe(emptyList())
            throw AssertionError("expected IllegalArgumentException for empty subscribe")
        } catch (_: IllegalArgumentException) {}

        try {
            FitPro2.subscribe((1..9).toList())
            throw AssertionError("expected IllegalArgumentException for >8 ids")
        } catch (_: IllegalArgumentException) {}
    }

    @Test fun parse_rejects_wrong_channel_and_short_frames() {
        assertNull(FitPro2.parse(byteArrayOf(0x02, 0x11)))
        assertNull(FitPro2.parse(byteArrayOf(0x04, 0x11, 0x00)))
        assertNull(FitPro2.parse(byteArrayOf(0x02, 0x15, 0x10, 0x01, 0x02)))
    }
}
