package com.rayclip.app.remoteui

import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.text.TextUtils
import android.view.Gravity
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.HorizontalScrollView
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import androidx.core.view.ViewCompat
import coil.load
import com.google.android.material.button.MaterialButton
import com.google.android.material.chip.ChipGroup
import com.google.android.material.materialswitch.MaterialSwitch
import com.google.android.material.progressindicator.LinearProgressIndicator
import com.rayclip.app.R
import com.rayclip.app.databinding.RemoteUiCardBinding
import com.rayclip.app.databinding.RemoteUiRowBinding

/** Builds a native Android view for each JSON component. */
class UiViewFactory(private val theme: UiTheme, private val onClick: (UiClick) -> Unit) {

    /** Builds [nodes] in [container] with normal screen spacing, for places that aren't lists. */
    fun fill(container: ViewGroup, nodes: List<UiNode>) {
        container.removeAllViews()
        nodes.forEachIndexed { index, node ->
            val view = build(node, container)
            if (node !is UiNode.Section || node.marginTop != null) {
                (view.layoutParams as ViewGroup.MarginLayoutParams).topMargin =
                    container.dp(node.marginTop ?: if (index == 0) 0 else theme.gap)
            }
            container.addView(view)
        }
    }

    fun build(node: UiNode, parent: ViewGroup): View = when (node) {
        is UiNode.Native, is UiNode.Conditional -> error("$node can't be built")
        is UiNode.Section -> (inflate(R.layout.remote_ui_section, parent) as TextView).apply {
            show(node.text)
            node.textColor?.let { setTextColor(theme.resolve(it)) }
        }
        is UiNode.Text -> text(node, parent)
        is UiNode.Button -> button(node, parent)
        is UiNode.Image -> image(node, parent)
        is UiNode.Row -> row(node, parent)
        is UiNode.Card -> card(node, parent)
        is UiNode.Spacer -> View(parent.context).apply {
            layoutParams = fullWidth(parent.dp(node.height))
        }
        is UiNode.Divider -> View(parent.context).apply {
            setBackgroundColor(theme.resolve(node.color ?: "line"))
            layoutParams = fullWidth(parent.dp(1).coerceAtLeast(1))
        }
        is UiNode.Badge -> badge(node, parent)
        is UiNode.Progress -> progress(node, parent)
        is UiNode.Toggle -> toggle(node, parent)
        is UiNode.Choice -> choice(node, parent)
        is UiNode.Expand -> expand(node, parent)
        is UiNode.Columns -> columns(node, parent)
        is UiNode.Carousel -> carousel(node, parent)
    }

    private fun TextView.show(value: String?) {
        text = value
        if (value != null && UiMemory.isPrivate(value)) tag = NO_CAPTURE
    }

    private fun text(node: UiNode.Text, parent: ViewGroup): View = TextView(parent.context).apply {
        setTextAppearance(
            when (node.style) {
                "display" -> R.style.TextAppearance_Rayclip_Display
                "title" -> R.style.TextAppearance_Rayclip_Title
                "headline" -> R.style.TextAppearance_Rayclip_Headline
                "caption" -> R.style.TextAppearance_Rayclip_Caption
                "overline" -> R.style.TextAppearance_Rayclip_Overline
                else -> R.style.TextAppearance_Rayclip_Body
            }
        )
        ThemeApplier.apply(this, theme)
        show(node.text)
        node.size?.let { textSize = it * theme.textScale / 100f }
        gravity = if (node.centered) Gravity.CENTER else Gravity.START or Gravity.CENTER_VERTICAL
        node.textColor?.let { setTextColor(theme.resolve(it)) }
        UiAssets.ICONS[node.icon]?.let { icon ->
            setCompoundDrawablesRelativeWithIntrinsicBounds(icon, 0, 0, 0)
            compoundDrawablePadding = dp(12)
            compoundDrawableTintList = textColors
        }
        layoutParams = fullWidth()
    }

