package com.rayclip.app.remoteui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class UiConfigParserTest {
    private val parser = UiConfigParser(versionCode = 14)
    private val default = File("src/main/assets/default_ui.json").readText()

    private fun home(components: String) =
        parser.parse("""{"schema":1,"home":[$components]}""")!!.builtInScreens.getValue("home")

    private fun problems(json: String): List<String> = buildList {
        UiConfigParser(14) { path, problem -> add("$path: $problem") }.parse(json)
    }

    private fun List<UiNode>.nativeIds() = filterIsInstance<UiNode.Native>().map { it.id }

    @Test
    fun `built-in layout is complete and has no problems`() {
        assertEquals(emptyList<String>(), problems(default))
        val config = parser.parse(default)!!
        UiSchema.SCREENS.forEach { (name, blocks) ->
            assertEquals(name, blocks.keys, config.builtInScreens.getValue(name).nativeIds().toSet())
        }
        assertEquals(UiSchema.TABS, config.tabs.keys)
        assertEquals(3, config.onboarding!!.pages.size)
        assertTrue(config.theme.isDefault)
    }

    @Test
    fun `default theme matches the app's colour resources`() {
        val resources = File("src/main/res/values/colors.xml").readText()
        fun resource(name: String) =
            UiTheme.parseHex(Regex("name=\"$name\">(#\\w+)").find(resources)!!.groupValues[1])
        mapOf(
            "background" to "rc_canvas", "surface" to "rc_paper", "fill" to "rc_fill",
            "line" to "rc_hairline", "text" to "rc_ink", "textSecondary" to "rc_ink_2",
            "textMuted" to "rc_ink_3", "primary" to "rc_ink", "onPrimary" to "rc_on_ink",
            "onPrimaryMuted" to "rc_on_ink_2", "error" to "rayclip_error",
        ).forEach { (theme, name) -> assertEquals(theme, resource(name), UiTheme.DEFAULT.color(theme)) }
    }

    @Test
    fun `unusable documents are rejected`() {
        assertNull(parser.parse("{ broken"))
        assertNull(parser.parse("""{"home":[]}"""))
        assertNull(parser.parse("""{"schema":2,"home":[]}"""))
        assertNull(parser.parse("""{"schema":1}"""))
    }

    @Test
    fun `required blocks are restored and duplicates dropped`() {
        assertEquals(listOf("send_card", "clipboard_history"), home("").nativeIds())
        val card = """{"type":"native","id":"send_card"}"""
        assertEquals(listOf("send_card", "clipboard_history"), home("$card,$card").nativeIds())
    }

    @Test
    fun `unknown components and unsafe actions are skipped`() {
        val nodes = home(
            """
            {"type":"hologram"},
            {"type":"native","id":"unpair"},
            {"type":"image","source":"http://example.com/a.png"},
            {"type":"button","text":"x","action":"run_code"},
            {"type":"button","text":"x","action":"open_url","url":"http://example.com"},
            {"type":"button","text":"x","action":"open_url","url":"intent://example"},
            {"type":"button","text":"x","action":"open_screen","screen":"missing"},
            {"type":"row","title":"x","action":"run_code"},
            {"type":"card","children":[{"type":"hologram"}]},
            {"type":"card","children":[{"type":"native","id":"send_card"}]},
            {"type":"button","text":"x","actions":[{"action":"close"},{"action":"run_code"}]},
            {"type":"button","text":"x","action":"set","key":"app.paired","value":"yes"}
            """
        )
        assertEquals(listOf("send_card", "clipboard_history"), nodes.nativeIds())
        assertEquals(2, nodes.size)
    }

    @Test
    fun `version limits are honoured`() {
        assertEquals(2, home("""{"type":"section","text":"x","minVersion":15}""").size)
        assertEquals(2, home("""{"type":"section","text":"x","maxVersion":13}""").size)
        assertEquals(3, home("""{"type":"section","text":"x","minVersion":14}""").size)
    }

    @Test
    fun `custom screens can be opened`() {
        val config = parser.parse(
            """
            {"schema":1,
             "home":[{"type":"banner","title":"New","action":"open_screen","screen":"news"}],
             "screens":{"news":{"title":"News","content":[{"type":"text","text":"Hi"}]}}}
            """
        )!!
        val banner = config.builtInScreens.getValue("home").first() as UiNode.Card
        assertEquals(UiClick(UiAction.OPEN_SCREEN, "news"), (banner.children.single() as UiNode.Row).click)
        assertEquals("News", config.customScreens.getValue("news").title)
    }

    @Test
    fun `theme values are read and limited`() {
        val theme = parser.parse(
            """{"schema":1,"theme":{"colors":{"primary":"#FF6A00","text":"red"},"corners":{"card":999}}}"""
        )!!.theme
        assertEquals(0xFFFF6A00.toInt(), theme.color("primary"))
        assertEquals(UiTheme.DEFAULT.color("text"), theme.color("text"))
        assertEquals(48, theme.cardCorner)
        assertEquals(0x80DC2626.toInt(), theme.resolve("#80DC2626"))
        assertEquals(theme.color("primary"), theme.resolve("primary"))
    }

    @Test
    fun `theme defaults match status colours`() {
        assertEquals(0xFF16A34A.toInt(), UiTheme.DEFAULT.color("success"))
        assertEquals(0xFFD97706.toInt(), UiTheme.DEFAULT.color("warning"))
    }

    @Test
    fun `home and settings tabs can't be hidden`() {
        val tabs = parser.parse(
            """{"schema":1,"tabs":{"home":{"hidden":true},"settings":{"hidden":true},"files":{"hidden":true}}}"""
        )!!.tabs
        assertEquals(setOf("files"), tabs.filterValues { it.hidden }.keys)
    }

    @Test
    fun `wording with wrong placeholders is refused`() {
        val strings = parser.parse(
            """
            {"schema":1,"strings":{
              "paired_device":"Linked to %1${'$'}s",
              "toast_snoozed":"Bye %2${'$'}s",
              "tile_dialog_sent":"100% sent to %1${'$'}s",
              "snooze_hours":{"one":"%1${'$'}s hr","other":"%1${'$'}d hrs"},
              "files_toast_sent":{"one":"Sent","other":"%1${'$'}d sent"},
              "toast_sent":"100% done",
              "perm_overlay_body":"Nothing to see",
              "nope":"x"}}
            """
        )!!.strings
        assertEquals(setOf("paired_device", "files_toast_sent", "toast_sent"), strings.keys)
    }

    @Test
    fun `conditions and placeholders follow values`() {
        val nodes = parser.parse(
            """
            {"schema":1,"state":{"car":"none"},"home":[
              {"type":"native","id":"send_card","showIf":{"car":"none"}},
              {"type":"card","children":[
                {"type":"text","text":"You like {{ car }}","hideIf":{"car":"none"}},
                {"type":"choice","key":"car","options":[{"label":"Lambo","value":"lambo"}]}]},
              {"type":"card","showIf":{"car":"bmw"},"children":[{"type":"text","text":"BMW"}]}]}
            """
        )!!.builtInScreens.getValue("home")
        fun shown(car: String) = UiResolver { if (it == "car") car else null }.resolve(nodes)

        val before = shown("none")
        assertEquals(listOf("send_card", "clipboard_history"), before.nativeIds())
        assertEquals(1, (before[1] as UiNode.Card).children.size)
        val after = shown("lambo")
        // Required blocks still appear when their condition doesn't match.
        assertEquals(listOf("clipboard_history", "send_card"), after.nativeIds().sorted())
        assertEquals("You like lambo", ((after.first() as UiNode.Card).children.first() as UiNode.Text).text)
        assertEquals(3, after.size)
    }

    @Test
    fun `every text in the app can be changed or is deliberately fixed`() {
        val xml = File("src/main/res/values/strings.xml").readText()
        val fixed = Regex(
            "perm_(overlay|notif|images|battery|internet)_(title|body)|title_why_permissions|" +
                "process_text_label|share_files_label|get_mac_url|notif_channel|notif_events_channel|" +
                "shot_channel|bubble_warning_\\w+|status_connected\\w*"
        )
        val texts = Regex("<(string|plurals) name=\"(\\w+)\"[^>]*>(.*?)</\\1>", RegexOption.DOT_MATCHES_ALL)
            .findAll(xml).associate { it.groupValues[2] to it.groupValues[3] }.filterKeys { !fixed.matches(it) }
        assertEquals(texts.keys, UiStrings.ALL.keys)
        texts.forEach { (name, text) ->
            assertEquals(name, UiStrings.args(text), UiStrings.ALL.getValue(name).args)
        }
        val inLayouts = File("src/main/res/layout").listFiles()!!.flatMap { file ->
            Regex("@string/(\\w+)").findAll(file.readText()).map { it.groupValues[1] }
        }.toSet()
        assertEquals(inLayouts, UiStrings.IN_LAYOUTS.toSet())
        val documented = Regex("(?m)^\\| `(\\w+)`").findAll(File("../REMOTE_TEXT.md").readText())
            .map { it.groupValues[1] }.toSet()
        assertEquals(UiStrings.ALL.keys, documented)
    }

    @Test
    fun `guide examples are valid`() {
        val guide = File("../REMOTE_UI.md").readText()
        val examples = Regex("```json\n(.*?)```", RegexOption.DOT_MATCHES_ALL).findAll(guide)
            .map { it.groupValues[1].trim() }.filter { it.startsWith("{") && "\"schema\"" in it }.toList()
        assertTrue(examples.size >= 3)
        examples.forEach { assertEquals(it, emptyList<String>(), problems(it)) }
        (UiAssets.ICONS.keys + UiAction.entries.map { it.key } + UiConfigParser.APP_KEYS + UiTheme.FONTS.keys)
            .forEach { assertTrue("$it is missing from the guide", "`$it`" in guide) }
    }

    @Test
    fun `checker explains mistakes`() {
        val found = problems(
            """
            {"schema":1,"hoem":[],
             "theme":{"colors":{"text":"#FFFFFF"}},
             "home":[{"type":"text","text":"Hi","colour":"#000000"},{"type":"row","title":"x","icon":"spaceship"}]}
            """
        ).joinToString("\n")
        listOf("hoem:", "home[0].colour:", "home[1].icon:", "hard to read", "\"send_card\" is required")
            .forEach { assertTrue("$it missing from:\n$found", it in found) }
    }

    /** Run by check-ui.sh, which passes the JSON to check and reads the report. */
    @Test
    fun checkFile() {
        val input = System.getenv("RAYCLIP_CHECK_UI") ?: return
        val found = problems(File(input).readText())
        File("$input.report").writeText(found.joinToString("\n") { it.removePrefix(": ") })
        assertNotNull(found)
    }
}
