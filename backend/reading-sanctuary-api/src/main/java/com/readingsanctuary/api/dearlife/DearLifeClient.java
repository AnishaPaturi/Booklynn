package com.readingsanctuary.api.dearlife;

import java.net.URI;
import java.net.http.*;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.time.*;
import java.util.*;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.ObjectMapper;

@Component
class DearLifeClient {
    static final class Failure extends RuntimeException {
        final int status;
        Failure(int status) { super("Dear Life HTTP " + status); this.status=status; }
    }
    private final String base, key, secret;
    private final ObjectMapper json;
    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5))
        .followRedirects(HttpClient.Redirect.NEVER).build();

    DearLifeClient(@Value("${DEAR_LIFE_BASE_URL:}") String base,
                   @Value("${DEAR_LIFE_KEY_ID:}") String key,
                   @Value("${DEAR_LIFE_SIGNING_KEY:}") String secret, ObjectMapper json) {
        this.base=base; this.key=key; this.secret=secret; this.json=json;
    }

    boolean enabled() {
        return base.matches("https://[a-zA-Z0-9.-]+/functions/v1/booklynn/v1")
            && key.matches("[A-Za-z0-9_-]{1,64}") && secret.length()>=32 && !secret.startsWith("REPLACE_");
    }

    static String digest(byte[] bytes) {
        try { return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(bytes)); }
        catch (Exception ex) { throw new IllegalStateException(ex); }
    }

    static String signature(String secret, String path, String ts, String nonce, byte[] body) throws Exception {
        String input=String.join("\n","POST",path,ts,nonce,digest(body));
        Mac mac=Mac.getInstance("HmacSHA256");
        mac.init(new SecretKeySpec(secret.getBytes(StandardCharsets.UTF_8),"HmacSHA256"));
        return HexFormat.of().formatHex(mac.doFinal(input.getBytes(StandardCharsets.UTF_8)));
    }

    JsonNode post(String action, Object data) {
        if(!enabled()) throw new Failure(503);
        try {
            URI uri=URI.create(base+"/"+action);
            String ts=Long.toString(Instant.now().getEpochSecond()),nonce=UUID.randomUUID().toString();
            byte[] body=json.writeValueAsBytes(data);
            var request=HttpRequest.newBuilder(uri).timeout(Duration.ofSeconds(15))
                .header("Content-Type","application/json").header("X-BL-Key",key)
                .header("X-BL-Timestamp",ts).header("X-BL-Nonce",nonce)
                .header("X-BL-Signature",signature(secret,uri.getRawPath(),ts,nonce,body))
                .POST(HttpRequest.BodyPublishers.ofByteArray(body)).build();
            var response=http.send(request,HttpResponse.BodyHandlers.ofByteArray());
            if(response.statusCode()!=200) throw new Failure(response.statusCode());
            JsonNode result=json.readTree(response.body());
            if(result==null || !result.isObject() || result.has("error")) throw new Failure(503);
            return result;
        } catch(Failure e) { throw e; }
        catch(InterruptedException e) { Thread.currentThread().interrupt();throw new Failure(503); }
        catch(Exception e) { throw new Failure(503); }
    }
}