    private fun image(node: UiNode.Image, parent: ViewGroup): View = ImageView(parent.context).apply {
        scaleType = ImageView.ScaleType.FIT_CENTER
        contentDescription = node.description
        if (node.description == null) importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        layoutParams = fullWidth(dp(node.height))
        if (node.background != null || node.corner > 0) {
            background = GradientDrawable().apply {
                cornerRadius = dp(node.corner).toFloat()
                node.background?.let { setColor(theme.resolve(it)) }
            }
            clipToOutline = node.corner > 0
        }
        val art = UiAssets.ART[node.source]
        if (art != null) {
            setImageResource(art)
        } else {
            load(node.source) {
                crossfade(true)
                listener(onError = { _, _ -> visibility = View.GONE })
            }
        }
        node.click?.let { click -> setOnClickListener { onClick(click) } }
    }

    private fun button(node: UiNode.Button, parent: ViewGroup): View {
        val layout = when (node.style) {
            "soft" -> R.layout.remote_ui_button_soft
            "inverse" -> R.layout.remote_ui_button_inverse
            "text" -> R.layout.remote_ui_button_text
            else -> R.layout.remote_ui_button_primary
        }
        return (inflate(layout, parent) as MaterialButton).apply {
            show(node.text)
            UiAssets.ICONS[node.icon]?.let(::setIconResource)
            node.background?.let { backgroundTintList = ColorStateList.valueOf(theme.resolve(it)) }
            node.textColor?.let {
                setTextColor(theme.resolve(it))
                iconTint = ColorStateList.valueOf(theme.resolve(it))
            }
            setOnClickListener { onClick(node.click) }
        }
    }

    private fun baseRow(title: String, body: String?, icon: String?, parent: ViewGroup): RemoteUiRowBinding {
        val row = RemoteUiRowBinding.inflate(LayoutInflater.from(parent.context), parent, false)
        ThemeApplier.apply(row.root, theme)
        val drawable = UiAssets.ICONS[icon]
        if (drawable != null) row.rowIcon.setImageResource(drawable) else row.rowIcon.visibility = View.GONE
        row.rowTitle.show(title)
        row.rowBody.show(body)
        row.rowBody.visibility = if (body == null) View.GONE else View.VISIBLE
        return row
    }

    private fun row(node: UiNode.Row, parent: ViewGroup): View {
        val row = baseRow(node.title, node.body, node.icon, parent)
        if (node.value != null) {
            row.rowValue.visibility = View.VISIBLE
            row.rowValue.show(node.value)
        }
        node.textColor?.let(theme::resolve)?.let {
            row.rowTitle.setTextColor(it)
            row.rowBody.setTextColor(it)
            row.rowValue.setTextColor(it)
            row.rowChevron.imageTintList = ColorStateList.valueOf(it)
        }
        val click = node.click
        if (click == null) {
            row.rowChevron.visibility = View.GONE
            row.root.background = null
            row.root.isClickable = false
            row.root.isFocusable = false
        } else {
            when (click.action) {
                UiAction.OPEN_URL, UiAction.GET_MAC -> row.rowChevron.setImageResource(R.drawable.ic_lc_external)
                // These act right here, so an arrow would be misleading.
                UiAction.SET, UiAction.SHOW_MESSAGE, UiAction.COPY_TEXT, UiAction.CLOSE ->
                    row.rowChevron.visibility = View.GONE
                else -> Unit
            }
            row.root.setOnClickListener { onClick(click) }
        }
        return row.root
    }

    private fun toggle(node: UiNode.Toggle, parent: ViewGroup): View {
        val row = baseRow(node.title, node.body, node.icon, parent)
        row.rowChevron.visibility = View.GONE
        val switch = MaterialSwitch(parent.context).apply {
            isClickable = false
            isFocusable = false
            importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
        }
        ThemeApplier.apply(switch, theme)
        row.root.addView(switch)
        val sync = {
            switch.isChecked = UiMemory[node.key] == "on"
            row.root.stateDescription(if (switch.isChecked) "on" else "off")
        }
        sync()
        switch.jumpDrawablesToCurrentState()
        row.root.keepInSync(sync)
        row.root.setOnClickListener {
            UiMemory.set(node.key, if (switch.isChecked) "off" else "on", node.save)
        }
        return row.root
    }

