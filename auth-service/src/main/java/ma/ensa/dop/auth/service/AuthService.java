package ma.ensa.dop.auth.service;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;
import java.util.Optional;
import ma.ensa.dop.auth.Role;
import ma.ensa.dop.auth.dto.LoginRequest;
import ma.ensa.dop.auth.dto.RegisterRequest;
import ma.ensa.dop.auth.dto.UserResponse;
import ma.ensa.dop.auth.entity.User;
import ma.ensa.dop.auth.exception.EmailAlreadyUsedException;
import ma.ensa.dop.auth.exception.InvalidCredentialsException;
import ma.ensa.dop.auth.repository.UserRepository;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AuthService {
    /** Logger dedie : le SIEM filtre sur logger="SECURITY" et sur le marqueur SECURITY_EVENT. */
    private static final Logger SECURITY = LoggerFactory.getLogger("SECURITY");

    private final UserRepository users;
    private final PasswordEncoder encoder;

    public AuthService(UserRepository users, PasswordEncoder encoder) {
        this.users = users; this.encoder = encoder;
    }

    @Transactional
    public UserResponse register(RegisterRequest req) {
        String email = req.email().trim().toLowerCase();
        if (users.existsByEmail(email)) {
            SECURITY.warn("SECURITY_EVENT type=REGISTER_REJECTED reason=EMAIL_EXISTS subject={}", fingerprint(email));
            throw new EmailAlreadyUsedException();
        }
        User saved = users.save(new User(email, encoder.encode(req.password()), Role.DECLARANT));
        SECURITY.info("SECURITY_EVENT type=REGISTER subject={} role={}", fingerprint(email), Role.DECLARANT);
        return UserResponse.from(saved);
    }

    @Transactional(readOnly = true)
    public UserResponse login(LoginRequest req) {
        String email = req.email().trim().toLowerCase();
        Optional<User> found = users.findByEmail(email)
            .filter(u -> encoder.matches(req.password(), u.getPasswordHash()));
        if (found.isEmpty()) {
            SECURITY.warn("SECURITY_EVENT type=LOGIN_FAILURE subject={}", fingerprint(email));
            throw new InvalidCredentialsException();
        }
        SECURITY.info("SECURITY_EVENT type=LOGIN_SUCCESS subject={}", fingerprint(email));
        return UserResponse.from(found.get());
    }

    /**
     * Pseudonymisation : on ne journalise jamais l'email en clair (donnee personnelle, loi 09-08),
     * seulement une empreinte SHA-256 tronquee. Elle permet quand meme de correler les evenements
     * d'un meme compte (credential stuffing) sans exposer l'identite dans les logs.
     * Ne contient que [0-9a-f] : pas de risque d'injection de log (CWE-117).
     */
    static String fingerprint(String email) {
        try {
            byte[] h = MessageDigest.getInstance("SHA-256").digest(email.getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(h, 0, 6);
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }
}
