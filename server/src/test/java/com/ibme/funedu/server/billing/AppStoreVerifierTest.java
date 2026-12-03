package com.ibme.funedu.server.billing;

import static org.assertj.core.api.Assertions.assertThat;

import com.nimbusds.jose.JOSEObjectType;
import com.nimbusds.jose.JWSAlgorithm;
import com.nimbusds.jose.JWSHeader;
import com.nimbusds.jose.JWSObject;
import com.nimbusds.jose.Payload;
import com.nimbusds.jose.crypto.ECDSASigner;
import com.nimbusds.jose.util.Base64;
import java.math.BigInteger;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.cert.X509Certificate;
import java.security.interfaces.ECPrivateKey;
import java.security.spec.ECGenParameterSpec;
import java.time.Instant;
import java.util.Date;
import java.util.List;
import java.util.Map;
import org.bouncycastle.asn1.x500.X500Name;
import org.bouncycastle.asn1.x509.BasicConstraints;
import org.bouncycastle.asn1.x509.Extension;
import org.bouncycastle.cert.jcajce.JcaX509CertificateConverter;
import org.bouncycastle.cert.jcajce.JcaX509v3CertificateBuilder;
import org.bouncycastle.operator.jcajce.JcaContentSignerBuilder;
import org.junit.jupiter.api.Test;

/** Signed transactions are trusted only through a chain to the root. */
class AppStoreVerifierTest {

    record Signed(KeyPair key, X509Certificate cert) {}

    static KeyPair ec() throws Exception {
        var g = KeyPairGenerator.getInstance("EC");
        g.initialize(new ECGenParameterSpec("secp256r1"));
        return g.generateKeyPair();
    }

    static Signed cert(String name, KeyPair key, Signed issuer, boolean ca) throws Exception {
        var now = Instant.now();
        var issuerName = new X500Name("CN=" + (issuer == null ? name : issuer.cert().getSubjectX500Principal()
                .getName().replace("CN=", "")));
        var b = new JcaX509v3CertificateBuilder(issuerName, BigInteger.valueOf(now.toEpochMilli()),
                Date.from(now.minusSeconds(3600)), Date.from(now.plusSeconds(86400)),
                new X500Name("CN=" + name), key.getPublic());
        b.addExtension(Extension.basicConstraints, true, new BasicConstraints(ca));
        var signerKey = issuer == null ? key.getPrivate() : issuer.key().getPrivate();
        var signer = new JcaContentSignerBuilder("SHA256withECDSA").build(signerKey);
        return new Signed(key, new JcaX509CertificateConverter().getCertificate(b.build(signer)));
    }

    static final Signed ROOT;
    static final Signed LEAF;
    static final Signed OTHER_ROOT;
    static final Signed OTHER_LEAF;

