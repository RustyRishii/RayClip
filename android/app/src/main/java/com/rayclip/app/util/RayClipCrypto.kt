package com.rayclip.app.util

import android.util.Base64
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.Mac
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

/**
 * AES-256-GCM clip encryption. Wire format and key encoding are pinned by
 * PROTOCOL.md so this interoperates byte-for-byte with the Mac app.
 *
 * blob = base64( nonce(12) ‖ ciphertext ‖ tag(16) )
 *
 * Android's Cipher returns ciphertext‖tag from doFinal, so we prepend the
 * 12-byte nonce ourselves to match Apple CryptoKit's `combined` layout.
 */
object RayClipCrypto {
    private const val NONCE_LEN = 12
    private const val TAG_BITS = 128
    private val rng = SecureRandom()

    fun encrypt(text: String, keyBase64url: String): String? =
        encryptBytes(text.toByteArray(Charsets.UTF_8), keyBase64url)

    fun decrypt(blobBase64: String, keyBase64url: String): String? =
        decryptBytes(blobBase64, keyBase64url)?.let { String(it, Charsets.UTF_8) }

    /** Encrypt arbitrary bytes (e.g. a screenshot) into the same nonce‖ct‖tag base64 blob. */
    fun encryptBytes(plaintext: ByteArray, keyBase64url: String): String? {
        val combined = encryptCombinedBytes(plaintext, 0, plaintext.size, keyBase64url) ?: return null
        return Base64.encodeToString(combined, Base64.NO_WRAP)
    }

    fun encryptCombinedBytes(
        plaintext: ByteArray,
        offset: Int,
        length: Int,
        keyBase64url: String,
    ): ByteArray? {
        val key = base64urlDecode(keyBase64url) ?: return null
        if (key.size != 32) return null
        return try {
            val nonce = ByteArray(NONCE_LEN).also { rng.nextBytes(it) }
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"), GCMParameterSpec(TAG_BITS, nonce))
            val ctTag = cipher.doFinal(plaintext, offset, length)
            nonce + ctTag
        } catch (e: Exception) {
            null
        }
    }

    fun decryptBytes(blobBase64: String, keyBase64url: String): ByteArray? {
        val combined = try {
            Base64.decode(blobBase64, Base64.DEFAULT)
        } catch (e: Exception) {
            return null
        }
        return decryptCombinedBytes(combined, keyBase64url)
    }

    fun decryptCombinedBytes(combined: ByteArray, keyBase64url: String): ByteArray? {
        val key = base64urlDecode(keyBase64url) ?: return null
        if (key.size != 32) return null
        return try {
            if (combined.size < NONCE_LEN + 16) return null
            val nonce = combined.copyOfRange(0, NONCE_LEN)
            val ctTag = combined.copyOfRange(NONCE_LEN, combined.size)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(key, "AES"), GCMParameterSpec(TAG_BITS, nonce))
            cipher.doFinal(ctTag)
        } catch (e: Exception) {
            null
        }
    }

    fun fileTransferAuth(
        roomId: String,
        sourceDeviceId: String,
        sourceDeviceName: String,
        fileCount: Int,
        totalBytes: Long,
        keyBase64url: String,
    ): String? {
        val key = base64urlDecode(keyBase64url) ?: return null
        if (key.size != 32) return null
        return try {
            val payload = listOf(
                "rayclip-file-v1",
                roomId,
                sourceDeviceId,
                sourceDeviceName,
                fileCount.toString(),
                totalBytes.toString(),
            ).joinToString(separator = "\u0000").toByteArray(Charsets.UTF_8)
            val mac = Mac.getInstance("HmacSHA256")
            mac.init(SecretKeySpec(key, "HmacSHA256"))
            Base64.encodeToString(mac.doFinal(payload), Base64.NO_WRAP)
        } catch (e: Exception) {
            null
        }
    }

    private fun base64urlDecode(s: String): ByteArray? = try {
        Base64.decode(s, Base64.URL_SAFE or Base64.NO_WRAP or Base64.NO_PADDING)
    } catch (e: Exception) {
        null
    }
}
