-- In-app purchases verified with the App Store / Google Play. One purchase
-- unlocks one family: purchase_key is the iOS originalTransactionId or the
-- Android purchaseToken. revoked_at is kept for refund handling later.
CREATE TABLE purchases (
    id              BIGSERIAL PRIMARY KEY,
    family_id       UUID NOT NULL REFERENCES families (id) ON DELETE CASCADE,
    platform        TEXT NOT NULL CHECK (platform IN ('ios', 'android')),
    product_id      TEXT NOT NULL,
    purchase_key    TEXT NOT NULL UNIQUE,
    transaction_id  TEXT NOT NULL,
    purchased_at    TIMESTAMPTZ NOT NULL,
    verified_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    revoked_at      TIMESTAMPTZ
);

CREATE INDEX purchases_family_idx ON purchases (family_id);
