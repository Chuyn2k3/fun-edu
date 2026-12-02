package com.ibme.funedu.server.billing;

import static com.ibme.funedu.server.auth.TestIdTokens.googleToken;
import static com.ibme.funedu.server.auth.TestIdTokens.randomSubject;
import static org.assertj.core.api.Assertions.assertThat;

import com.ibme.funedu.server.TestDatabase;
import com.ibme.funedu.server.auth.TestIdTokens;
import java.time.Instant;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.boot.test.web.client.TestRestTemplate;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.context.annotation.Primary;
import org.springframework.core.ParameterizedTypeReference;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@ActiveProfiles("test")
@Import({TestDatabase.class, TestIdTokens.class, PurchaseFlowTest.Fakes.class})
class PurchaseFlowTest {

    static final ParameterizedTypeReference<Map<String, Object>> JSON = new ParameterizedTypeReference<>() {};

    /** A store that accepts purchase keys starting with "ok-", or says it is not configured. */
    static class FakeStore implements StoreVerifier {
        boolean configured = true;

        @Override
        public Optional<VerifiedPurchase> verify(PurchaseRequest req) {
            if (!configured) throw new StoreNotConfiguredException();
            String key = "ios".equals(req.platform()) ? req.originalTransactionId() : req.purchaseToken();
            if (key == null || !key.startsWith("ok-")) return Optional.empty();
            return Optional.of(new VerifiedPurchase(key, req.transactionId(), req.productId(), Instant.now()));
        }
    }

    @TestConfiguration
    static class Fakes {
        @Bean
        FakeStore fakeStore() {
            return new FakeStore();
        }

        @Bean
        @Primary
        StoreVerifiers testStoreVerifiers(FakeStore fake) {
            return new StoreVerifiers(Map.of("ios", fake, "android", fake));
        }
    }

    @Autowired
    TestRestTemplate http;

    @Autowired
    JdbcTemplate jdbc;

    @Autowired
    FakeStore store;

    @BeforeEach
    void reset() {
        store.configured = true;
    }

    String signIn() {
        var body = Map.of("idToken", googleToken(randomSubject()), "deviceId", UUID.randomUUID().toString());
        var res = http.exchange("/api/v1/auth/google", HttpMethod.POST, new HttpEntity<>(body), JSON);
        return (String) res.getBody().get("accessToken");
    }

    ResponseEntity<Map<String, Object>> post(String access, Map<String, String> body) {
        var h = new HttpHeaders();
        if (access != null) h.setBearerAuth(access);
        return http.exchange("/api/v1/purchases", HttpMethod.POST, new HttpEntity<>(body, h), JSON);
    }

    Map<String, String> ios(String original) {
        var m = new HashMap<String, String>();
        m.put("platform", "ios");
        m.put("productId", "funedu_unlock_lifetime");
        m.put("transactionId", "t-" + UUID.randomUUID());
        m.put("originalTransactionId", original);
        return m;
    }

    @SuppressWarnings("unchecked")
    List<String> entitlements(String access) {
        var h = new HttpHeaders();
        h.setBearerAuth(access);
        var me = http.exchange("/api/v1/me", HttpMethod.GET, new HttpEntity<>(h), JSON).getBody();
        return (List<String>) me.get("entitlements");
    }

    @Test
    void aValidPurchaseUnlocksTheFamily() {
        String access = signIn();
        assertThat(entitlements(access)).isEmpty();
        var res = post(access, ios("ok-" + UUID.randomUUID()));
        assertThat(res.getStatusCode()).isEqualTo(HttpStatus.OK);
        assertThat(res.getBody().get("entitlements")).isEqualTo(List.of("lifetime"));
        assertThat(entitlements(access)).containsExactly("lifetime");
    }

    @Test
    void anAndroidPurchaseIsKeyedByItsToken() {
        String access = signIn();
        var body = new HashMap<String, String>();
        body.put("platform", "android");
        body.put("productId", "funedu_unlock_lifetime");
        body.put("transactionId", "GPA.1");
        body.put("purchaseToken", "ok-token-" + UUID.randomUUID());
        assertThat(post(access, body).getStatusCode()).isEqualTo(HttpStatus.OK);
    }

    @Test
    void anotherProductIsRefused() {
        String access = signIn();
        var body = ios("ok-" + UUID.randomUUID());
        body.put("productId", "something_else");
        var res = post(access, body);
        assertThat(res.getStatusCode()).isEqualTo(HttpStatus.UNPROCESSABLE_ENTITY);
        assertThat(res.getBody().get("error")).isEqualTo("invalid_purchase");
    }

    @Test
    void aPurchaseTheStoreRejectsIsRefused() {
        var res = post(signIn(), ios("bad-" + UUID.randomUUID()));
        assertThat(res.getStatusCode()).isEqualTo(HttpStatus.UNPROCESSABLE_ENTITY);
    }

    @Test
    void anUnconfiguredStoreAnswers503() {
        store.configured = false;
        var res = post(signIn(), ios("ok-" + UUID.randomUUID()));
        assertThat(res.getStatusCode()).isEqualTo(HttpStatus.SERVICE_UNAVAILABLE);
        assertThat(res.getBody().get("error")).isEqualTo("store_not_configured");
    }

    @Test
    void onePurchaseUnlocksOneFamilyOnly() {
        String key = "ok-" + UUID.randomUUID();
        String first = signIn();
        assertThat(post(first, ios(key)).getStatusCode()).isEqualTo(HttpStatus.OK);
        assertThat(post(first, ios(key)).getStatusCode()).isEqualTo(HttpStatus.OK);
        var other = post(signIn(), ios(key));
        assertThat(other.getStatusCode()).isEqualTo(HttpStatus.CONFLICT);
        assertThat(other.getBody().get("error")).isEqualTo("purchase_in_use");
    }

    @Test
    void deletingTheAccountDeletesItsPurchases() {
        String key = "ok-" + UUID.randomUUID();
        String access = signIn();
        post(access, ios(key));
        var h = new HttpHeaders();
        h.setBearerAuth(access);
        http.exchange("/api/v1/account", HttpMethod.DELETE, new HttpEntity<>(h), String.class);
        Integer rows = jdbc.queryForObject(
                "SELECT count(*) FROM purchases WHERE purchase_key = ?", Integer.class, key);
        assertThat(rows).isZero();
    }

    @Test
    void signedOutIsRefused() {
        assertThat(post(null, ios("ok-x")).getStatusCode()).isEqualTo(HttpStatus.UNAUTHORIZED);
    }
}