    /** Switches and choices update in place, so they animate instead of being rebuilt. */
    private fun View.keepInSync(sync: () -> Unit) {
        addOnAttachStateChangeListener(object : View.OnAttachStateChangeListener {
            override fun onViewAttachedToWindow(view: View) {
                sync()
                UiMemory.addListener(sync)
            }

            override fun onViewDetachedFromWindow(view: View) = UiMemory.removeListener(sync)
        })
    }

    private fun View.stateDescription(value: String) {
        ViewCompat.setStateDescription(this, value)
    }

    private fun choice(node: UiNode.Choice, parent: ViewGroup): View {
        val group = ChipGroup(parent.context).apply {
            layoutParams = fullWidth()
            chipSpacingHorizontal = dp(8)
            chipSpacingVertical = dp(8)
        }
        val chips = node.options.map { option ->
            (inflate(R.layout.remote_ui_button_soft, group) as MaterialButton).apply {
                text = option.label
                isCheckable = true
                minHeight = dp(40)
                minimumHeight = dp(40)
                minWidth = 0
                minimumWidth = 0
                setPadding(dp(16), 0, dp(16), 0)
                textSize = 14f * theme.textScale / 100
                backgroundTintList = checked(theme.color("primary"), theme.color("fill"))
                setTextColor(checked(theme.color("onPrimary"), theme.color("text")))
                layoutParams = ViewGroup.MarginLayoutParams(
                    ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT
                )
                setOnClickListener {
                    UiMemory.set(node.key, option.value, node.save)
                    isChecked = true
                }
                group.addView(this)
            }
        }
        val sync = {
            val current = UiMemory[node.key]
            chips.forEachIndexed { index, chip -> chip.isChecked = node.options[index].value == current }
        }
        sync()
        group.keepInSync(sync)
        return group
    }

    private fun expand(node: UiNode.Expand, parent: ViewGroup): View {
        val card = RemoteUiCardBinding.inflate(LayoutInflater.from(parent.context), parent, false)
        ThemeApplier.apply(card.root, theme)
        val header = baseRow(node.title, null, node.icon, card.cardContent)
        val body = LinearLayout(parent.context).apply {
            orientation = LinearLayout.VERTICAL
            layoutParams = fullWidth()
        }
        stack(body, node.children, theme.cardPadding, first = 0)
        fun show(open: Boolean) {
            body.visibility = if (open) View.VISIBLE else View.GONE
            header.rowChevron.animate().rotation(if (open) 90f else 0f).setDuration(150).start()
            header.root.stateDescription(if (open) "expanded" else "collapsed")
        }
        show(false)
        header.root.setOnClickListener { show(body.visibility != View.VISIBLE) }
        card.cardContent.addView(header.root)
        card.cardContent.addView(body)
        return card.root
    }

