package com.rayclip.app

import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.graphics.drawable.GradientDrawable
import android.widget.ImageView
import android.widget.LinearLayout
import androidx.core.content.ContextCompat
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import androidx.recyclerview.widget.RecyclerView
import androidx.viewpager2.widget.ViewPager2
import com.google.android.material.button.MaterialButton
import com.rayclip.app.databinding.ActivityOnboardingBinding
import com.rayclip.app.settings.RayClipSettings

/**
 * First-launch intro. Three swipeable pages, then "Get started" → the pairing
 * screen (MainActivity). Shown only once (RayClipSettings.onboardingSeen).
 */
class OnboardingActivity : AppCompatActivity() {

    private lateinit var binding: ActivityOnboardingBinding

    private data class Page(val icon: Int, val title: Int, val body: Int)

    private val pages = listOf(
        Page(R.drawable.art_transfer, R.string.onb1_title, R.string.onb1_body),
        Page(R.drawable.art_send, R.string.onb2_title, R.string.onb2_body),
        Page(R.drawable.art_lock, R.string.onb3_title, R.string.onb3_body),
    )

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        binding = ActivityOnboardingBinding.inflate(layoutInflater)
        setContentView(binding.root)
        Analytics.track(Analytics.Event.ONBOARDING_STARTED)

        binding.pager.adapter = PageAdapter()
        buildDots()

        binding.pager.registerOnPageChangeCallback(object : ViewPager2.OnPageChangeCallback() {
            override fun onPageSelected(position: Int) {
                updateDots(position)
                binding.nextButton.setText(
                    if (position == pages.lastIndex) R.string.onboarding_get_started
                    else R.string.onboarding_next
                )
            }
        })

        binding.skipButton.setOnClickListener { finishOnboarding() }
        binding.nextButton.setOnClickListener {
            val cur = binding.pager.currentItem
            if (cur == pages.lastIndex) finishOnboarding()
            else binding.pager.currentItem = cur + 1
        }
    }

    private fun finishOnboarding() {
        Analytics.track(
            if (binding.pager.currentItem == pages.lastIndex) {
                Analytics.Event.ONBOARDING_COMPLETED
            } else {
                Analytics.Event.ONBOARDING_SKIPPED
            },
        )
        RayClipSettings.setOnboardingSeen(this, true)
        finish() // returns to MainActivity (the launcher behind us)
    }

    // ---- dots ----

    private val dotViews = mutableListOf<View>()

    private fun buildDots() {
        pages.indices.forEach { _ ->
            val dot = View(this).apply {
                layoutParams = LinearLayout.LayoutParams(dp(8), dp(8)).also {
                    it.marginStart = dp(3); it.marginEnd = dp(3)
                }
                background = GradientDrawable().apply {
                    cornerRadius = dp(4).toFloat()
                    setColor(ContextCompat.getColor(this@OnboardingActivity, R.color.rc_ink))
                }
            }
            dotViews.add(dot)
            binding.dots.addView(dot)
        }
        updateDots(0)
    }

    /** Active page is a wide pill; the rest are faint dots. */
    private fun updateDots(selected: Int) {
        dotViews.forEachIndexed { i, v ->
            val active = i == selected
            v.alpha = if (active) 1f else 0.2f
            v.layoutParams = v.layoutParams.apply { width = dp(if (active) 24 else 8) }
        }
    }

    private fun dp(v: Int): Int =
        (v * resources.displayMetrics.density).toInt()

    // ---- pager adapter ----

    private inner class PageAdapter : RecyclerView.Adapter<PageAdapter.VH>() {
        inner class VH(view: View) : RecyclerView.ViewHolder(view) {
            val icon: ImageView = view.findViewById(R.id.pageIcon)
            val title: TextView = view.findViewById(R.id.pageTitle)
            val body: TextView = view.findViewById(R.id.pageBody)
        }

        override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): VH {
            val v = LayoutInflater.from(parent.context)
                .inflate(R.layout.item_onboarding_page, parent, false)
            return VH(v)
        }

        override fun onBindViewHolder(holder: VH, position: Int) {
            val page = pages[position]
            holder.icon.setImageResource(page.icon)
            holder.title.setText(page.title)
            holder.body.setText(page.body)
        }

        override fun getItemCount() = pages.size
    }
}
