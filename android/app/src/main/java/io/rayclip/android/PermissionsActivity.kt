package io.rayclip.android

import android.os.Bundle
import androidx.appcompat.app.AppCompatActivity
import io.rayclip.android.databinding.ActivityPermissionsBinding
import io.rayclip.android.databinding.ItemPermissionRowBinding

/**
 * Static "Why these permissions?" screen — each permission with a plain-English
 * reason. Reachable from the paired screen.
 */
class PermissionsActivity : AppCompatActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val binding = ActivityPermissionsBinding.inflate(layoutInflater)
        setContentView(binding.root)

        fill(binding.permOverlay, android.R.drawable.ic_menu_send,
            R.string.perm_overlay_title, R.string.perm_overlay_body)
        fill(binding.permNotif, android.R.drawable.ic_popup_reminder,
            R.string.perm_notif_title, R.string.perm_notif_body)
        fill(binding.permImages, android.R.drawable.ic_menu_gallery,
            R.string.perm_images_title, R.string.perm_images_body)
        fill(binding.permBattery, android.R.drawable.ic_lock_idle_charging,
            R.string.perm_battery_title, R.string.perm_battery_body)
        fill(binding.permInternet, android.R.drawable.ic_menu_share,
            R.string.perm_internet_title, R.string.perm_internet_body)
    }

    private fun fill(row: ItemPermissionRowBinding, icon: Int, title: Int, body: Int) {
        row.rowIcon.setImageResource(icon)
        row.rowTitle.setText(title)
        row.rowBody.setText(body)
    }
}
