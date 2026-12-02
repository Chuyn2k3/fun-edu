package com.ibme.funedu.server.billing;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Store credentials for checking in-app purchases. All from the environment;
 * without them that store's purchases answer "store_not_configured".
 */
@ConfigurationProperties("funedu.billing")
public record BillingProperties(AppStore appstore, Play play) {

    public BillingProperties {
        if (appstore == null) appstore = new AppStore(null, null, null, null, null, null);
        if (play == null) play = new Play(null, null, null);
    }

    /**
     * App Store Server API key (App Store Connect > Users and Access >
     * Integrations > In-App Purchase): issuer id, key id, .p8 contents.
     */
    public record AppStore(
            String issuerId,
            String keyId,
            String privateKey,
            String bundleId,
            /** "sandbox" or "production" (default). */
            String environment,
            /** Override for tests. */
            String apiBase) {

        public boolean configured() {
            return notBlank(issuerId) && notBlank(keyId) && notBlank(privateKey) && notBlank(bundleId);
        }

        public String baseUrl() {
            if (notBlank(apiBase)) return apiBase;
            return "sandbox".equalsIgnoreCase(environment)
                    ? "https://api.storekit-sandbox.itunes.apple.com"
                    : "https://api.storekit.itunes.apple.com";
        }
    }

    /** Google Play Developer API: a service account's JSON key and the app's package. */
    public record Play(String serviceAccountJson, String packageName, String apiBase) {

        public boolean configured() {
            return notBlank(serviceAccountJson) && notBlank(packageName);
        }

        public String baseUrl() {
            return notBlank(apiBase) ? apiBase : "https://androidpublisher.googleapis.com";
        }
    }

    static boolean notBlank(String s) {
        return s != null && !s.isBlank();
    }
}
