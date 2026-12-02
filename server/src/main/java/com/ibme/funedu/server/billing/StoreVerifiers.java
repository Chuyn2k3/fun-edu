package com.ibme.funedu.server.billing;

import java.util.Map;

/** The verifier for each platform ("ios", "android"). */
public class StoreVerifiers {

    private final Map<String, StoreVerifier> byPlatform;

    public StoreVerifiers(Map<String, StoreVerifier> byPlatform) {
        this.byPlatform = Map.copyOf(byPlatform);
    }

    public StoreVerifier forPlatform(String platform) {
        return byPlatform.get(platform);
    }
}
