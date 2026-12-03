package com.ibme.funedu.server.billing;

import com.fasterxml.jackson.databind.JsonNode;
import com.nimbusds.jose.JOSEException;
import com.nimbusds.jose.JOSEObjectType;
import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.JWSObject;
import com.nimbusds.jose.crypto.ECDSASigner;
import com.nimbusds.jose.crypto.ECDSAVerifier;
import com.nimbusds.jose.util.Base64;
import com.nimbusds.jwt.JWTClaimsSet;
import com.nimbusds.jwt.SignedJWT;
import java.io.ByteArrayInputStream;
import java.io.InputStream;
import java.security.KeyFactory;
import java.security.cert.CertPathValidator;
import java.security.cert.CertificateFactory;
import java.security.cert.PKIXParameters;
import java.security.cert.TrustAnchor;
import java.security.cert.X509Certificate;
import java.security.interfaces.ECPrivateKey;
import java.security.interfaces.ECPublicKey;
import java.security.spec.PKCS8EncodedKeySpec;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Date;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.web.client.HttpClientErrorException;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

/**
 * App Store purchases: asks the App Store Server API for the transaction and
 * trusts its signed transaction only through a certificate chain that ends
 * at Apple Root CA - G3 (bundled), with a valid ES256 signature, our bundle
 * id and no revocation (refund).
 */
public class AppStoreVerifier implements StoreVerifier {

    private static final Logger log = LoggerFactory.getLogger(AppStoreVerifier.class);

    private final BillingProperties.AppStore props;
    private final List<X509Certificate> roots;
    private final RestClient http;

    public AppStoreVerifier(BillingProperties.AppStore props, List<X509Certificate> roots) {
        this.props = props;
        this.roots = List.copyOf(roots);
        var factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(10_000);
        factory.setReadTimeout(15_000);
        this.http = RestClient.builder().requestFactory(factory).build();
    }

    /** Apple Root CA - G3, bundled in the server. */
    public static List<X509Certificate> appleRoots() {
        try (InputStream in = AppStoreVerifier.class.getResourceAsStream("/billing/apple-root-ca-g3.cer")) {
            if (in == null) throw new IllegalStateException("apple-root-ca-g3.cer missing");
            return List.of((X509Certificate) CertificateFactory.getInstance("X.509").generateCertificate(in));
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }

    public boolean configured() {
        return props.configured();
    }

    @Override
    public Optional<VerifiedPurchase> verify(PurchaseRequest req) {
        if (!props.configured()) throw new StoreNotConfiguredException();
        JsonNode res;
        try {
            res = http.get()
                    .uri(props.baseUrl() + "/inApps/v1/transactions/{id}", req.transactionId())
                    .header("Authorization", "Bearer " + apiToken(Instant.now()))
                    .retrieve()
                    .body(JsonNode.class);
        } catch (HttpClientErrorException e) {
            if (!StoreErrors.meansInvalid(e.getStatusCode().value())) {
                // Our key refused (401/403) or rate limited (429): not the
                // purchase's fault; the app keeps it and sends it again.
                log.warn("App Store Server API answered {}", e.getStatusCode().value());
                throw new StoreUnavailableException(e);
            }
            return Optional.empty();
        } catch (RestClientException e) {
            throw new StoreUnavailableException(e);
        }
        String signed = res == null ? null : res.path("signedTransactionInfo").asText(null);
        return signed == null ? Optional.empty() : parseSignedTransaction(signed);
    }

    /** The App Store Server API's bearer token: ES256, our In-App Purchase key. */
    String apiToken(Instant now) {
        try {
            String b64 = props.privateKey().replaceAll("-----[A-Z ]+-----", "").replaceAll("\\s", "");
            var key = (ECPrivateKey) KeyFactory.getInstance("EC")
                    .generatePrivate(new PKCS8EncodedKeySpec(java.util.Base64.getDecoder().decode(b64)));
            var claims = new JWTClaimsSet.Builder()
                    .issuer(props.issuerId())
                    .audience("appstoreconnect-v1")
                    .issueTime(Date.from(now))
                    .expirationTime(Date.from(now.plusSeconds(600)))
                    .claim("bid", props.bundleId())
                    .build();
            var jwt = new SignedJWT(new JWSHeader.Builder(JWSAlgorithm.ES256)
                    .keyID(props.keyId()).type(JOSEObjectType.JWT).build(), claims);
            jwt.sign(new ECDSASigner(key));
            return jwt.serialize();
        } catch (Exception e) {
            throw new IllegalStateException("APPSTORE_PRIVATE_KEY is not a PKCS#8 EC key", e);
        }
    }

    /** The purchase in an App Store signed transaction, or empty when it is not to be trusted. */
    public Optional<VerifiedPurchase> parseSignedTransaction(String jws) {
        try {
            JWSObject obj = JWSObject.parse(jws);
            if (!JWSAlgorithm.ES256.equals(obj.getHeader().getAlgorithm())) return Optional.empty();
            List<Base64> x5c = obj.getHeader().getX509CertChain();
            if (x5c == null || x5c.isEmpty()) return Optional.empty();
            var cf = CertificateFactory.getInstance("X.509");
            var chain = new ArrayList<X509Certificate>();
            for (Base64 b : x5c) {
                chain.add((X509Certificate) cf.generateCertificate(new ByteArrayInputStream(b.decode())));
            }
            // The root itself is the trust anchor, not part of the path.
            var path = new ArrayList<>(chain);
            while (path.size() > 1 && roots.contains(path.get(path.size() - 1))) path.remove(path.size() - 1);
            var anchors = new HashSet<TrustAnchor>();
            for (var r : roots) anchors.add(new TrustAnchor(r, null));
            var params = new PKIXParameters(anchors);
            params.setRevocationEnabled(false);
            CertPathValidator.getInstance("PKIX").validate(cf.generateCertPath(path), params);
            if (!obj.verify(new ECDSAVerifier((ECPublicKey) chain.get(0).getPublicKey()))) {
                return Optional.empty();
            }
            Map<String, Object> p = obj.getPayload().toJSONObject();
            if (!props.bundleId().equals(p.get("bundleId")) || p.get("revocationDate") != null) {
                return Optional.empty();
            }
            Object original = p.get("originalTransactionId");
            Object transaction = p.get("transactionId");
            Object product = p.get("productId");
            Object date = p.get("purchaseDate");
            if (original == null || transaction == null || product == null) return Optional.empty();
            return Optional.of(new VerifiedPurchase(
                    String.valueOf(original), String.valueOf(transaction), String.valueOf(product),
                    date instanceof Number n ? Instant.ofEpochMilli(n.longValue()) : Instant.now()));
        } catch (java.text.ParseException | JOSEException | java.security.GeneralSecurityException
                | ClassCastException | IllegalArgumentException e) {
            return Optional.empty();
        }
    }
}
