package com.rayclip.app.remoteui

/** Everything remote JSON is allowed to trigger. Components with any other action are dropped. */
enum class UiAction(val key: String) {
    SEND_CLIPBOARD("send_clipboard"),
    OPEN_HOME("open_home"),
    OPEN_FILES("open_files"),
    OPEN_SETTINGS("open_settings"),
    OPEN_DOWNLOADS("open_downloads"),
    OPEN_PERMISSIONS("open_permissions"),
    IGNORE_BATTERY("ignore_battery"),
    GET_MAC("get_mac"),
    RATE_APP("rate_app"),
    SHARE_APP("share_app"),
    OPEN_URL("open_url"),
    OPEN_SCREEN("open_screen"),
    OPEN_SHEET("open_sheet"),
    CLOSE("close"),
    SET("set"),
    SHOW_MESSAGE("show_message"),
    COPY_TEXT("copy_text"),

    // Features that need the main screen; see MainActivity.runFeature.
    SCAN_QR("scan_qr"),
    ENTER_CODE("enter_code"),
    TOGGLE_BUBBLE("toggle_bubble"),
    SHOW_BUBBLE("show_bubble"),
    CHOOSE_SNOOZE("choose_snooze"),
    ADD_TILE("add_tile"),
    CLEAR_CLIPS("clear_clips"),
    CLEAR_FILES("clear_files"),
    UNPAIR("unpair"),
}

/**
 * @property target the URL, screen id, message or text to copy, or the key for SET.
 * @property also further actions for the same tap, run in order.
 */
data class UiClick(
    val action: UiAction,
    val target: String? = null,
    val value: String? = null,
    val save: Boolean = false,
    val also: List<UiClick> = emptyList(),
)

data class UiOption(val label: String, val value: String)

/** Colours are kept as written ("#RRGGBB" or a theme name) and resolved when drawn. */
sealed interface UiNode {
    val marginTop: Int?

    /** A stateful block that lives in the app; JSON can only place, reword and recolour it. */
    data class Native(
        val id: String,
        val texts: Map<String, String> = emptyMap(),
        val background: String? = null,
        val textColor: String? = null,
        override val marginTop: Int? = null,
        val icons: Map<String, String> = emptyMap(),
        val hide: Set<String> = emptySet(),
    ) : UiNode

    /** Shown only while every [showIf] value matches and no [hideIf] value does. */
    data class Conditional(
        val node: UiNode,
        val showIf: Map<String, String>,
        val hideIf: Map<String, String>,
    ) : UiNode {
        override val marginTop get() = node.marginTop
    }

    data class Section(
        val text: String,
        val textColor: String?,
        override val marginTop: Int?,
    ) : UiNode

    data class Text(
        val text: String,
        val style: String,
        val size: Int?,
        val icon: String?,
        val centered: Boolean,
        val textColor: String?,
        override val marginTop: Int?,
    ) : UiNode

    data class Button(
        val text: String,
        val style: String,
        val icon: String?,
        val click: UiClick,
        val background: String?,
        val textColor: String?,
        override val marginTop: Int?,
    ) : UiNode

    data class Image(
        val source: String,
        val height: Int,
        val description: String?,
        val background: String?,
        val corner: Int,
        override val marginTop: Int?,
        val click: UiClick? = null,
    ) : UiNode

    data class Row(
        val title: String,
        val body: String?,
        val icon: String?,
        val click: UiClick?,
        val textColor: String?,
        override val marginTop: Int?,
        val value: String? = null,
    ) : UiNode

    data class Card(
        val children: List<UiNode>,
        val background: String?,
        val padding: Int?,
        override val marginTop: Int?,
        val click: UiClick? = null,
    ) : UiNode

    data class Spacer(val height: Int, override val marginTop: Int?) : UiNode

    data class Divider(val color: String?, override val marginTop: Int?) : UiNode

    data class Badge(
        val text: String,
        val icon: String?,
        val align: String,
        val background: String?,
        val textColor: String?,
        override val marginTop: Int?,
    ) : UiNode

    /** [percent] is null while the amount is unknown, which shows a moving bar. */
    data class Progress(
        val percent: Int?,
        val color: String?,
        override val marginTop: Int?,
    ) : UiNode

    /** A switch that stores "on" or "off" under [key]. */
    data class Toggle(
        val title: String,
        val body: String?,
        val icon: String?,
        val key: String,
        val save: Boolean,
        override val marginTop: Int?,
    ) : UiNode

    /** Pick one of [options]; its value is stored under [key]. */
    data class Choice(
        val key: String,
        val options: List<UiOption>,
        val save: Boolean,
        override val marginTop: Int?,
    ) : UiNode

    /** A heading that opens and closes to show [children]. */
    data class Expand(
        val title: String,
        val icon: String?,
        val children: List<UiNode>,
        override val marginTop: Int?,
    ) : UiNode

    /** Side by side, sharing the width equally. */
    data class Columns(
        val children: List<UiNode>,
        val gap: Int,
        override val marginTop: Int?,
    ) : UiNode

