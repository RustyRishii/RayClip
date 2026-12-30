package com.rayclip.app.remoteui

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.view.View
import androidx.appcompat.app.AppCompatActivity
import com.rayclip.app.MainActivity
import com.rayclip.app.databinding.ActivityRemoteScreenBinding

/** Shows a screen that exists only in JSON, from the "screens" section. */
open class RemoteScreenActivity : AppCompatActivity() {

    private lateinit var binding: ActivityRemoteScreenBinding
    private lateinit var adapter: ScreenAdapter
    private var onMemoryChanged: () -> Unit = {}
    private val onConfigChanged: () -> Unit = { render() }

    protected open fun screen(): UiScreen? =
        intent.getStringExtra(EXTRA_SCREEN)?.let(RemoteUi::customScreen)

    protected open fun nativeBlocks(): Map<String, NativeBlock> = emptyMap()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        binding = ActivityRemoteScreenBinding.inflate(layoutInflater)
        setContentView(binding.root)
        val actions = UiActions(
            this,
            source = "remote_screen",
            openTab = ::openTab,
            runFeature = { MainActivity.runFeature(this, it) },
            close = ::finish,
        )
        adapter = ScreenAdapter(nativeBlocks(), actions::run)
        binding.screenList.showScreen(adapter)
        binding.screenBack.setOnClickListener { finish() }
        UiMemory.refreshApp()
        onMemoryChanged = adapter::onMemoryChanged
        UiMemory.addListener(onMemoryChanged)
        render()
    }

    override fun onDestroy() {
        UiMemory.removeListener(onMemoryChanged)
        super.onDestroy()
    }

    override fun onStart() {
        super.onStart()
        RemoteUi.start(onConfigChanged)
    }

    override fun onStop() {
        RemoteUi.stop(onConfigChanged)
        super.onStop()
    }

    private fun render() {
        val screen = screen()
        if (screen == null) {
            // Unpublished while open.
            finish()
            return
        }
        val theme = RemoteUi.current.theme
        ThemeApplier.apply(binding.screenHeader, theme)
        TextApplier.apply(binding.screenHeader)
        binding.root.setBackgroundColor(theme.color("background"))
        tintSystemBars(theme, navigationBar = "background")
        binding.screenHeader.visibility = if (screen.title == null) View.GONE else View.VISIBLE
        binding.screenTitle.text = screen.title
        val side = binding.root.dp(theme.side)
        binding.screenList.setPadding(side, 0, side, binding.root.dp(24))
        adapter.render(screen.content, theme)
    }

    private fun openTab(tab: String) {
        startActivity(
            Intent(this, MainActivity::class.java)
                .putExtra(MainActivity.EXTRA_TAB, tab)
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        )
    }

    companion object {
        private const val EXTRA_SCREEN = "screen"

        fun open(context: Context, screen: String) {
            context.startActivity(
                Intent(context, RemoteScreenActivity::class.java).putExtra(EXTRA_SCREEN, screen)
            )
        }
    }
}
