package io.rayclip.android.util

import java.security.MessageDigest

object RayClipHash {
    fun sha256(text: String): String = try {
        MessageDigest.getInstance("SHA-256")
            .digest(text.toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it) }
    } catch (e: Exception) {
        text.hashCode().toString()
    }
}
