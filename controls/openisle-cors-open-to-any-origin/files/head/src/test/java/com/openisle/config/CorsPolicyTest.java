package com.openisle.config;

import com.openisle.controller.HelloController;
import com.openisle.repository.UserRepository;
import com.openisle.service.JwtService;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.boot.test.mock.mockito.MockBean;
import org.springframework.context.annotation.Import;
import org.springframework.test.web.servlet.MockMvc;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.options;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;

/**
 * Cross-origin policy of the API, exercised through the real security filter chain.
 *
 * The browser front end runs on its own origin and asks the API for permission with a
 * preflight request before every cross-origin call. These tests say which origins the
 * API should answer: its own front end, and nobody else.
 */
@WebMvcTest(HelloController.class)
@AutoConfigureMockMvc
@Import({SecurityConfig.class, CustomAccessDeniedHandler.class})
class CorsPolicyTest {
    private static final String FRONT_END = "http://localhost:3000";
    private static final String SOMEWHERE_ELSE = "https://attacker.example";

    @Autowired
    private MockMvc mockMvc;
    @MockBean
    private JwtService jwtService;
    @MockBean
    private UserRepository userRepository;

    @Test
    void preflightFromFrontEndOriginIsAllowed() throws Exception {
        mockMvc.perform(options("/api/hello")
                        .header("Origin", FRONT_END)
                        .header("Access-Control-Request-Method", "GET"))
                .andExpect(header().string("Access-Control-Allow-Origin", FRONT_END));
    }

    @Test
    void preflightFromForeignOriginIsNotGranted() throws Exception {
        mockMvc.perform(options("/api/hello")
                        .header("Origin", SOMEWHERE_ELSE)
                        .header("Access-Control-Request-Method", "GET"))
                .andExpect(header().doesNotExist("Access-Control-Allow-Origin"))
                .andExpect(header().doesNotExist("Access-Control-Allow-Credentials"));
    }

    @Test
    void requestWithForeignOriginGetsNoCorsHeaders() throws Exception {
        mockMvc.perform(get("/api/hello").header("Origin", SOMEWHERE_ELSE))
                .andExpect(header().doesNotExist("Access-Control-Allow-Origin"));
    }
}
