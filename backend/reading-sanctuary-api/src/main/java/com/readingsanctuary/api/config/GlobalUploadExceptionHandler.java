package com.readingsanctuary.api.config;

import java.util.Map;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.multipart.MaxUploadSizeExceededException;

@RestControllerAdvice
public class GlobalUploadExceptionHandler {

    @ExceptionHandler(java.sql.SQLException.class)
    public ResponseEntity<Map<String, Object>> databaseCapacity(java.sql.SQLException ex)
            throws java.sql.SQLException {
        for (java.sql.SQLException failure = ex; failure != null; failure = failure.getNextException()) {
            String message = failure.getMessage();
            if ("53100".equals(failure.getSQLState()) ||
                    (message != null && message.contains("project size limit") && message.contains("exceeded"))) {
                return ResponseEntity.status(HttpStatus.INSUFFICIENT_STORAGE).body(Map.of(
                    "status", 507,
                    "error", "Storage full",
                    "message", "Booklynn cloud storage is full. Keep your original file and retry when capacity is available."
                ));
            }
        }
        throw ex;
    }

    @ExceptionHandler(MaxUploadSizeExceededException.class)
    public ResponseEntity<Map<String, Object>> handleMaxUploadSizeExceeded(MaxUploadSizeExceededException ex) {
        return ResponseEntity.status(HttpStatus.PAYLOAD_TOO_LARGE).body(Map.of(
            "status", 413,
            "error", "Payload Too Large",
            "message", "The uploaded file exceeds the maximum allowed size (2048 MB)."
        ));
    }
}
