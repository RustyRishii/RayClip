package com.rayclip.app

import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.os.SystemClock
import android.view.View
import android.view.ViewGroup
import android.widget.LinearLayout
import androidx.appcompat.app.AppCompatActivity
import androidx.recyclerview.widget.RecyclerView
import androidx.viewpager2.widget.ViewPager2
import com.rayclip.app.databinding.ActivityOnboardingBinding
import com.rayclip.app.databinding.ItemOnboardingPageBinding
import com.rayclip.app.remoteui.RemoteUi
import com.rayclip.app.remoteui.ThemeApplier
import com.rayclip.app.remoteui.UiActions
import com.rayclip.app.remoteui.UiMemory
import com.rayclip.app.remoteui.UiNode
import com.rayclip.app.remoteui.UiOnboarding
import com.rayclip.app.remoteui.UiTheme
import com.rayclip.app.remoteui.UiViewFactory
import com.rayclip.app.remoteui.dp
import com.rayclip.app.remoteui.tintSystemBars
import com.rayclip.app.settings.RayClipSettings

/**
 * First-launch intro: a few swipeable pages, then "Get started" → the pairing
 * screen (MainActivity). Shown only once (RayClipSettings.onboardingSeen).
 */
class OnboardingActivity : AppCompatActivity() {

    private lateinit var binding: ActivityOnboardingBinding
    private lateinit var content: UiOnboarding
    private var theme = UiTheme.DEFAULT
    private var openedAt = 0L
    private val onMemoryChanged: () -> Unit = {
        binding.pager.adapter?.let { it.notifyItemRangeChanged(0, it.itemCount) }
    }
    private val onConfigChanged: () -> Unit = {
        // On a first launch the published pages arrive just after opening. Swap them in only while
        // that is unnoticeable; never under someone who has started reading.
        val justOpened = SystemClock.elapsedRealtime() - openedAt < SWAP_WINDOW_MS
        if (justOpened && binding.pager.currentItem == 0) render()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        binding = ActivityOnboardingBinding.inflate(layoutInflater)
        setContentView(binding.root)
        openedAt = SystemClock.elapsedRealtime()
        Analytics.track(Analytics.Event.ONBOARDING_STARTED)

        render()
        binding.pager.registerOnPageChangeCallback(object : ViewPager2.OnPageChangeCallback() {
            override fun onPageSelected(position: Int) = showPosition(position)
        })
        binding.skipButton.setOnClickListener { finishOnboarding() }
        binding.nextButton.setOnClickListener {
            val cur = binding.pager.currentItem
            if (cur == content.pages.lastIndex) finishOnboarding()
            else binding.pager.currentItem = cur + 1
        }
    }

    override fun onStart() {
        super.onStart()
        RemoteUi.start(onConfigChanged)
        UiMemory.addListener(onMemoryChanged)
    }

    override fun onStop() {
        RemoteUi.stop(onConfigChanged)
        UiMemory.removeListener(onMemoryChanged)
        super.onStop()
    }

    private fun render() {
        content = RemoteUi.onboarding()
        theme = RemoteUi.current.theme
        ThemeApplier.apply(binding.root, theme)
        binding.root.setBackgroundColor(theme.color("background"))
        tintSystemBars(theme, navigationBar = "background")
        binding.skipButton.text = content.skip
        binding.pager.adapter = PageAdapter(content.pages)
        buildDots()
        showPosition(0)
    }

    private fun showPosition(position: Int) {
        updateDots(position)
        binding.nextButton.text =
            if (position == content.pages.lastIndex) content.start else content.next
    }

    private fun finishOnboarding() {
        Analytics.track(
            if (binding.pager.currentItem == content.pages.lastIndex) {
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
        dotViews.clear()
        binding.dots.removeAllViews()
        content.pages.indices.forEach { _ ->
            val dot = View(this).apply {
                layoutParams = LinearLayout.LayoutParams(dp(8), dp(8)).also {
                    it.marginStart = dp(3); it.marginEnd = dp(3)
                }
                background = GradientDrawable().apply {
                    cornerRadius = dp(4).toFloat()
                    setColor(theme.color("primary"))
                }
            }
            dotViews.add(dot)
            binding.dots.addView(dot)
        }
    }

    /** Active page is a wide pill; the rest are faint dots. */
    private fun updateDots(selected: Int) {
        dotViews.forEachIndexed { i, v ->
            val active = i == selected
            v.alpha = if (active) 1f else 0.2f
            v.layoutParams = v.layoutParams.apply { width = v.dp(if (active) 24 else 8) }
        }
    }

    // ---- pager adapter ----

    private inner class PageAdapter(private val pages: List<List<UiNode>>) :
        RecyclerView.Adapter<PageAdapter.VH>() {

        inner class VH(val page: ItemOnboardingPageBinding) : RecyclerView.ViewHolder(page.root)

        private val factory = UiViewFactory(
            theme,
            UiActions(
                this@OnboardingActivity,
                source = "onboarding",
                openTab = { finishOnboarding() },
                runFeature = {
                    MainActivity.runFeature(this@OnboardingActivity, it)
                    finishOnboarding()
                },
                close = ::finishOnboarding,
            )::run,
        )

        override fun onCreateViewHolder(parent: ViewGroup, viewType: Int) =
            VH(ItemOnboardingPageBinding.inflate(layoutInflater, parent, false))

        override fun onBindViewHolder(holder: VH, position: Int) {
            factory.fill(holder.page.pageContent, UiMemory.resolve(pages[position]))
        }

        override fun getItemCount() = pages.size
    }

    private companion object {
        const val SWAP_WINDOW_MS = 2_500L
    }
}
