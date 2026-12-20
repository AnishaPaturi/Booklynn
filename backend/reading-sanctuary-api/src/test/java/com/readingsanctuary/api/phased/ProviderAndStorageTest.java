package com.readingsanctuary.api.phased;

import static org.junit.jupiter.api.Assertions.*;

import java.sql.SQLException;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.ObjectMapper;
import com.readingsanctuary.api.config.GlobalUploadExceptionHandler;

class ProviderAndStorageTest {
    @Test
    void acceptsFencedAndPlainJsonWithoutInventingEdits() {
        var service = new AiProviderService(new ObjectMapper());
        String edit = "{\"targetTierIndex\":1}";
        assertEquals(service.parseStructuredReply(edit),
                service.parseStructuredReply("```json\n" + edit + "\n```"));
        assertThrows(RuntimeException.class, () -> service.parseStructuredReply("No response"));
        assertThrows(RuntimeException.class, () -> service.parseStructuredReply("null"));
    }

    @Test
    void reportsCapacityWithoutLeakingDatabaseDetails() throws Exception {
        var handler = new GlobalUploadExceptionHandler();
        var error = new SQLException("batch failed");
        error.setNextException(new SQLException("could not extend file because project size limit (1024 MB) has been exceeded"));
        var response = handler.databaseCapacity(error);
        assertEquals(507, response.getStatusCode().value());
        assertFalse(response.getBody().toString().contains("1024"));
        assertThrows(SQLException.class, () -> handler.databaseCapacity(new SQLException("other")));
    }
}
