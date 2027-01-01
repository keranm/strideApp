package dev.stride.hud

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CarbonPromptTest {
    private val prompt = "Allow the app STRIDE to access the USB device?"

    @Test fun exactDialog() {
        assertTrue(matchesCarbonPrompt(prompt, "OK"))
    }

    @Test fun rejectOtherRequests() {
        assertFalse(matchesCarbonPrompt(prompt.replace("STRIDE", "STRIDE USB Probe"), "OK"))
        assertFalse(matchesCarbonPrompt(prompt.replace("USB device", "camera"), "OK"))
        assertFalse(matchesCarbonPrompt(prompt, "Cancel"))
        assertFalse(matchesCarbonPrompt(null, "OK"))
    }

    @Test fun requireRecentRequestDuringBoot() {
        assertTrue(inCarbonStartupWindow(30_000, 35_000))
        assertFalse(inCarbonStartupWindow(0, 5_000))
        assertFalse(inCarbonStartupWindow(30_000, 50_001))
        assertFalse(inCarbonStartupWindow(118_000, 120_001))
        assertFalse(inCarbonStartupWindow(40_000, 39_000))
    }
}
