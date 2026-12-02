package com.ibme.funedu.server.billing;

/** The store did not answer (network, 5xx): the app retries later. */
public class StoreUnavailableException extends RuntimeException {
    public StoreUnavailableException(Throwable cause) {
        super("store unavailable", cause);
    }
}
