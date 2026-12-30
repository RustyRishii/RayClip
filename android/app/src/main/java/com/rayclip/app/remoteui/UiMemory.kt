package com.rayclip.app.remoteui

import android.content.Context
import com.rayclip.app.BubbleOverlay
import com.rayclip.app.BuildConfig
import com.rayclip.app.settings.PairStore
import com.rayclip.app.settings.RayClipSettings

/** Applies conditions and {{placeholders}} to components. */
class UiResolver(private val lookup: (String) -> String?) {

    fun resolve(nodes: List<UiNode>): List<UiNode> = resolveIndexed(nodes).map { it.value }

    /** Keeps each component's original position, which identifies it while its content changes. */
    fun resolveIndexed(nodes: List<UiNode>): List<IndexedValue<UiNode>> {
        val placed = mutableSetOf<String>()
        return nodes.withIndex()
            .mapNotNull { (index, node) -> resolve(node)?.let { IndexedValue(index, it) } }
            .filter { (_, node) -> node !is UiNode.Native || placed.add(node.id) }
    }

    private fun resolve(node: UiNode): UiNode? = when (node) {
        is UiNode.Conditional -> if (matches(node)) resolve(node.node) else null
        is UiNode.Native -> node.copy(texts = node.texts.mapValues { fill(it.value) })
        is UiNode.Section -> node.copy(text = fill(node.text))
        is UiNode.Text -> node.copy(text = fill(node.text))
        is UiNode.Button -> node.copy(text = fill(node.text), click = fill(node.click))
        is UiNode.Badge -> node.copy(text = fill(node.text))
        is UiNode.Row -> node.copy(
            title = fill(node.title),
            body = node.body?.let(::fill),
            value = node.value?.let(::fill),
            click = node.click?.let(::fill),
        )
        is UiNode.Toggle -> node.copy(title = fill(node.title), body = node.body?.let(::fill))
        is UiNode.Image -> node.copy(click = node.click?.let(::fill))
        is UiNode.Card -> children(node.children)?.let {
            node.copy(children = it, click = node.click?.let(::fill))
        }
        is UiNode.Expand -> children(node.children)?.let { node.copy(title = fill(node.title), children = it) }
        is UiNode.Columns -> children(node.children)?.let { node.copy(children = it) }
        is UiNode.Carousel -> children(node.children)?.let { node.copy(children = it) }
        is UiNode.Spacer, is UiNode.Divider, is UiNode.Progress, is UiNode.Choice -> node
    }

    private fun children(nodes: List<UiNode>) = resolve(nodes).ifEmpty { null }

    private fun matches(node: UiNode.Conditional): Boolean =
        node.showIf.all { (key, value) -> lookup(key) == value } &&
            node.hideIf.none { (key, value) -> lookup(key) == value }

    private fun fill(click: UiClick): UiClick = when (click.action) {
        UiAction.SHOW_MESSAGE, UiAction.COPY_TEXT -> click.copy(target = click.target?.let(::fill))
        else -> click
    }.copy(also = click.also.map(::fill))

    private fun fill(text: String): String =
        if ("{{" !in text) text
        else PLACEHOLDER.replace(text) { lookup(it.groupValues[1]).orEmpty() }

    private companion object {
        val PLACEHOLDER = Regex("\\{\\{\\s*([A-Za-z0-9_.]+)\\s*\\}\\}")
    }
}

/**
 * Values that JSON components set and react to. They last until the app closes unless saved.
 * Main thread only.
 */
object UiMemory {
    private const val PREFS = "rayclip_remote_ui_state"

    private lateinit var appContext: Context
    private val saved by lazy { appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE) }
    private val values = mutableMapOf<String, String>()
    private var app = emptyMap<String, String>()
    private val listeners = mutableSetOf<() -> Unit>()
    private val resolver = UiResolver(::get)

    fun init(context: Context) {
        appContext = context.applicationContext
    }

    operator fun get(key: String): String? =
        app[key] ?: values[key] ?: saved.getString(key, null) ?: RemoteUi.current.state[key]

    fun set(key: String, value: String, save: Boolean) {
        if (key.startsWith(UiConfigParser.APP_PREFIX)) return
        val before = get(key)
        values[key] = value
        if (save) saved.edit().putString(key, value).apply()
        if (before != value) listeners.toList().forEach { it() }
    }

    /** Re-reads what the app itself reports. Returns whether anything changed. */
    fun refreshApp(): Boolean {
        val pairing = PairStore.load(appContext)
        val bubble = RayClipSettings.isBubbleEnabled(appContext) && BubbleOverlay.canDrawOverlays(appContext)
        val next = mapOf(
            "app.paired" to if (pairing != null) "yes" else "no",
            "app.bubble" to if (bubble) "on" else "off",
            "app.screenshots" to RayClipSettings.getScreenshotMode(appContext),
            "app.mac_name" to pairing?.peerDeviceName.orEmpty().ifBlank { "Mac" },
            "app.phone_name" to RayClipSettings.getDeviceName(appContext),
            "app.version" to BuildConfig.VERSION_NAME,
        )
        if (next == app) return false
        app = next
        return true
    }

    fun resolve(nodes: List<UiNode>): List<UiNode> = resolver.resolve(nodes)

    fun resolveIndexed(nodes: List<UiNode>) = resolver.resolveIndexed(nodes)

    /** Device names are personal, so views showing them are left out of session replay. */
    fun isPrivate(text: String): Boolean =
        listOf("app.mac_name", "app.phone_name").any { key ->
            app[key]?.let { it.isNotBlank() && it != "Mac" && it in text } == true
        }

    fun addListener(listener: () -> Unit) {
        listeners += listener
    }

    fun removeListener(listener: () -> Unit) {
        listeners -= listener
    }
}