    private fun badge(node: UiNode.Badge, parent: ViewGroup): View = TextView(parent.context).apply {
        setTextAppearance(R.style.TextAppearance_Rayclip_Caption)
        ThemeApplier.applyFont(this, theme)
        textSize = 12f * theme.textScale / 100
        show(node.text)
        maxLines = 1
        ellipsize = TextUtils.TruncateAt.END
        gravity = Gravity.CENTER_VERTICAL
        setPadding(dp(10), dp(4), dp(10), dp(4))
        setTextColor(theme.resolve(node.textColor ?: "onPrimary"))
        background = GradientDrawable().apply {
            cornerRadius = dp(20).toFloat()
            setColor(theme.resolve(node.background ?: "primary"))
        }
        UiAssets.ICONS[node.icon]?.let { icon ->
            val drawable = context.getDrawable(icon)?.mutate()?.apply { setBounds(0, 0, dp(14), dp(14)) }
            setCompoundDrawablesRelative(drawable, null, null, null)
            compoundDrawablePadding = dp(5)
            compoundDrawableTintList = textColors
        }
        layoutParams = LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT
        ).apply {
            gravity = when (node.align) {
                "center" -> Gravity.CENTER_HORIZONTAL
                "end" -> Gravity.END
                else -> Gravity.START
            }
        }
    }

    private fun progress(node: UiNode.Progress, parent: ViewGroup): View =
        LinearProgressIndicator(parent.context).apply {
            trackCornerRadius = dp(4)
            trackThickness = dp(8)
            setIndicatorColor(theme.resolve(node.color ?: "primary"))
            trackColor = theme.color("line")
            isIndeterminate = node.percent == null
            node.percent?.let { setProgressCompat(it, false) }
            layoutParams = fullWidth()
        }

    private fun columns(node: UiNode.Columns, parent: ViewGroup): View =
        LinearLayout(parent.context).apply {
            orientation = LinearLayout.HORIZONTAL
            layoutParams = fullWidth()
            node.children.forEachIndexed { index, child ->
                val cell = LinearLayout(context).apply {
                    orientation = LinearLayout.VERTICAL
                    layoutParams = LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.MATCH_PARENT, 1f)
                        .apply { if (index > 0) marginStart = dp(node.gap) }
                }
                cell.addView(build(child, cell).withTopMargin(child.marginTop ?: 0))
                addView(cell)
            }
        }

    private fun carousel(node: UiNode.Carousel, parent: ViewGroup): View {
        val strip = LinearLayout(parent.context).apply { orientation = LinearLayout.HORIZONTAL }
        node.children.forEachIndexed { index, child ->
            val cell = LinearLayout(parent.context).apply {
                orientation = LinearLayout.VERTICAL
                layoutParams = LinearLayout.LayoutParams(
                    dp(node.itemWidth), ViewGroup.LayoutParams.WRAP_CONTENT
                ).apply { if (index > 0) marginStart = dp(node.gap) }
            }
            cell.addView(build(child, cell).withTopMargin(child.marginTop ?: 0))
            strip.addView(cell)
        }
        return HorizontalScrollView(parent.context).apply {
            isHorizontalScrollBarEnabled = false
            overScrollMode = View.OVER_SCROLL_NEVER
            layoutParams = fullWidth()
            addView(strip)
        }
    }

    private fun card(node: UiNode.Card, parent: ViewGroup): View {
        val card = RemoteUiCardBinding.inflate(LayoutInflater.from(parent.context), parent, false)
        ThemeApplier.apply(card.root, theme)
        node.background?.let { card.root.setCardBackgroundColor(theme.resolve(it)) }
        val inset = node.padding ?: theme.cardPadding
        stack(card.cardContent, node.children, inset, first = inset)
        node.click?.let { click -> card.root.setOnClickListener { onClick(click) } }
        return card.root
    }

    /** Stacks [children] inside a card. */
    private fun stack(content: LinearLayout, children: List<UiNode>, inset: Int, first: Int) {
        children.forEachIndexed { index, child ->
            val previous = children.getOrNull(index - 1)
            if (child.isRow && previous?.isRow == true) {
                content.addView(inflate(R.layout.remote_ui_divider, content))
            }
            val view = build(child, content)
            val params = view.layoutParams as ViewGroup.MarginLayoutParams
            if (child.isRow || child is UiNode.Spacer) {
                params.topMargin = content.dp(child.marginTop ?: 0)
            } else {
                // Rows carry their own padding; everything else is inset here.
                params.marginStart = content.dp(inset)
                params.marginEnd = content.dp(inset)
                params.topMargin = content.dp(child.marginTop ?: if (previous == null) first else 10)
                if (index == children.lastIndex) params.bottomMargin = content.dp(inset)
            }
            content.addView(view)
        }
    }

    private val UiNode.isRow get() = this is UiNode.Row || this is UiNode.Toggle

    private fun View.withTopMargin(value: Int): View = apply {
        (layoutParams as ViewGroup.MarginLayoutParams).topMargin = dp(value)
    }

    private fun checked(on: Int, off: Int) = ColorStateList(
        arrayOf(intArrayOf(android.R.attr.state_checked), intArrayOf()), intArrayOf(on, off)
    )

    private fun inflate(layout: Int, parent: ViewGroup): View =
        LayoutInflater.from(parent.context).inflate(layout, parent, false)
            .also { ThemeApplier.apply(it, theme) }

    private fun fullWidth(height: Int = ViewGroup.LayoutParams.WRAP_CONTENT) =
        LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, height)

    private companion object {
        const val NO_CAPTURE = "ph-no-capture"
    }
}

internal fun View.dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()
