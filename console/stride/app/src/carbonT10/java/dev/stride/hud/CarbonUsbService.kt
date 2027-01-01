package dev.stride.hud

import android.accessibilityservice.AccessibilityService
import android.hardware.usb.UsbManager
import android.os.SystemClock
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo

/** Opt-in on the Carbon T10. The Android permission grant remains per connection. */
class CarbonUsbService : AccessibilityService() {
    override fun onServiceConnected() {
        // Home can request USB before Android finishes binding this service.
        checkDialog()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) {
        if (event.packageName == "com.android.systemui") checkDialog()
    }

    private fun checkDialog() {
        val board = CarbonUsbRequest.pending ?: return
        val now = SystemClock.elapsedRealtime()
        if (!CarbonUsbRequest.inWindow(now)) return
        val usb = getSystemService(USB_SERVICE) as UsbManager
        if (usb.deviceList[board.deviceName] != board || usb.hasPermission(board)) return
        val root = rootInActiveWindow ?: return
        try {
            if (root.packageName != "com.android.systemui") return
            val messages = root.findAccessibilityNodeInfosByViewId("android:id/message")
            val buttons = root.findAccessibilityNodeInfosByViewId("android:id/button1")
            try {
                val message = messages.singleOrNull() ?: return
                val button = buttons.singleOrNull() ?: return
                if (!message.isVisibleToUser || !matchesCarbonPrompt(message.text?.toString(), button.text?.toString())) return
                if (!button.isEnabled || !button.isClickable || !button.isVisibleToUser) return
                CarbonUsbRequest.consumed()
                if (button.performAction(AccessibilityNodeInfo.ACTION_CLICK)) {
                    Log.i("CarbonUSB", "Confirmed STRIDE boot request")
                }
            } finally {
                messages.forEach { it.recycle() }
                buttons.forEach { it.recycle() }
            }
        } finally {
            root.recycle()
        }
    }

    override fun onInterrupt() = CarbonUsbRequest.clearRequest()
}
