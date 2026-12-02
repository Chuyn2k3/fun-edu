package com.ibme.funedu.server.billing;

import java.sql.Timestamp;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;

/** Records verified purchases per family and answers what a family has unlocked. */
@Service
public class PurchaseService {

    public static final String LIFETIME_PRODUCT = "funedu_unlock_lifetime";
    public static final String LIFETIME = "lifetime";

    public enum Outcome { OK, INVALID, IN_USE, NOT_CONFIGURED, UNAVAILABLE }

    private final StoreVerifiers verifiers;
    private final JdbcTemplate jdbc;

    public PurchaseService(StoreVerifiers verifiers, JdbcTemplate jdbc) {
        this.verifiers = verifiers;
        this.jdbc = jdbc;
    }

    public Outcome record(UUID familyId, PurchaseRequest req) {
        if (!LIFETIME_PRODUCT.equals(req.productId())) return Outcome.INVALID;
        StoreVerifier verifier = verifiers.forPlatform(req.platform());
        if (verifier == null) return Outcome.INVALID;
        Optional<VerifiedPurchase> verified;
        try {
            verified = verifier.verify(req);
        } catch (StoreNotConfiguredException e) {
            return Outcome.NOT_CONFIGURED;
        } catch (StoreUnavailableException e) {
            return Outcome.UNAVAILABLE;
        }
        if (verified.isEmpty() || !LIFETIME_PRODUCT.equals(verified.get().productId())) return Outcome.INVALID;
        VerifiedPurchase v = verified.get();
        jdbc.update("""
                INSERT INTO purchases (family_id, platform, product_id, purchase_key, transaction_id, purchased_at)
                VALUES (?, ?, ?, ?, ?, ?)
                ON CONFLICT (purchase_key) DO NOTHING
                """, familyId, req.platform(), v.productId(), v.purchaseKey(), v.transactionId(),
                Timestamp.from(v.purchasedAt()));
        UUID owner = jdbc.queryForObject(
                "SELECT family_id FROM purchases WHERE purchase_key = ?", UUID.class, v.purchaseKey());
        return familyId.equals(owner) ? Outcome.OK : Outcome.IN_USE;
    }

    public List<String> entitlements(UUID familyId) {
        Boolean has = jdbc.queryForObject(
                "SELECT EXISTS (SELECT 1 FROM purchases WHERE family_id = ? AND revoked_at IS NULL)",
                Boolean.class, familyId);
        return Boolean.TRUE.equals(has) ? List.of(LIFETIME) : List.of();
    }
}
