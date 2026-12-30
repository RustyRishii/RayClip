package com.rayclip.app.remoteui

import android.content.Context
import android.util.Log
import com.google.firebase.remoteconfig.ConfigUpdate
import com.google.firebase.remoteconfig.ConfigUpdateListener
import com.google.firebase.remoteconfig.ConfigUpdateListenerRegistration
import com.google.firebase.remoteconfig.FirebaseRemoteConfig
import com.google.firebase.remoteconfig.FirebaseRemoteConfigException
import com.google.firebase.remoteconfig.FirebaseRemoteConfigSettings
import com.rayclip.app.BuildConfig

/**
 * Delivers the app's layout: the last valid JSON published to Firebase Remote Config under [KEY],
 * or the bundled assets/default_ui.json for anything that hasn't been published.
 */
object RemoteUi {
    const val KEY = "home_settings_ui"
    private const val TAG = "RemoteUi"
    private const val PREFS = "rayclip_remote_ui"
    private const val DEFAULT_ASSET = "default_ui.json"

    private lateinit var appContext: Context
    private val prefs by lazy { appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE) }
    private val observers = mutableSetOf<() -> Unit>()
    private val listeners = mutableSetOf<() -> Unit>()
    private var registration: ConfigUpdateListenerRegistration? = null

    private val builtIn: UiConfig by lazy {
        val raw = appContext.assets.open(DEFAULT_ASSET).bufferedReader().use { it.readText() }
        checkNotNull(parse(raw)) { "$DEFAULT_ASSET is invalid" }
    }

    // Read from worker threads too, for the wording of messages.
    @Volatile
    private var loaded: UiConfig? = null

    @Volatile
    private var texts: Pair<UiConfig, Map<Int, UiString>>? = null

    val current: UiConfig
        get() = loaded ?: (prefs.getString(KEY, null)?.let(::parse) ?: builtIn).also { loaded = it }

    val hasTexts: Boolean get() = current.strings.isNotEmpty()

    /** Published wording for a string resource, if any. */
    fun text(id: Int): UiString? {
        val config = current
        if (config.strings.isEmpty()) return null
        val byId = texts?.takeIf { it.first === config }
            ?: (config to config.strings.mapKeys { UiStrings.ALL.getValue(it.key).id }).also { texts = it }
        return byId.second[id]
    }

    private fun parse(raw: String): UiConfig? = UiConfigParser(BuildConfig.VERSION_CODE).parse(raw)

    private val remoteConfig: FirebaseRemoteConfig? by lazy {
        runCatching {
            FirebaseRemoteConfig.getInstance().apply {
                setConfigSettingsAsync(
                    FirebaseRemoteConfigSettings.Builder()
                        .setMinimumFetchIntervalInSeconds(if (BuildConfig.DEBUG) 0 else 3600)
                        .build()
                )
            }
        }.onFailure { Log.w(TAG, "Remote Config unavailable", it) }.getOrNull()
    }

    fun init(context: Context) {
        appContext = context.applicationContext
    }

    fun screen(name: String): List<UiNode> =
        current.builtInScreens[name] ?: builtIn.builtInScreens[name].orEmpty()

    fun customScreen(id: String): UiScreen? = current.customScreens[id]

    fun tab(name: String): UiTab {
        val remote = current.tabs[name]
        val default = builtIn.tabs[name]
        return UiTab(remote?.label ?: default?.label, remote?.icon ?: default?.icon, remote?.hidden == true)
    }

    fun onboarding(): UiOnboarding {
        val default = checkNotNull(builtIn.onboarding)
        val remote = current.onboarding ?: return default
        return UiOnboarding(
            remote.skip ?: default.skip,
            remote.next ?: default.next,
            remote.start ?: default.start,
            remote.pages,
        )
    }

    /** Fetch now and keep listening for publishes while any screen is visible. Call from onStart. */
    fun start(listener: () -> Unit) {
        val first = listeners.isEmpty()
        listeners += listener
        if (first) connect()
    }

    fun stop(listener: () -> Unit) {
        listeners -= listener
        if (listeners.isNotEmpty()) return
        registration?.remove()
        registration = null
    }

    /** Hear about changes without connecting, for background services. */
    fun observe(observer: () -> Unit) {
        observers += observer
    }

    fun stopObserving(observer: () -> Unit) {
        observers -= observer
    }

    private fun connect() {
        val config = remoteConfig ?: return
        config.fetchAndActivate().addOnCompleteListener { task ->
            if (task.isSuccessful) readPublished(config) else Log.w(TAG, "Fetch failed", task.exception)
        }
        registration = config.addOnConfigUpdateListener(object : ConfigUpdateListener {
            override fun onUpdate(configUpdate: ConfigUpdate) {
                config.activate().addOnCompleteListener { task ->
                    if (task.isSuccessful) readPublished(config)
                }
            }

            override fun onError(error: FirebaseRemoteConfigException) {
                Log.w(TAG, "Live updates unavailable", error)
            }
        })
    }

    private fun readPublished(config: FirebaseRemoteConfig) {
        val value = config.getValue(KEY)
        val raw = if (value.source == FirebaseRemoteConfig.VALUE_SOURCE_REMOTE) value.asString() else ""
        val next = if (raw.isBlank()) {
            // Parameter deleted or never published: go back to the built-in layout.
            prefs.edit().remove(KEY).apply()
            builtIn
        } else {
            val parsed = parse(raw)
            if (parsed == null) {
                Log.w(TAG, "Ignoring invalid $KEY; keeping the last good layout")
                return
            }
            prefs.edit().putString(KEY, raw).apply()
            parsed
        }
        if (next == current) return
        loaded = next
        (listeners + observers).forEach { it() }
    }
}
