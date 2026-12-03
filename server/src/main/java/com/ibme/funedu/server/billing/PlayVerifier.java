package com.ibme.funedu.server.billing;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.crypto.RSASSASigner;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;
import java.security.KeyFactory;
import java.security.interfaces.RSAPrivateKey;
import java.security.spec.PKCS8EncodedKeySpec;
import java.time.Instant;
import java.util.Base64;
import java.util.Date;
import java.util.Optional;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.web.client.HttpClientErrorException;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

/**
 * Google Play purchases: signs in as the service account (JWT bearer grant)
 * and reads the purchase with the Play Developer API; valid when its
 * purchaseState is 0 (purchased).
 */
public class PlayVerifier implements StoreVerifier {

    private static final String SCOPE = "https://www.googleapis.com/auth/androidpublisher";

    private final BillingProperties.Play props;
    private final RestClient http;
    private final ObjectMapper json = new ObjectMapper();

    public PlayVerifier(BillingProperties.Play props) {
        this.props = props;
        var factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(10_000);
        factory.setReadTimeout(15_000);
        this.http = RestClient.builder().requestFactory(factory).build();
    }

    @Override
    public Optional<VerifiedPurchase> verify(PurchaseRequest req) {
        if (!props.configured()) throw new StoreNotConfiguredException();
        if (req.purchaseToken() == null || req.purchaseToken().isBlank()) return Optional.empty();
        String access = accessToken();
        JsonNode p;
        try {
            p = http.get()
                    .uri(props.baseUrl() + "/androidpublisher/v3/applications/{pkg}/purchases/products/{product}"
                            + "/tokens/{token}", props.packageName(), req.productId(), req.purchaseToken())
                    .header("Authorization", "Bearer " + access)
                    .retrieve()
                    .body(JsonNode.class);
        } catch (HttpClientErrorException e) {
            if (!StoreErrors.meansInvalid(e.getStatusCode().value())) {
                // Service account not granted (401/403) or rate limited (429).
                throw new StoreUnavailableException(e);
            }
            return Optional.empty();
        } catch (RestClientException e) {
            throw new StoreUnavailableException(e);
        }
        if (p == null || p.path("purchaseState").asInt(-1) != 0) return Optional.empty();
        long millis = p.path("purchaseTimeMillis").asLong(0);
        return Optional.of(new VerifiedPurchase(
                req.purchaseToken(),
                p.path("orderId").asText(req.transactionId()),
                req.productId(),
                millis > 0 ? Instant.ofEpochMilli(millis) : Instant.now()));
    }

    private String accessToken() {
        String assertion;
        String tokenUri;
        try {
            JsonNode sa = json.readTree(props.serviceAccountJson());
            tokenUri = sa.path("token_uri").asText("https://oauth2.googleapis.com/token");
            String b64 = sa.path("private_key").asText().replaceAll("-----[A-Z ]+-----", "").replaceAll("\\s", "");
            var key = (RSAPrivateKey) KeyFactory.getInstance("RSA")
                    .generatePrivate(new PKCS8EncodedKeySpec(Base64.getDecoder().decode(b64)));
            Instant now = Instant.now();
            var claims = new JWTClaimsSet.Builder()
                    .issuer(sa.path("client_email").asText())
                    .audience(tokenUri)
                    .claim("scope", SCOPE)
                    .issueTime(Date.from(now))
                    .expirationTime(Date.from(now.plusSeconds(3600)))
                    .build();
            var jwt = new SignedJWT(new JWSHeader.Builder(JWSAlgorithm.RS256).build(), claims);
            jwt.sign(new RSASSASigner(key));
            assertion = jwt.serialize();
        } catch (Exception e) {
            throw new IllegalStateException("GOOGLE_PLAY_SERVICE_ACCOUNT_JSON is not a service account key", e);
        }
        var form = new LinkedMultiValueMap<String, String>();
        form.add("grant_type", "urn:ietf:params:oauth:grant-type:jwt-bearer");
        form.add("assertion", assertion);
        try {
            JsonNode res = http.post().uri(tokenUri)
                    .contentType(MediaType.APPLICATION_FORM_URLENCODED)
                    .body(form)
                    .retrieve()
                    .body(JsonNode.class);
            String token = res == null ? null : res.path("access_token").asText(null);
            if (token == null) throw new StoreUnavailableException(null);
            return token;
        } catch (RestClientException e) {
            throw new StoreUnavailableException(e);
        }
    }
}
