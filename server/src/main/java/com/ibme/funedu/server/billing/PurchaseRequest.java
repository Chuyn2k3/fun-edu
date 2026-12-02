package com.ibme.funedu.server.billing;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;

/**
 * A purchase the app reports. iOS: [originalTransactionId] identifies it
 * (StoreKit gives each restore a new [transactionId]); Android: [purchaseToken].
 */
public record PurchaseRequest(
        @NotBlank @Pattern(regexp = "ios|android") String platform,
        @NotBlank @Size(max = 100) String productId,
        @NotBlank @Size(max = 200) String transactionId,
        @Size(max = 200) String originalTransactionId,
        @Size(max = 4096) String purchaseToken) {}
