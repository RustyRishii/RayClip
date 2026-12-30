package com.rayclip.app

import com.rayclip.app.databinding.BlockPermissionDetailsBinding
import com.rayclip.app.databinding.ItemPermissionRowBinding
import com.rayclip.app.remoteui.NativeBlock
import com.rayclip.app.remoteui.RemoteScreenActivity
import com.rayclip.app.remoteui.RemoteUi
import com.rayclip.app.remoteui.UiSchema
import com.rayclip.app.remoteui.UiScreen

/**
 * "Why these permissions?" screen. The layout around it can change remotely, but each permission's
 * plain-English reason is fixed in the app.
 */
class PermissionsActivity : RemoteScreenActivity() {

    override fun screen() = UiScreen(title = null, content = RemoteUi.screen(UiSchema.PERMISSIONS))

    override fun nativeBlocks(): Map<String, NativeBlock> {
        val details = BlockPermissionDetailsBinding.inflate(layoutInflater)
        fill(details.permOverlay, R.drawable.ic_lc_bubble,
            R.string.perm_overlay_title, R.string.perm_overlay_body)
        fill(details.permNotif, R.drawable.ic_lc_bell,
            R.string.perm_notif_title, R.string.perm_notif_body)
        fill(details.permImages, R.drawable.ic_lc_image,
            R.string.perm_images_title, R.string.perm_images_body)
        fill(details.permBattery, R.drawable.ic_lc_battery,
            R.string.perm_battery_title, R.string.perm_battery_body)
        fill(details.permInternet, R.drawable.ic_lc_wifi,
            R.string.perm_internet_title, R.string.perm_internet_body)
        return mapOf("permission_details" to NativeBlock(details.root))
    }

    private fun fill(row: ItemPermissionRowBinding, icon: Int, title: Int, body: Int) {
        row.rowIcon.setImageResource(icon)
        row.rowTitle.setText(title)
        row.rowBody.setText(body)
    }
}
