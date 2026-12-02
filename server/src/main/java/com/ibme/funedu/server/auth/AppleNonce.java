package com.ibme.funedu.server.auth;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;

/**
 * Sign in with Apple replay guard: the app sends Apple SHA-256(raw nonce) as
 * lowercase hex, Apple puts it in the id token's "nonce" claim, and the app
 * sends the raw nonce to us. A stolen id token alone cannot sign in.
 */
public final class AppleNonce {

    private AppleNonce() {}

    public static String sha256Hex(String raw) {
        try {
            byte[] d = MessageDigest.getInstance("SHA-256").digest(raw.getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(d);
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }

    /** True when [claim] (from the id token) is SHA-256 of [raw] (from the app). */
    public static boolean matches(String claim, String raw) {
        if (claim == null || raw == null || raw.isBlank()) return false;
        return MessageDigest.isEqual(
                claim.getBytes(StandardCharsets.UTF_8),
                sha256Hex(raw).getBytes(StandardCharsets.UTF_8));
    }
}
