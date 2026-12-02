package com.ibme.funedu.server.billing;

/** The store's credentials are not set on this server. */
public class StoreNotConfiguredException extends RuntimeException {
    public StoreNotConfiguredException() {
        super("store not configured");
    }
}
