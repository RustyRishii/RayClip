package com.rayclip.app.settings

import android.content.Context
import android.content.SharedPreferences
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey

/** The credentials that identify and secure a paired room. */
data class Pairing(
    val roomId: String,
    val roomKey: String,        // base64url AES-256 key, shared with the peer
    val roomToken: String,
    val peerDeviceName: String,
)

/**
 * Stores the pairing secret in EncryptedSharedPreferences. If the Android
 * Keystore is unavailable/corrupt on a device, falls back to private prefs so
 * the app never crashes (re-pairing recreates the data either way).
 */
object PairStore {
    private const val FILE = "rayclip_secure"
    private const val K_ROOM_ID = "room_id"
    private const val K_ROOM_KEY = "room_key"
    private const val K_ROOM_TOKEN = "room_token"
    private const val K_PEER_NAME = "peer_name"

    // Building EncryptedSharedPreferences hits the Keystore (~90 ms on a Pixel 9a),
    // and PairStore is read on hot paths like the Quick Settings tap — so build once.
    @Volatile private var cached: SharedPreferences? = null

    private fun prefs(context: Context): SharedPreferences {
        cached?.let { return it }
        return synchronized(this) {
            cached ?: createPrefs(context.applicationContext).also { cached = it }
        }
    }

    private fun createPrefs(app: Context): SharedPreferences {
        return try {
            val masterKey = MasterKey.Builder(app)
                .setKeyScheme(MasterKey.KeyScheme.AES256_GCM)
                .build()
            EncryptedSharedPreferences.create(
                app,
                FILE,
                masterKey,
                EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
                EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
            )
        } catch (e: Exception) {
            app.getSharedPreferences(FILE + "_plain", Context.MODE_PRIVATE)
        }
    }

    fun load(context: Context): Pairing? {
        val p = prefs(context)
        val roomId = p.getString(K_ROOM_ID, "").orEmpty()
        val roomKey = p.getString(K_ROOM_KEY, "").orEmpty()
        val roomToken = p.getString(K_ROOM_TOKEN, "").orEmpty()
        if (roomId.isEmpty() || roomKey.isEmpty() || roomToken.isEmpty()) return null
        return Pairing(roomId, roomKey, roomToken, p.getString(K_PEER_NAME, "").orEmpty())
    }

    fun save(context: Context, pairing: Pairing) {
        prefs(context).edit()
            .putString(K_ROOM_ID, pairing.roomId)
            .putString(K_ROOM_KEY, pairing.roomKey)
            .putString(K_ROOM_TOKEN, pairing.roomToken)
            .putString(K_PEER_NAME, pairing.peerDeviceName)
            .apply()
    }

    fun updatePeerDeviceName(context: Context, name: String) {
        val clean = name.trim().take(20)
        if (clean.isEmpty()) return
        val existing = load(context) ?: return
        if (existing.peerDeviceName == clean) return
        save(context, existing.copy(peerDeviceName = clean))
    }

    fun clear(context: Context) {
        prefs(context).edit().clear().apply()
    }

    fun isPaired(context: Context): Boolean = load(context) != null
}
