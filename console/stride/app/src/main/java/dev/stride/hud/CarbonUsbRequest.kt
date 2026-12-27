package dev.stride.hud

import android.hardware.usb.UsbDevice
import android.os.Build
import android.os.SystemClock

/** The activity and optional service share the main looper and app process. */
internal object CarbonUsbRequest {
    var pending: UsbDevice? = null
        private set
    private var requestedAt = 0L
    private var handled = false

    fun noteRequest(device: UsbDevice) {
        if (handled || Build.VERSION.SDK_INT != 24 || Build.MODEL != "MalataMediatekArgon1") return
        if (device.vendorId != FitProConnection.VID || device.productId != FitProConnection.PID ||
            device.manufacturerName != "ICON Fitness" || device.productName != "ICON Generic HID") return
        requestedAt = SystemClock.elapsedRealtime()
        pending = device
    }

    fun inWindow(now: Long) = !handled && inCarbonStartupWindow(requestedAt, now)

    fun consumed() {
        handled = true
        clearRequest()
    }

    fun clearRequest() {
        pending = null
    }
}
