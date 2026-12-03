package com.ibme.funedu.server.billing;

/** How a store's HTTP 4xx answer about a purchase is read. */
final class StoreErrors {

    private StoreErrors() {}

    /**
     * True only when the store says the purchase itself is wrong (bad request,
     * unknown, gone). 401/403/429 are about us (key, grant, rate) and must not
     * make the app drop a real purchase.
     */
    static boolean meansInvalid(int status) {
        return status == 400 || status == 404 || status == 410;
    }
}
