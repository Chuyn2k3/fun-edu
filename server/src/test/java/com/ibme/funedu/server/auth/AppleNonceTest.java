package com.ibme.funedu.server.auth;

import static com.ibme.funedu.server.auth.TestIdTokens.*;
import static org.assertj.core.api.Assertions.assertThat;

import com.ibme.funedu.server.TestDatabase;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.client.TestRestTemplate;
import org.springframework.context.annotation.Import;
import org.springframework.core.ParameterizedTypeReference;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.test.context.ActiveProfiles;

/** Sign in with Apple must carry the nonce whose SHA-256 the id token holds. */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@ActiveProfiles("test")
@Import({TestDatabase.class, TestIdTokens.class})
class AppleNonceTest {

    static final ParameterizedTypeReference<Map<String, Object>> JSON = new ParameterizedTypeReference<>() {};

    @Autowired
    TestRestTemplate http;

    ResponseEntity<Map<String, Object>> signIn(String provider, String idToken, String nonce) {
        var body = new HashMap<String, String>();
        body.put("idToken", idToken);
        body.put("deviceId", UUID.randomUUID().toString());
        if (nonce != null) body.put("nonce", nonce);
        return http.exchange("/api/v1/auth/" + provider, HttpMethod.POST, new HttpEntity<>(body), JSON);
    }

    @Test
    void theRightNonceSignsIn() {
        var res = signIn("apple", appleToken(randomSubject(), "raw-nonce-1"), "raw-nonce-1");
        assertThat(res.getStatusCode()).isEqualTo(HttpStatus.OK);
    }

    @Test
    void anotherNonceIsRefused() {
        var res = signIn("apple", appleToken(randomSubject(), "raw-nonce-1"), "raw-nonce-2");
        assertThat(res.getStatusCode()).isEqualTo(HttpStatus.UNAUTHORIZED);
        assertThat(res.getBody()).containsKey("error");
    }

    @Test
    void noNonceInTheBodyIsRefused() {
        var res = signIn("apple", appleToken(randomSubject(), "raw-nonce-1"), null);
        assertThat(res.getStatusCode()).isEqualTo(HttpStatus.UNAUTHORIZED);
    }

    @Test
    void aTokenWithoutNonceIsRefused() {
        var res = signIn("apple", appleTokenWithoutNonce(randomSubject()), "raw-nonce-1");
        assertThat(res.getStatusCode()).isEqualTo(HttpStatus.UNAUTHORIZED);
    }

    @Test
    void googleNeedsNoNonce() {
        var res = signIn("google", googleToken(randomSubject()), null);
        assertThat(res.getStatusCode()).isEqualTo(HttpStatus.OK);
    }
}
