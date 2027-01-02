package dev.stride.hud

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class UpdatesTest {
    private val base = "https://github.com/keranm/strideApp/releases"

    @Test fun `reads the version from the release address`() {
        assertEquals("1.1.0", Updates.version("$base/tag/v1.1.0"))
        assertEquals("1.0.10", Updates.version("$base/tag/v1.0.10"))
    }

    @Test fun `anything else is no answer`() {
        for (a in listOf(null, "", base, "$base/tag/v1.1", "$base/tag/v1.1.0-beta", "$base/tag/v1.1.0<b>",
            "https://example.com/keranm/strideApp/releases/tag/v9.9.9", "https://github.com/login"))
            assertNull(a, Updates.version(a))
    }

    @Test fun `compares by number`() {
        assertTrue(Updates.newer("1.0.10", "1.0.9"))
        assertTrue(Updates.newer("1.1.0", "1.0.10"))
        assertTrue(Updates.newer("2.0.0", "1.9.9"))
    }

    @Test fun `the same, older or unreadable is not newer`() {
        assertFalse(Updates.newer("1.1.0", "1.1.0"))
        assertFalse(Updates.newer("1.0.3", "1.1.0"))
        assertFalse(Updates.newer("", "1.1.0"))
        assertFalse(Updates.newer("1.2", "1.1.0"))
    }
}
