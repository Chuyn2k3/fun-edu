package com.ibme.funedu.server.billing;

import java.time.Instant;

/** A purchase the store confirmed; [purchaseKey] is unique per purchase. */
public record VerifiedPurchase(String purchaseKey, String transactionId, String productId, Instant purchasedAt) {}
