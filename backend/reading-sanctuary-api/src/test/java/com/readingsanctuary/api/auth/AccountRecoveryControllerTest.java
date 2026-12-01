package com.readingsanctuary.api.auth;

import static org.junit.jupiter.api.Assertions.*;
import static org.mockito.Mockito.*;

import com.readingsanctuary.api.user.entity.User;
import com.readingsanctuary.api.user.repository.UserRepository;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.web.server.ResponseStatusException;

class AccountRecoveryControllerTest {
    @Test
    void requiresCurrentPasswordAndReplacesItWithOneTimeCode() {
        var users = mock(UserRepository.class);
        var passwords = new BCryptPasswordEncoder(4);
        var controller = new AccountRecoveryController(users, passwords);
        var id = UUID.randomUUID();
        var user = spy(new User("reader@example.test", passwords.encode("current-password")));
        var jwt = Jwt.withTokenValue("session").header("alg", "HS256").subject(id.toString()).build();
        when(users.lockBookImports(id)).thenReturn(Optional.of(user));
        assertThrows(ResponseStatusException.class,
                () -> controller.create(jwt, new AccountRecoveryController.CreateCode("wrong")));
        var response = controller.create(jwt, new AccountRecoveryController.CreateCode("current-password"));
        var code = response.getBody().get("code");
        var stored = ArgumentCaptor.forClass(String.class);
        verify(user).setRecoveryCodeHash(stored.capture());
        assertEquals(43, code.length());
        assertNotEquals(code, stored.getValue());
        when(users.lockRecoveryCode(stored.getValue()))
                .thenReturn(Optional.of(user), Optional.empty());

        var result = controller.recover(new AccountRecoveryController.Recover(code, "new-password"));
        assertEquals(200, result.getStatusCode().value());
        assertEquals("reader@example.test", result.getBody().get("email"));
        verify(user).setRecoveryCodeHash(null);
        assertTrue(passwords.matches("new-password", user.getPasswordHash()));
        assertFalse(passwords.matches("current-password", user.getPasswordHash()));
        assertThrows(ResponseStatusException.class,
                () -> controller.recover(new AccountRecoveryController.Recover(code, "another-password")));
    }
}

