package com.ibme.funedu.server.auth;

import com.ibme.funedu.server.billing.PurchaseService;
import java.util.List;

import com.ibme.funedu.server.sync.AccountSummary;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1")
public class AuthController {

    /**
     * [authorizationCode]: Apple only, optional (lets deletion revoke Apple's token).
     * [nonce]: Apple only, required — the raw nonce whose SHA-256 the id token holds.
     */
    public record SignInRequest(
            @NotBlank @Size(max = 8192) String idToken,
            @Size(max = 2048) String authorizationCode,
            @Size(max = 128) String nonce,
            @NotNull UUID deviceId) {}

    public record SignInResponse(
            String accessToken,
            String refreshToken,
            long expiresIn,
            UUID familyId,
            AuthService.Device device,
            AccountSummary.Result account) {}

    public record RefreshRequest(@NotBlank @Size(max = 256) String refreshToken) {}

    public record MeResponse(UUID familyId, String provider, String email, List<String> entitlements) {}

    private final AuthService auth;
    private final AccountSummary accountSummary;
    private final PurchaseService purchases;

    public AuthController(AuthService auth, AccountSummary accountSummary, PurchaseService purchases) {
        this.auth = auth;
        this.accountSummary = accountSummary;
        this.purchases = purchases;
    }

    @PostMapping("/auth/{provider}")
    public ResponseEntity<?> signIn(@PathVariable String provider, @Valid @RequestBody SignInRequest req) {
        if (!auth.supports(provider)) {
            return ResponseEntity.status(HttpStatus.NOT_FOUND).body(Map.of("error", "not_found"));
        }
        AuthService.Session session = auth.signIn(provider, req.idToken(), req.authorizationCode(), req.nonce(), req.deviceId());
        AccountSummary.Result account = accountSummary.of(session.familyId());
        return ResponseEntity.ok(new SignInResponse(
                session.accessToken(), session.refreshToken(), session.expiresIn(),
                session.familyId(), session.device(), account));
    }

    @PostMapping("/auth/refresh")
    public AuthService.Session refresh(@Valid @RequestBody RefreshRequest req) {
        return auth.refresh(req.refreshToken());
    }

    @PostMapping("/auth/logout")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void logout(@Valid @RequestBody RefreshRequest req) {
        auth.logout(req.refreshToken());
    }

    @GetMapping("/me")
    public MeResponse me(@AuthenticationPrincipal Jwt token) {
        AuthService.Parent p = auth.currentParent(token);
        return new MeResponse(p.familyId(), p.provider(), p.email(), purchases.entitlements(p.familyId()));
    }

    /** Required by both stores: parents can delete their account from the app. */
    @DeleteMapping("/account")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteAccount(@AuthenticationPrincipal Jwt token) {
        auth.deleteAccount(auth.currentParent(token));
    }
}
