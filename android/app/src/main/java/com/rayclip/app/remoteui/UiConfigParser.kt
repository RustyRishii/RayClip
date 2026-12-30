package com.rayclip.app.remoteui

import org.json.JSONArray
import org.json.JSONObject

/**
 * Turns untrusted JSON into a [UiConfig]. Returns null when the document as a whole is unusable;
 * components that are unknown or malformed are skipped so older apps survive newer JSON.
 *
 * With a [report] callback it also explains everything it skipped or corrected. check-ui.sh uses
 * that, so the checker and the app can never disagree.
 */
class UiConfigParser(
    private val versionCode: Int,
    private val report: ((path: String, problem: String) -> Unit)? = null,
) {
    private var customScreenIds: Set<String> = emptySet()
    private val keysSet = mutableSetOf<String>()
    private val keysRead = mutableMapOf<String, String>()

    fun parse(raw: String): UiConfig? {
        val root = runCatching { Fields(JSONObject(raw), "") }.getOrElse {
            report?.invoke("", "not valid JSON: ${it.message}")
            return null
        }
        if (root.int("schema", 0..Int.MAX_VALUE) != SCHEMA) {
            root.problem("schema", "must be $SCHEMA")
            return null
        }
        val custom = root.child("screens")
        customScreenIds = custom?.keys().orEmpty()

        val config = UiConfig(
            theme = root.child("theme")?.let(::theme) ?: UiTheme.DEFAULT,
            tabs = root.child("tabs")?.let(::tabs).orEmpty(),
            builtInScreens = UiSchema.SCREENS.keys.mapNotNull { name ->
                root.list(name)?.let { name to appScreen(name, it) }
            }.toMap(),
            customScreens = custom?.let(::customScreens).orEmpty(),
            onboarding = root.child("onboarding")?.let(::onboarding),
            header = root.child("header")?.let(::header) ?: UiHeader(),
            bubble = root.child("bubble")?.let(::bubble) ?: UiBubble(),
            lists = root.child("lists")?.let(::lists) ?: UiLists(),
            strings = root.child("strings")?.let(::strings).orEmpty(),
            state = root.child("state")?.let(::state).orEmpty(),
        )
        root.finish()
        keysRead.filterKeys { it !in keysSet && !it.startsWith(APP_PREFIX) }.forEach { (key, path) ->
            report?.invoke(path, "nothing ever sets \"$key\"")
        }
        return config.takeIf { it != UiConfig() }
    }

    private fun theme(fields: Fields): UiTheme {
        val colors = fields.child("colors")?.let { group ->
            UiTheme.DEFAULT_COLORS.keys.mapNotNull { name ->
                val hex = group.string(name) ?: return@mapNotNull null
                val color = UiTheme.parseHex(hex)
                if (color == null) group.problem(name, "must look like \"#1A2B3C\"")
                color?.let { name to it }
            }.toMap().also { group.finish() }
        }.orEmpty()
        val corners = fields.child("corners")
        val spacing = fields.child("spacing")
        val default = UiTheme.DEFAULT
        val theme = UiTheme(
            colors = colors,
            cardCorner = corners?.int("card", 0..48) ?: default.cardCorner,
            buttonCorner = corners?.int("button", 0..48) ?: default.buttonCorner,
            iconCorner = corners?.int("icon", 0..20) ?: default.iconCorner,
            gap = spacing?.int("gap", 0..48) ?: default.gap,
            side = spacing?.int("side", 0..48) ?: default.side,
            cardPadding = spacing?.int("card", 0..48) ?: default.cardPadding,
            font = fields.choice("font", UiTheme.FONTS.keys, default.font),
            textScale = fields.int("textScale", 80..140) ?: default.textScale,
        )
        corners?.finish()
        spacing?.finish()
        fields.finish()
        theme.contrastIssues().forEach { fields.problem("colors", it) }
        return theme
    }

    private fun tabs(fields: Fields): Map<String, UiTab> =
        UiSchema.TABS.mapNotNull { name ->
            fields.child(name)?.let { tab ->
                val hidden = tab.bool("hidden", false)
                // Home and Settings hold Send and Unpair, which users must be able to reach.
                if (hidden && name != UiSchema.FILES) tab.problem("hidden", "only works for files")
                name to UiTab(tab.string("label"), tab.icon(), hidden && name == UiSchema.FILES)
                    .also { tab.finish() }
            }
        }.toMap().also { fields.finish() }

    private fun header(fields: Fields) = UiHeader(
        title = fields.string("title"),
        logo = fields.bool("logo", true),
        icon = fields.icon(),
        background = fields.color("background"),
        iconColor = fields.color("iconColor"),
    ).also { fields.finish() }

    private fun bubble(fields: Fields) = UiBubble(
        icon = fields.icon(),
        size = fields.int("size", 40..80) ?: UiBubble().size,
        background = fields.color("background"),
        border = fields.color("border"),
        iconColor = fields.color("iconColor"),
    ).also { fields.finish() }

    private fun lists(fields: Fields): UiLists {
        val default = UiLists()
        val clips = fields.child("clips")
        val files = fields.child("files")
        val result = UiLists(
            clipLines = clips?.int("lines", 1..12) ?: default.clipLines,
            clipTextSize = clips?.int("size", 10..32) ?: default.clipTextSize,
            clipIcon = clips?.bool("icon", true) ?: true,
            clipTime = clips?.bool("time", true) ?: true,
            clipDelete = clips?.bool("delete", true) ?: true,
            macIcon = clips?.icon("macIcon") ?: default.macIcon,
            phoneIcon = clips?.icon("phoneIcon") ?: default.phoneIcon,
            fileBadge = files?.bool("badge", true) ?: true,
            fileDetails = files?.bool("details", true) ?: true,
            fileArrow = files?.bool("arrow", true) ?: true,
        )
        clips?.finish()
        files?.finish()
        fields.finish()
        return result
    }

    private fun strings(fields: Fields): Map<String, UiString> {
        val result = mutableMapOf<String, UiString>()
        fields.keys().forEach { name ->
            val entry = UiStrings.ALL[name]
            if (entry == null) {
                fields.skip(name)
                fields.problem(name, "is not a text this app has (see REMOTE_TEXT.md)")
                return@forEach
            }
            val text = if (entry.plural) {
                val forms = fields.child(name) ?: return@forEach
                val one = forms.required("one")
                val other = forms.required("other")
                forms.finish()
                if (one == null || other == null) return@forEach
                UiString(other = other, one = one)
            } else {
                UiString(fields.string(name) ?: return@forEach)
            }
            // A wrong placeholder would crash when the app fills it in, so it is never accepted.
            val problem = UiStrings.problem(entry, text.one) ?: UiStrings.problem(entry, text.other)
            if (problem == null) result[name] = text else fields.problem(name, problem)
        }
        fields.finish()
        return result
    }

    private fun state(fields: Fields): Map<String, String> =
        fields.keys().filter { fields.validKey(it) }.mapNotNull { key ->
            keysSet += key
            fields.string(key)?.let { key to it }
        }.toMap().also { fields.finish() }

    private fun customScreens(fields: Fields): Map<String, UiScreen> =
        fields.keys().mapNotNull { id ->
            val screen = fields.child(id) ?: return@mapNotNull null
            val content = screen.list("content")?.let { nodes(it, native = null) }
            if (content == null) screen.problem("content", "is required")
            val title = screen.string("title")
            screen.finish()
            content?.let { id to UiScreen(title, it) }
        }.toMap()

    private fun onboarding(fields: Fields): UiOnboarding? {
        val pages = fields.list("pages").orEmpty().mapNotNull { page ->
            val content = page.list("content")?.let { nodes(it, native = null) }
            page.finish()
            content?.takeIf { it.isNotEmpty() }
        }.take(MAX_PAGES)
        val result = UiOnboarding(
            fields.string("skip"), fields.string("next"), fields.string("start"), pages
        )
        fields.finish()
        if (pages.isEmpty()) {
            fields.problem("pages", "needs at least one page with content")
            return null
        }
        return result
    }

    private fun appScreen(name: String, items: List<Fields>): List<UiNode> {
        val blocks = UiSchema.SCREENS.getValue(name)
        val nodes = nodes(items, blocks)
        val present = nodes.filterIsInstance<UiNode.Native>().map { it.id }.toSet()
        nodes.filterIsInstance<UiNode.Conditional>().forEach { conditional ->
            val id = (conditional.node as? UiNode.Native)?.id
            if (id != null && blocks.getValue(id).required && id !in present) {
                report?.invoke(name, "\"$id\" is required, so it can't depend only on showIf or hideIf")
            }
        }
        val missing = blocks.filter { (id, block) -> block.required && id !in present }.keys
        missing.forEach {
            report?.invoke(name, "\"$it\" is required, so the app will add it at the end")
        }
        return nodes + missing.map { UiNode.Native(it) }
    }

    /** [native] is null where native blocks aren't available. */
    private fun nodes(
        items: List<Fields>,
        native: Map<String, UiSchema.Block>?,
        depth: Int = 0,
    ): List<UiNode> {
        val seen = mutableSetOf<String>()
        return items.mapNotNull { fields ->
            val node = node(fields, native, depth)
            // A native view can only be in one place at a time.
            if (node is UiNode.Native && !seen.add(node.id)) {
                if (!fields.versioned) fields.problem("id", "\"${node.id}\" is already on this screen")
                null
            } else {
                node
            }
        }
    }

    private fun node(fields: Fields, native: Map<String, UiSchema.Block>?, depth: Int): UiNode? {
        val min = fields.int("minVersion", 0..Int.MAX_VALUE)
        val max = fields.int("maxVersion", 0..Int.MAX_VALUE)
        // The checker looks at every component, whichever version it is for.
        if (report == null && versionCode !in (min ?: 0)..(max ?: Int.MAX_VALUE)) return null
        fields.versioned = min != null || max != null

        val type = fields.required("type") ?: return null
        val marginTop = fields.int("marginTop", 0..120)
        val showIf = fields.condition("showIf")
        val hideIf = fields.condition("hideIf")
        val node = when (type) {
            "native" -> native(fields, native, marginTop)
            "section" -> fields.required("text")?.let {
                UiNode.Section(it, fields.color("textColor"), marginTop)
            }
            "text" -> fields.required("text")?.let {
                UiNode.Text(
                    text = it,
                    style = fields.choice("style", TEXT_STYLES, "body"),
                    size = fields.int("size", 10..48),
                    icon = fields.icon(),
                    centered = fields.choice("align", setOf("start", "center"), "start") == "center",
                    textColor = fields.color("textColor"),
                    marginTop = marginTop,
                )
            }
            "button" -> button(fields, marginTop)
            "image" -> image(fields, marginTop)
            "row" -> row(fields, fields.color("textColor"), marginTop)
            "banner" -> row(fields, fields.color("textColor") ?: "onPrimary", null)?.let {
                UiNode.Card(listOf(it), fields.color("background") ?: "primary", null, marginTop)
            }
            "card" -> card(fields, marginTop, depth)
            "divider" -> UiNode.Divider(fields.color("color"), marginTop)
            "badge" -> fields.required("text")?.let {
                UiNode.Badge(
                    it, fields.icon(), fields.choice("align", ALIGNMENTS, "start"),
                    fields.color("background"), fields.color("textColor"), marginTop,
                )
            }
            "progress" -> UiNode.Progress(fields.int("percent", 0..100), fields.color("color"), marginTop)
            "toggle" -> toggle(fields, marginTop)
            "choice" -> choice(fields, marginTop)
            "expand" -> fields.required("title")?.let { title ->
                children(fields, depth)?.let { UiNode.Expand(title, fields.icon(), it, marginTop) }
            }
            "columns" -> children(fields, depth, max = 4)?.let {
                UiNode.Columns(it, fields.int("gap", 0..48) ?: 12, marginTop)
            }
            "carousel" -> children(fields, depth)?.let {
                UiNode.Carousel(
                    it, fields.int("itemWidth", 80..340) ?: 240, fields.int("gap", 0..48) ?: 12, marginTop
                )
            }
            "spacer" -> UiNode.Spacer(fields.int("height", 0..200) ?: 12, marginTop)
            else -> {
                fields.problem("type", "\"$type\" is not a component this app knows")
                return null
            }
        }
        if (node == null) return null
        fields.finish()
        return if (showIf.isEmpty() && hideIf.isEmpty()) node
        else UiNode.Conditional(node, showIf, hideIf)
    }

    private fun toggle(fields: Fields, marginTop: Int?): UiNode? {
        val title = fields.required("title") ?: return null
        val key = fields.key() ?: return null
        return UiNode.Toggle(
            title, fields.string("body"), fields.icon(), key, fields.bool("save", false), marginTop
        )
    }

    private fun choice(fields: Fields, marginTop: Int?): UiNode? {
        val key = fields.key() ?: return null
        val options = fields.list("options").orEmpty().mapNotNull { option ->
            val label = option.required("label")
            val value = option.string("value") ?: label
            option.finish()
            if (label == null || value == null) null else UiOption(label, value)
        }
        if (options.isEmpty()) {
            fields.problem("options", "needs at least one { \"label\", \"value\" }")
            return null
        }
        return UiNode.Choice(key, options, fields.bool("save", false), marginTop)
    }

    private fun children(fields: Fields, depth: Int, max: Int = MAX_ITEMS): List<UiNode>? {
        if (depth >= MAX_DEPTH) {
            fields.problem("children", "is nested too deeply")
            return null
        }
        val items = fields.list("children").orEmpty().filter { child ->
            (child.string("type") !in NOT_NESTED).also { allowed ->
                if (!allowed) child.problem("type", "can only be placed directly on a screen")
            }
        }
        if (items.size > max) fields.problem("children", "can hold at most $max")
        return nodes(items.take(max), native = null, depth + 1).ifEmpty {
            fields.problem("children", "needs at least one component")
            null
        }
    }

    private fun native(
        fields: Fields,
        blocks: Map<String, UiSchema.Block>?,
        marginTop: Int?,
    ): UiNode? {
        val id = fields.required("id") ?: return null
        val block = blocks?.get(id)
        if (block == null) {
            fields.problem(
                "id",
                if (blocks == null) "native blocks can't be used here"
                else "\"$id\" isn't on this screen (use ${blocks.keys.joinToString()})",
            )
            return null
        }
        val texts = fields.child("texts")?.let { group ->
            block.texts.mapNotNull { slot -> group.string(slot)?.let { slot to it } }.toMap()
                .also { group.finish() }
        }.orEmpty()
        val icons = fields.child("icons")?.let { group ->
            block.icons.mapNotNull { slot ->
                val name = group.string(slot) ?: return@mapNotNull null
                if (name in UiAssets.ICONS || name in UiAssets.ART) return@mapNotNull slot to name
                group.problem(slot, "\"$name\" is not an icon or picture this app has")
                null
            }.toMap().also { group.finish() }
        }.orEmpty()
        val hide = fields.strings("hide").filter { part ->
            (part in block.hide).also {
                if (!it) fields.problem("hide", "\"$part\" can't be hidden (use ${block.hide.joinToString()})")
            }
        }.toSet()
        return UiNode.Native(
            id, texts, fields.color("background"), fields.color("textColor"), marginTop, icons, hide
        )
    }

    private fun button(fields: Fields, marginTop: Int?): UiNode? {
        val text = fields.required("text") ?: return null
        val click = click(fields)
        if (click == null) {
            if (!fields.hasAction()) fields.problem("action", "is required")
            return null
        }
        return UiNode.Button(
            text = text,
            style = fields.choice("style", BUTTON_STYLES, "primary"),
            icon = fields.icon(),
            click = click,
            background = fields.color("background"),
            textColor = fields.color("textColor"),
            marginTop = marginTop,
        )
    }

    private fun image(fields: Fields, marginTop: Int?): UiNode? {
        val source = fields.required("source") ?: return null
        if (source !in UiAssets.ART && !source.startsWith("https://")) {
            fields.problem("source", "must be ${UiAssets.ART.keys.joinToString()} or an https link")
            return null
        }
        return UiNode.Image(
            source = source,
            height = fields.int("height", 16..400) ?: 120,
            description = fields.string("description"),
            background = fields.color("background"),
            corner = fields.int("corner", 0..80) ?: 0,
            marginTop = marginTop,
            click = click(fields),
        )
    }

    private fun row(fields: Fields, textColor: String?, marginTop: Int?): UiNode.Row? {
        val title = fields.required("title") ?: return null
        val click = click(fields)
        if (click == null && fields.hasAction()) return null
        return UiNode.Row(
            title, fields.string("body"), fields.icon(), click, textColor, marginTop, fields.string("value")
        )
    }

    private fun card(fields: Fields, marginTop: Int?, depth: Int): UiNode? {
        val children = children(fields, depth) ?: return null
        return UiNode.Card(
            children, fields.color("background"), fields.int("padding", 0..48), marginTop, click(fields)
        )
    }

    /** A single "action", or a list of "actions" that all have to be valid. */
    private fun click(fields: Fields): UiClick? {
        val list = fields.list("actions") ?: return singleClick(fields)
        val clicks = list.map { step -> singleClick(step).also { step.finish() } }
        if (clicks.isEmpty() || null in clicks) return null
        return clicks.first()!!.copy(also = clicks.drop(1).filterNotNull())
    }

    private fun singleClick(fields: Fields): UiClick? {
        val key = fields.string("action") ?: return null
        val action = UiAction.entries.firstOrNull { it.key == key }
        return when (action) {
            null -> {
                fields.problem("action", "\"$key\" is not an action this app knows")
                null
            }
            UiAction.OPEN_URL -> {
                val url = fields.string("url")?.takeIf { it.startsWith("https://") }
                if (url == null) fields.problem("url", "must start with https://")
                url?.let { UiClick(action, it) }
            }
            UiAction.SHOW_MESSAGE -> fields.required("message")?.let { UiClick(action, it) }
            UiAction.COPY_TEXT -> fields.required("value")?.let { UiClick(action, it) }
            UiAction.SET -> {
                val name = fields.key()
                val value = fields.required("value")
                if (name == null || value == null) null
                else UiClick(action, name, value, fields.bool("save", false))
            }
            UiAction.OPEN_SCREEN, UiAction.OPEN_SHEET -> {
                val screen = fields.string("screen")?.takeIf { it in customScreenIds }
                if (screen == null) fields.problem("screen", "must be the name of something in \"screens\"")
                screen?.let { UiClick(action, it) }
            }
            else -> UiClick(action)
        }
    }

    /** One JSON object, remembering where it is and which fields have been read. */
    private inner class Fields(private val json: JSONObject, private val path: String) {
        private val used = mutableSetOf<String>()
        var versioned = false

        fun keys(): Set<String> = json.keys().asSequence().toSet()

        fun problem(key: String, problem: String) {
            report?.invoke(join(key), problem)
        }

        fun string(key: String): String? {
            val value = read(key) ?: return null
            if (value !is String) problem(key, "must be text in quotes")
            return (value as? String)?.takeIf { it.isNotBlank() }
        }

        fun required(key: String): String? =
            string(key).also { if (it == null) problem(key, "is required") }

        fun int(key: String, range: IntRange): Int? {
            val value = read(key) ?: return null
            if (value !is Number) {
                problem(key, "must be a number without quotes")
                return null
            }
            val number = value.toInt()
            if (number !in range) problem(key, "must be between ${range.first} and ${range.last}")
            return number.coerceIn(range)
        }

        fun choice(key: String, options: Set<String>, default: String): String {
            val value = string(key) ?: return default
            if (value in options) return value
            problem(key, "must be one of ${options.joinToString()}")
            return default
        }

        fun color(key: String): String? {
            val value = string(key) ?: return null
            if (UiTheme.parseHex(value) != null || value in UiTheme.DEFAULT_COLORS) return value
            problem(key, "must look like \"#1A2B3C\" or be a theme colour name")
            return null
        }

        fun bool(key: String, default: Boolean): Boolean {
            val value = read(key) ?: return default
            if (value !is Boolean) problem(key, "must be true or false, without quotes")
            return value as? Boolean ?: default
        }

        fun strings(key: String): List<String> {
            val value = read(key) ?: return emptyList()
            if (value !is JSONArray) problem(key, "must be a list like [\"a\", \"b\"]")
            return (value as? JSONArray)
                ?.let { array -> (0 until array.length()).mapNotNull { array.opt(it) as? String } }
                .orEmpty()
        }

        fun hasAction() = json.has("action") || json.has("actions")

        fun skip(key: String) {
            used += key
        }

        fun validKey(name: String): Boolean {
            if (KEY.matches(name)) return true
            problem(name, "can only use letters, numbers and _")
            skip(name)
            return false
        }

        /** The "key" field, for components that store a value. */
        fun key(): String? {
            val name = required("key") ?: return null
            if (!KEY.matches(name)) {
                problem("key", "can only use letters, numbers and _")
                return null
            }
            keysSet += name
            return name
        }

        fun condition(key: String): Map<String, String> {
            val group = child(key) ?: return emptyMap()
            return group.keys().mapNotNull { name ->
                keysRead.putIfAbsent(name, join(key))
                if (name.startsWith(APP_PREFIX) && name !in APP_KEYS) {
                    group.problem(name, "is not something the app reports")
                }
                group.string(name)?.let { name to it }
            }.toMap()
        }

        fun icon(field: String = "icon"): String? {
            val value = string(field) ?: return null
            if (value in UiAssets.ICONS) return value
            problem(field, "\"$value\" is not an icon this app has")
            return null
        }

        fun child(key: String): Fields? {
            val value = read(key) ?: return null
            if (value !is JSONObject) problem(key, "must be { ... }")
            return (value as? JSONObject)?.let { Fields(it, join(key)) }
        }

        fun list(key: String): List<Fields>? {
            val value = read(key) ?: return null
            if (value !is JSONArray) {
                problem(key, "must be a list [ ... ]")
                return null
            }
            return (0 until minOf(value.length(), MAX_ITEMS)).mapNotNull { index ->
                val item = value.opt(index)
                if (item !is JSONObject) report?.invoke("${join(key)}[$index]", "must be { ... }")
                (item as? JSONObject)?.let { Fields(it, "${join(key)}[$index]") }
            }
        }

        fun finish() {
            if (report == null) return
            (keys() - used).forEach { problem(it, "is not used here (check the spelling)") }
        }

        private fun read(key: String): Any? {
            used += key
            return json.opt(key)?.takeIf { it != JSONObject.NULL }
        }

        private fun join(key: String) = if (path.isEmpty()) key else "$path.$key"
    }

    companion object {
        const val SCHEMA = 1
        private const val MAX_ITEMS = 100
        private const val MAX_PAGES = 6
        private const val MAX_DEPTH = 3
        const val APP_PREFIX = "app."

        /** Values the app keeps up to date, for showIf and {{...}}. */
        val APP_KEYS = setOf(
            "app.paired", "app.bubble", "app.screenshots", "app.mac_name", "app.phone_name", "app.version",
        )
        private val KEY = Regex("[A-Za-z0-9_]+")
        private val ALIGNMENTS = setOf("start", "center", "end")
        private val TEXT_STYLES = setOf("display", "title", "headline", "body", "caption", "overline")
        private val BUTTON_STYLES = setOf("primary", "soft", "inverse", "text")
        private val NOT_NESTED = setOf("native", "section", "banner")
    }
}
