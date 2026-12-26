package com.rayclip.app

import android.os.Bundle
import androidx.appcompat.app.AppCompatActivity
import com.rayclip.app.databinding.ActivityPermissionsBinding
import com.rayclip.app.databinding.ItemPermissionRowBinding

/**
 * Static "Why these permissions?" screen — each permission with a plain-English
 * reason. Reachable from the paired screen.
 */
class PermissionsActivity : AppCompatActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val binding = ActivityPermissionsBinding.inflate(layoutInflater)
        setContentView(binding.root)

        fill(binding.permOverlay, R.drawable.ic_lc_bubble,
            R.string.perm_overlay_title, R.string.perm_overlay_body)
        fill(binding.permNotif, R.drawable.ic_lc_bell,
            R.string.perm_notif_title, R.string.perm_notif_body)
        fill(binding.permImages, R.drawable.ic_lc_image,
            R.string.perm_images_title, R.string.perm_images_body)
        fill(binding.permBattery, R.drawable.ic_lc_battery,
            R.string.perm_battery_title, R.string.perm_battery_body)
        fill(binding.permInternet, R.drawable.ic_lc_wifi,
            R.string.perm_internet_title, R.string.perm_internet_body)
    }

    private fun fill(row: ItemPermissionRowBinding, icon: Int, title: Int, body: Int) {
        row.rowIcon.setImageResource(icon)
        row.rowTitle.setText(title)
        row.rowBody.setText(body)
    }
}