    static {
        try {
            ROOT = cert("Test Root", ec(), null, true);
            var mid = cert("Test Intermediate", ec(), ROOT, true);
            LEAF = cert("Test Leaf", ec(), mid, false);
            INTERMEDIATE = mid;
            OTHER_ROOT = cert("Rogue Root", ec(), null, true);
            OTHER_LEAF = cert("Rogue Leaf", ec(), OTHER_ROOT, false);
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }

    static final Signed INTERMEDIATE;

    static String jws(Signed leaf, List<X509Certificate> chain, Map<String, Object> claims) throws Exception {
        var x5c = new java.util.ArrayList<Base64>();
        for (var c : chain) x5c.add(Base64.encode(c.getEncoded()));
        var header = new JWSHeader.Builder(JWSAlgorithm.ES256).type(JOSEObjectType.JWT).x509CertChain(x5c).build();
        var obj = new JWSObject(header, new Payload(claims));
        obj.sign(new ECDSASigner((ECPrivateKey) leaf.key().getPrivate()));
        return obj.serialize();
    }

    static Map<String, Object> claims(String bundle) {
        return Map.of(
                "bundleId", bundle,
                "productId", "funedu_unlock_lifetime",
                "transactionId", "2000000001",
                "originalTransactionId", "1000000001",
                "purchaseDate", 1_700_000_000_000L);
    }

    final AppStoreVerifier verifier = new AppStoreVerifier(
            new BillingProperties.AppStore(null, null, null, "com.ibme.funedu", "sandbox", null),
            List.of(ROOT.cert()));

    @Test
    void aTransactionSignedThroughTheRootIsTrusted() throws Exception {
        var t = verifier.parseSignedTransaction(
                jws(LEAF, List.of(LEAF.cert(), INTERMEDIATE.cert(), ROOT.cert()), claims("com.ibme.funedu")));
        assertThat(t).isPresent();
        assertThat(t.get().purchaseKey()).isEqualTo("1000000001");
        assertThat(t.get().transactionId()).isEqualTo("2000000001");
        assertThat(t.get().productId()).isEqualTo("funedu_unlock_lifetime");
    }

    @Test
    void anotherAppsTransactionIsNot() throws Exception {
        assertThat(verifier.parseSignedTransaction(
                jws(LEAF, List.of(LEAF.cert(), INTERMEDIATE.cert(), ROOT.cert()), claims("com.other.app"))))
                .isEmpty();
    }

    @Test
    void aRefundedTransactionIsNot() throws Exception {
        var c = new java.util.HashMap<>(claims("com.ibme.funedu"));
        c.put("revocationDate", 1_700_000_100_000L);
        assertThat(verifier.parseSignedTransaction(
                jws(LEAF, List.of(LEAF.cert(), INTERMEDIATE.cert(), ROOT.cert()), c))).isEmpty();
    }

    @Test
    void aChainToAnotherRootIsNot() throws Exception {
        assertThat(verifier.parseSignedTransaction(
                jws(OTHER_LEAF, List.of(OTHER_LEAF.cert(), OTHER_ROOT.cert()), claims("com.ibme.funedu"))))
                .isEmpty();
    }

    @Test
    void aSignatureByAnotherKeyIsNot() throws Exception {
        assertThat(verifier.parseSignedTransaction(
                jws(OTHER_LEAF, List.of(LEAF.cert(), INTERMEDIATE.cert(), ROOT.cert()), claims("com.ibme.funedu"))))
                .isEmpty();
    }

    @Test
    void garbageIsNot() {
        assertThat(verifier.parseSignedTransaction("not.a.jws")).isEmpty();
    }

    @Test
    void theBundledAppleRootLoads() {
        assertThat(AppStoreVerifier.appleRoots()).hasSize(1);
        assertThat(AppStoreVerifier.appleRoots().get(0).getSubjectX500Principal().getName())
                .contains("Apple Root CA - G3");
    }

    @Test
    void notConfiguredWithoutAKey() {
        assertThat(verifier.configured()).isFalse();
    }

    /** The App Store Server API answering [status] for every transaction. */
    static AppStoreVerifier againstServer(int status) throws Exception {
        var server = com.sun.net.httpserver.HttpServer.create(new java.net.InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/inApps", ex -> {
            byte[] b = "{}".getBytes(java.nio.charset.StandardCharsets.UTF_8);
            ex.sendResponseHeaders(status, b.length);
            ex.getResponseBody().write(b);
            ex.close();
        });
        server.start();
        String pem = "-----BEGIN PRIVATE KEY-----\n"
                + java.util.Base64.getEncoder().encodeToString(ec().getPrivate().getEncoded())
                + "\n-----END PRIVATE KEY-----";
        return new AppStoreVerifier(new BillingProperties.AppStore("issuer", "KEY1", pem, "com.ibme.funedu", "sandbox",
                "http://127.0.0.1:" + server.getAddress().getPort()), List.of(ROOT.cert()));
    }

    static PurchaseRequest req() {
        return new PurchaseRequest("ios", "funedu_unlock_lifetime", "2000000001", null, null);
    }

    @Test
    void appleRefusingOurKeyOrLimitingUsIsNotAnInvalidPurchase() throws Exception {
        for (int status : new int[] {401, 403, 429, 500, 503}) {
            var v = againstServer(status);
            org.assertj.core.api.Assertions.assertThatThrownBy(() -> v.verify(req()))
                    .as("status " + status)
                    .isInstanceOf(StoreUnavailableException.class);
        }
    }

    @Test
    void anUnknownTransactionIsInvalid() throws Exception {
        for (int status : new int[] {400, 404}) {
            assertThat(againstServer(status).verify(req())).as("status " + status).isEmpty();
        }
    }
}
