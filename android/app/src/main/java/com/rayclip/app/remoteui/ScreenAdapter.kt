package com.rayclip.app.remoteui

import android.graphics.drawable.Drawable
import android.util.Log
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.TextView
import androidx.appcompat.content.res.AppCompatResources
import androidx.recyclerview.widget.DiffUtil
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.ListAdapter
import androidx.recyclerview.widget.RecyclerView
import com.google.android.material.button.MaterialButton
import com.google.android.material.card.MaterialCardView

/**
 * An existing view that JSON may position.
 *
 * @param texts labels it may reword
 * @param icons pictures it may swap: an ImageView, a button, or a TextView with a picture on top
 * @param parts pieces it may hide. Pieces the app also shows and hides itself aren't listed; the
 *   app checks [hidden] for those.
 */
class NativeBlock(
    val view: View,
    private val texts: Map<String, TextView> = emptyMap(),
    private val icons: Map<String, View> = emptyMap(),
    private val parts: Map<String, View> = emptyMap(),
) {
    private val card = view as? MaterialCardView
    private val originalBackground = card?.cardBackgroundColor
    private val originalTexts = texts.mapValues { it.value.text }
    private val originalColors = texts.mapValues { it.value.textColors }
    private val originalIcons = icons.mapValues { iconOf(it.value) }

    var hidden: Set<String> = emptySet()
        private set

    fun apply(node: UiNode.Native, theme: UiTheme) {
        // Undo earlier overrides, then theme, then apply this node's own colours.
        card?.setCardBackgroundColor(originalBackground)
        texts.forEach { (slot, label) -> label.setTextColor(originalColors[slot]) }
        ThemeApplier.apply(view, theme)
        node.background?.let { card?.setCardBackgroundColor(theme.resolve(it)) }
        texts.forEach { (slot, label) ->
            label.text = originalTexts[slot]
            // Buttons sit on their own background, so they keep their own colours.
            if (label !is MaterialButton) node.textColor?.let { label.setTextColor(theme.resolve(it)) }
        }
        TextApplier.apply(view)
        texts.forEach { (slot, label) -> node.texts[slot]?.let { label.text = it } }
        icons.forEach { (slot, target) ->
            val name = node.icons[slot]
            val icon = UiAssets.ICONS[name] ?: UiAssets.ART[name]
            setIcon(target, icon?.let { AppCompatResources.getDrawable(view.context, it) } ?: originalIcons[slot])
        }
        hidden = node.hide
        parts.forEach { (part, target) ->
            target.visibility = if (part in hidden) View.GONE else View.VISIBLE
        }
    }

    private fun iconOf(target: View): Drawable? = when (target) {
        is ImageView -> target.drawable
        is MaterialButton -> target.icon
        is TextView -> target.compoundDrawablesRelative[1]
        else -> null
    }

    private fun setIcon(target: View, icon: Drawable?) {
        if (icon === iconOf(target)) return
        when (target) {
            is ImageView -> target.setImageDrawable(icon)
            is MaterialButton -> target.icon = icon
            is TextView -> target.setCompoundDrawablesRelativeWithIntrinsicBounds(null, icon, null, null)
        }
    }
}

/** How one kind of list row (a clip, a file) is created and filled. */
class RowKind<T : Any>(
    val create: (ViewGroup) -> View,
    val bind: (view: View, data: T, position: RowPosition, theme: UiTheme) -> Unit,
)

data class RowPosition(val first: Boolean, val last: Boolean)

sealed interface ScreenItem {
    /** [slot] is the component's place in the JSON, which stays the same while it changes. */
    data class Component(val look: Look, val slot: Int) : ScreenItem

    /** Everything that decides how it is drawn. [copy] tells apart identical components. */
    data class Look(val node: UiNode, val margin: Int?, val copy: Int)

    data class Row(
        val kind: RowKind<*>,
        val id: String,
        val data: Any,
        val position: RowPosition,
    ) : ScreenItem
}

/**
 * Shows one screen as a recycling list: JSON components, native blocks, and any history rows that
 * belong under a block. Only what is on screen is built, however long the history is.
 */
