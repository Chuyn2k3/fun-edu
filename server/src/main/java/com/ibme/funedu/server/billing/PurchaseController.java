package com.ibme.funedu.server.billing;

import com.ibme.funedu.server.auth.AuthService;
import jakarta.validation.Valid;
import java.util.Map;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1")
public class PurchaseController {

    private final AuthService auth;
    private final PurchaseService purchases;

    public PurchaseController(AuthService auth, PurchaseService purchases) {
        this.auth = auth;
        this.purchases = purchases;
    }

    /** The app reports a store purchase; once verified it unlocks the whole family. */
    @PostMapping("/purchases")
    public ResponseEntity<Map<String, Object>> record(
            @AuthenticationPrincipal Jwt token, @Valid @RequestBody PurchaseRequest req) {
        var family = auth.currentParent(token).familyId();
        return switch (purchases.record(family, req)) {
            case OK -> ResponseEntity.ok(Map.of("entitlements", purchases.entitlements(family)));
            case INVALID -> ResponseEntity.unprocessableEntity().body(Map.of("error", "invalid_purchase"));
            case IN_USE -> ResponseEntity.status(409).body(Map.of("error", "purchase_in_use"));
            case NOT_CONFIGURED -> ResponseEntity.status(503).body(Map.of("error", "store_not_configured"));
            case UNAVAILABLE -> ResponseEntity.status(503).body(Map.of("error", "store_unavailable"));
        };
    }
}