    /** Side by side, scrolling sideways. */
    data class Carousel(
        val children: List<UiNode>,
        val itemWidth: Int,
        val gap: Int,
        override val marginTop: Int?,
    ) : UiNode
}

data class UiScreen(val title: String?, val content: List<UiNode>)

data class UiTab(val label: String?, val icon: String?, val hidden: Boolean = false)

data class UiHeader(
    val title: String? = null,
    val logo: Boolean = true,
    val icon: String? = null,
    val background: String? = null,
    val iconColor: String? = null,
)

/** The floating button. Null colours keep the built-in look. */
data class UiBubble(
    val icon: String? = null,
    val size: Int = 52,
    val background: String? = null,
    val border: String? = null,
    val iconColor: String? = null,
)

/** How rows of clips and files look. */
data class UiLists(
    val clipLines: Int = 4,
    val clipTextSize: Int = 16,
    val clipIcon: Boolean = true,
    val clipTime: Boolean = true,
    val clipDelete: Boolean = true,
    val macIcon: String = "laptop",
    val phoneIcon: String = "phone",
    val fileBadge: Boolean = true,
    val fileDetails: Boolean = true,
    val fileArrow: Boolean = true,
)

/** Replacement wording. [one] differs from [other] only for counted texts. */
data class UiString(val other: String, val one: String = other)

data class UiOnboarding(
    val skip: String?,
    val next: String?,
    val start: String?,
    val pages: List<List<UiNode>>,
)

/** Anything missing here falls back to the built-in layout. */
data class UiConfig(
    val theme: UiTheme = UiTheme.DEFAULT,
    val tabs: Map<String, UiTab> = emptyMap(),
    /** The app's own screens, keyed by [UiSchema] name. */
    val builtInScreens: Map<String, List<UiNode>> = emptyMap(),
    /** Screens that exist only in JSON, opened with open_screen. */
    val customScreens: Map<String, UiScreen> = emptyMap(),
    val onboarding: UiOnboarding? = null,
    val header: UiHeader = UiHeader(),
    val bubble: UiBubble = UiBubble(),
    val lists: UiLists = UiLists(),
    /** Keyed by [UiStrings] name. */
    val strings: Map<String, UiString> = emptyMap(),
    /** Starting values for keys used by set, toggle, choice and showIf. */
    val state: Map<String, String> = emptyMap(),
)

/** What each of the app's own screens can contain. */
object UiSchema {
    const val HOME = "home"
    const val FILES = "files"
    const val SETTINGS = "settings"
    const val PAIRING = "pairing"
    const val PAIRING_CODE = "pairing_code"
    const val PERMISSIONS = "permissions"

    /** @property required re-added if the JSON leaves it out, so a bad publish can't strand users. */
    class Block(
        val texts: Set<String> = emptySet(),
        val required: Boolean = false,
        val icons: Set<String> = emptySet(),
        val hide: Set<String> = emptySet(),
    )

    private val CLIPBOARD = Block(
        setOf("title"), required = true, icons = setOf("empty"), hide = setOf("search", "clear")
    )

    val SCREENS: Map<String, Map<String, Block>> = mapOf(
        HOME to mapOf(
            "send_card" to Block(
                setOf("button"), required = true, icons = setOf("art", "button"), hide = setOf("art")
            ),
            "bubble_card" to Block(setOf("title", "body"), icons = setOf("icon"), hide = setOf("icon", "body")),
            "bubble_snoozed" to Block(setOf("title", "button"), icons = setOf("icon"), hide = setOf("icon")),
            "clipboard_history" to CLIPBOARD,
        ),
        FILES to mapOf(
            "file_history" to Block(
                setOf("title", "button", "empty"), required = true,
                icons = setOf("empty"), hide = setOf("button"),
            ),
        ),
        SETTINGS to mapOf(
            "screenshots_card" to Block(setOf("body"), icons = setOf("icon"), hide = setOf("icon", "body")),
            "quick_send_card" to Block(
                setOf("body", "button"), icons = setOf("icon", "button"), hide = setOf("icon", "body")
            ),
            "device_name_card" to Block(),
            "unpair" to Block(setOf("title"), required = true, icons = setOf("icon"), hide = setOf("icon")),
            "version" to Block(),
        ),
        PAIRING to mapOf(
            "pair_card" to Block(
                setOf("title", "body", "scan_button", "code_button"), required = true,
                icons = setOf("art", "scan_button", "code_button"), hide = setOf("art", "body"),
            ),
            "clipboard_history" to CLIPBOARD,
        ),
        PAIRING_CODE to mapOf(
            "code_card" to Block(
                setOf("title", "body", "pair_button", "scan_button", "back_button"), required = true,
                icons = setOf("icon", "scan_button"), hide = setOf("icon", "body", "scan_button"),
            ),
        ),
        // The explanations are a Play policy disclosure, so their wording can't be changed remotely.
        PERMISSIONS to mapOf("permission_details" to Block(required = true)),
    )

    val TABS = setOf(HOME, FILES, SETTINGS)
}
