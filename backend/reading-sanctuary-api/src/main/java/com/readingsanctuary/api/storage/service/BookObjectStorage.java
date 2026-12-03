package com.readingsanctuary.api.storage.service;

import java.io.IOException;
import java.io.InputStream;
import java.net.URI;
import java.nio.file.Path;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.core.io.AbstractResource;
import org.springframework.core.io.Resource;
import org.springframework.stereotype.Component;

import jakarta.annotation.PreDestroy;
import software.amazon.awssdk.auth.credentials.AwsBasicCredentials;
import software.amazon.awssdk.auth.credentials.StaticCredentialsProvider;
import software.amazon.awssdk.core.exception.SdkException;
import software.amazon.awssdk.core.sync.RequestBody;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.model.S3Exception;

@Component
@ConditionalOnProperty(name = "app.book-objects.enabled", havingValue = "true")
public class BookObjectStorage {
    private final S3Client client;
    private final String bucket;

    public BookObjectStorage(
            @Value("${app.book-objects.endpoint}") URI endpoint,
            @Value("${app.book-objects.region}") String region,
            @Value("${app.book-objects.bucket}") String bucket,
            @Value("${app.book-objects.access-key}") String accessKey,
            @Value("${app.book-objects.secret-key}") String secretKey) {
        if (!"https".equals(endpoint.getScheme()) || bucket.isBlank()
                || accessKey.isBlank() || secretKey.isBlank()) {
            throw new IllegalArgumentException("Private book storage requires an HTTPS endpoint and bucket credentials");
        }
        this.bucket = bucket;
        client = S3Client.builder()
                .region(Region.of(region))
                .endpointOverride(endpoint)
                .forcePathStyle(true)
                .credentialsProvider(StaticCredentialsProvider.create(
                        AwsBasicCredentials.create(accessKey, secretKey)))
                .build();
    }

    public void put(String key, Path path) throws IOException {
        put(key, RequestBody.fromFile(path));
    }

    public void put(String key, byte[] bytes) throws IOException {
        put(key, RequestBody.fromBytes(bytes));
    }

    private void put(String key, RequestBody body) throws IOException {
        try {
            client.putObject(request -> request.bucket(bucket).key(key), body);
        } catch (SdkException ex) {
            throw new IOException("Could not store the book object", ex);
        }
    }

    public void move(String source, String target) throws IOException {
        try {
            client.copyObject(request -> request.sourceBucket(bucket).sourceKey(source)
                    .destinationBucket(bucket).destinationKey(target));
        } catch (SdkException ex) {
            throw new IOException("Could not finalize the book object", ex);
        }
        try {
            delete(source);
        } catch (IOException ex) {
            try {
                delete(target);
            } catch (IOException cleanupError) {
                ex.addSuppressed(cleanupError);
            }
            throw ex;
        }
    }

    public Resource find(String key) throws IOException {
        final long length;
        try {
            length = client.headObject(request -> request.bucket(bucket).key(key)).contentLength();
        } catch (S3Exception ex) {
            if (ex.statusCode() == 404) return null;
            throw new IOException("Could not locate the book object", ex);
        } catch (SdkException ex) {
            throw new IOException("Could not locate the book object", ex);
        }
        return new AbstractResource() {
            @Override
            public String getDescription() { return "Stored book object"; }

            @Override
            public String getFilename() { return key.substring(key.lastIndexOf('/') + 1); }

            @Override
            public boolean exists() { return true; }

            @Override
            public long contentLength() { return length; }

            @Override
            public InputStream getInputStream() throws IOException {
                try {
                    return client.getObject(request -> request.bucket(bucket).key(key));
                } catch (SdkException ex) {
                    throw new IOException("Could not read the book object", ex);
                }
            }
        };
    }

    public void delete(String key) throws IOException {
        try {
            client.deleteObject(request -> request.bucket(bucket).key(key));
        } catch (SdkException ex) {
            throw new IOException("Could not delete the book object", ex);
        }
    }

    @PreDestroy
    void close() {
        client.close();
    }
}