class ScreenAdapter(
    private val blocks: Map<String, NativeBlock>,
    private val onClick: (UiClick) -> Unit,
) : ListAdapter<ScreenItem, ScreenAdapter.Holder>(Diff) {

    class Holder(val frame: FrameLayout) : RecyclerView.ViewHolder(frame)

    /** As published, and after conditions and placeholders. */
    private var published: List<UiNode> = emptyList()
    private var nodes: List<IndexedValue<UiNode>> = emptyList()
    private var theme: UiTheme = UiTheme.DEFAULT
    private var factory = UiViewFactory(theme, onClick)
    private val rows = mutableMapOf<String, List<ScreenItem.Row>>()

    // Components never share a view type, so scrolling reuses each one without rebuilding it.
    // Numbers are never reused, so views built for an old theme can't come back from the pool.
    private val viewTypes = mutableMapOf<Any, Int>()

    fun render(nodes: List<UiNode>, theme: UiTheme) {
        published = nodes
        if (theme != this.theme) {
            this.theme = theme
            factory = UiViewFactory(theme, onClick)
            viewTypes.clear()
        }
        refresh()
    }

    /** Re-applies text and colours and re-attaches native blocks, which another screen may have used. */
    fun refresh() {
        nodes = resolved()
        nodes.forEach { (_, node) -> if (node is UiNode.Native) blocks.getValue(node.id).apply(node, theme) }
        submitList(items()) { notifyDataSetChanged() }
    }

    /** Updates only what a changed value affects, so the rest of the screen doesn't flicker. */
    fun onMemoryChanged() {
        val next = resolved()
        if (next == nodes) return
        val before = nodes.toSet()
        nodes = next
        nodes.forEach { item ->
            val node = item.value
            if (node is UiNode.Native && item !in before) blocks.getValue(node.id).apply(node, theme)
        }
        submitList(items())
    }

    private fun resolved(): List<IndexedValue<UiNode>> =
        UiMemory.resolveIndexed(published).filter { (_, node) -> node !is UiNode.Native || node.id in blocks }

    fun <T : Any> setRows(blockId: String, kind: RowKind<T>, data: List<T>, id: (T) -> String) {
        val next = data.mapIndexed { index, entry ->
            ScreenItem.Row(kind, id(entry), entry, RowPosition(index == 0, index == data.lastIndex))
        }
        if (rows[blockId].orEmpty() == next) return
        rows[blockId] = next
        submitList(items())
    }

    private fun items(): List<ScreenItem> = buildList {
        val copies = mutableMapOf<UiNode, Int>()
        var previous: UiNode? = null
        nodes.forEach { (slot, node) ->
            val margin = node.marginTop ?: when {
                node is UiNode.Section -> null // comes from the style
                previous == null || node is UiNode.Spacer -> 0
                previous is UiNode.Section -> 8
                else -> theme.gap
            }
            val copy = copies.merge(node, 1, Int::plus) ?: 1
            add(ScreenItem.Component(ScreenItem.Look(node, margin, copy), slot))
            if (node is UiNode.Native) addAll(rows[node.id].orEmpty())
            previous = node
        }
    }

    private var nextType = 1

    override fun getItemViewType(position: Int): Int {
        val key: Any = when (val item = getItem(position)) {
            is ScreenItem.Component -> item.look
            is ScreenItem.Row -> item.kind
        }
        return viewTypes.getOrPut(key) { nextType++ }
    }

    override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): Holder {
        val frame = FrameLayout(parent.context).apply {
            layoutParams = RecyclerView.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT
            )
        }
        val key = viewTypes.entries.firstOrNull { it.value == viewType }?.key
        when {
            key is RowKind<*> -> frame.addView(
                key.create(frame).also {
                    ThemeApplier.apply(it, theme)
                    TextApplier.apply(it)
                }
            )
            key is ScreenItem.Look && key.node !is UiNode.Native -> runCatching {
                val view = factory.build(key.node, frame)
                key.margin?.let { view.setTopMargin(it) }
                frame.addView(view)
            }.onFailure { Log.e("RemoteUi", "Couldn't draw ${key.node}", it) }
        }
        return Holder(frame)
    }

    override fun onBindViewHolder(holder: Holder, position: Int) {
        when (val item = getItem(position)) {
            is ScreenItem.Row -> bindRow(holder.frame.getChildAt(0), item)
            is ScreenItem.Component -> {
                val node = item.look.node as? UiNode.Native ?: return
                val view = blocks.getValue(node.id).view
                if (view.parent !== holder.frame) {
                    (view.parent as? ViewGroup)?.removeView(view)
                    holder.frame.removeAllViews()
                    holder.frame.addView(view)
                }
                view.setTopMargin(item.look.margin ?: 0)
            }
        }
    }

    @Suppress("UNCHECKED_CAST")
    private fun bindRow(view: View, row: ScreenItem.Row) {
        (row.kind as RowKind<Any>).bind(view, row.data, row.position, theme)
    }

    private fun View.setTopMargin(value: Int) {
        val params = layoutParams as ViewGroup.MarginLayoutParams
        if (params.topMargin == dp(value)) return
        params.topMargin = dp(value)
        layoutParams = params
    }

    private object Diff : DiffUtil.ItemCallback<ScreenItem>() {
        override fun areItemsTheSame(old: ScreenItem, new: ScreenItem): Boolean = when {
            old is ScreenItem.Row && new is ScreenItem.Row -> old.kind === new.kind && old.id == new.id
            old is ScreenItem.Component && new is ScreenItem.Component -> old.slot == new.slot
            else -> false
        }

        override fun areContentsTheSame(old: ScreenItem, new: ScreenItem) = old == new
    }
}

/** Shared setup for every list that shows a screen. */
fun RecyclerView.showScreen(adapter: ScreenAdapter) {
    layoutManager = LinearLayoutManager(context)
    this.adapter = adapter
    itemAnimator = null
    setHasFixedSize(true)
    setItemViewCacheSize(6)
}
