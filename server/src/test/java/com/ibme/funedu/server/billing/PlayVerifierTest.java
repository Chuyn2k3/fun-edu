package com.ibme.funedu.server.billing;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.sun.net.httpserver.HttpServer;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.security.KeyPairGenerator;
import java.util.Base64;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** Google Play purchases are checked with the Developer API as the service account. */
class PlayVerifierTest {

    HttpServer server;
    final AtomicReference<String> purchaseJson = new AtomicReference<>();
    final java.util.concurrent.atomic.AtomicInteger purchaseStatus = new java.util.concurrent.atomic.AtomicInteger(0);
    final AtomicReference<String> seenAuth = new AtomicReference<>();
    final AtomicReference<String> seenPath = new AtomicReference<>();
    String base;
    String serviceAccount;

    @BeforeEach
    void start() throws Exception {
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/token", ex -> {
            byte[] b = "{\"access_token\":\"tok-1\",\"expires_in\":3600}".getBytes(StandardCharsets.UTF_8);
            ex.getResponseHeaders().add("Content-Type", "application/json");
            ex.sendResponseHeaders(200, b.length);
            ex.getResponseBody().write(b);
            ex.close();
        });
        server.createContext("/androidpublisher", ex -> {
            seenAuth.set(ex.getRequestHeaders().getFirst("Authorization"));
            seenPath.set(ex.getRequestURI().getPath());
            String body = purchaseJson.get();
            byte[] b = (body == null ? "{\"error\":{}}" : body).getBytes(StandardCharsets.UTF_8);
            ex.getResponseHeaders().add("Content-Type", "application/json");
            int status = purchaseStatus.get() != 0 ? purchaseStatus.get() : (body == null ? 410 : 200);
            ex.sendResponseHeaders(status, b.length);
            ex.getResponseBody().write(b);
            ex.close();
        });
        server.start();
        base = "http://127.0.0.1:" + server.getAddress().getPort();
        var g = KeyPairGenerator.getInstance("RSA");
        g.initialize(2048);
        String pem = "-----BEGIN PRIVATE KEY-----\\n"
                + Base64.getEncoder().encodeToString(g.generateKeyPair().getPrivate().getEncoded())
                + "\\n-----END PRIVATE KEY-----\\n";
        serviceAccount = "{\"client_email\":\"sa@test.iam.gserviceaccount.com\",\"private_key\":\"" + pem
                + "\",\"token_uri\":\"" + base + "/token\"}";
    }

    @AfterEach
    void stop() {
        server.stop(0);
    }

    PlayVerifier verifier() {
        return new PlayVerifier(new BillingProperties.Play(serviceAccount, "com.ibme.funedu", base));
    }

    PurchaseRequest req(String token) {
        return new PurchaseRequest("android", "funedu_unlock_lifetime", "GPA.1", null, token);
    }

    @Test
    void aPurchasedProductIsValid() {
        purchaseJson.set("{\"purchaseState\":0,\"orderId\":\"GPA.1\",\"purchaseTimeMillis\":\"1700000000000\"}");
        var v = verifier().verify(req("tok-abc"));
        assertThat(v).isPresent();
        assertThat(v.get().purchaseKey()).isEqualTo("tok-abc");
        assertThat(seenAuth.get()).isEqualTo("Bearer tok-1");
        assertThat(seenPath.get()).isEqualTo(
                "/androidpublisher/v3/applications/com.ibme.funedu/purchases/products/funedu_unlock_lifetime/tokens/tok-abc");
    }

    @Test
    void aCancelledPurchaseIsNot() {
        purchaseJson.set("{\"purchaseState\":1,\"orderId\":\"GPA.1\"}");
        assertThat(verifier().verify(req("tok-abc"))).isEmpty();
    }

    @Test
    void anUnknownTokenIsNot() {
        purchaseJson.set(null);
        assertThat(verifier().verify(req("tok-missing"))).isEmpty();
    }

    @Test
    void withoutAServiceAccountItIsNotConfigured() {
        var v = new PlayVerifier(new BillingProperties.Play(null, "com.ibme.funedu", base));
        assertThatThrownBy(() -> v.verify(req("tok"))).isInstanceOf(StoreNotConfiguredException.class);
    }

    @Test
    void googleRefusingOurAccountOrLimitingUsIsNotAnInvalidPurchase() {
        for (int status : new int[] {401, 403, 429, 500, 503}) {
            purchaseStatus.set(status);
            assertThatThrownBy(() -> verifier().verify(req("tok-abc")))
                    .as("status " + status)
                    .isInstanceOf(StoreUnavailableException.class);
        }
    }

    @Test
    void anUnknownOrBadTokenIsInvalid() {
        for (int status : new int[] {400, 404, 410}) {
            purchaseStatus.set(status);
            assertThat(verifier().verify(req("tok-abc"))).as("status " + status).isEmpty();
        }
    }
}
