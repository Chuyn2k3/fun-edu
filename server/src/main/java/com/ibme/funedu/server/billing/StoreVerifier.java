package com.ibme.funedu.server.billing;

import java.util.Optional;

/** Asks one store whether a purchase is real. */
public interface StoreVerifier {

    /**
     * The confirmed purchase, or empty when the store says it is not valid
     * (unknown, refunded, another app). Throws [StoreNotConfiguredException]
     * without credentials and [StoreUnavailableException] when the store
     * cannot be reached.
     */
    Optional<VerifiedPurchase> verify(PurchaseRequest req);
}
