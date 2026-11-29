package com.expertapp.backend.service;

import jakarta.annotation.PostConstruct;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;
import software.amazon.awssdk.auth.credentials.AwsBasicCredentials;
import software.amazon.awssdk.auth.credentials.StaticCredentialsProvider;
import software.amazon.awssdk.core.ResponseBytes;
import software.amazon.awssdk.core.sync.RequestBody;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.S3Configuration;
import software.amazon.awssdk.services.s3.model.GetObjectRequest;
import software.amazon.awssdk.services.s3.model.GetObjectResponse;
import software.amazon.awssdk.services.s3.model.PutObjectRequest;

import java.io.IOException;
import java.net.URI;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.nio.file.StandardCopyOption;
import java.util.UUID;

@Service
public class StorageService {

    private static final Logger log = LoggerFactory.getLogger(StorageService.class);

    @Value("${app.r2.endpoint:https://d2c2263d8d77ae4a510578a7ded17099.r2.cloudflarestorage.com}")
    private String r2Endpoint;

    @Value("${app.r2.bucket-name:toxicfrnd}")
    private String bucketName;

    @Value("${app.r2.access-key:}")
    private String accessKey;

    @Value("${app.r2.secret-key:}")
    private String secretKey;

    @Value("${app.r2.public-url:}")
    private String publicUrl;

    private S3Client s3Client;
    private final Path localUploadDir = Paths.get("uploads");

    @PostConstruct
    public void init() {
        try {
            Files.createDirectories(localUploadDir);
        } catch (IOException e) {
            log.error("Failed to create upload directory", e);
        }

        if (accessKey != null && !accessKey.isBlank() && secretKey != null && !secretKey.isBlank()) {
            try {
                this.s3Client = S3Client.builder()
                        .endpointOverride(URI.create(r2Endpoint))
                        .region(Region.of("auto"))
                        .credentialsProvider(StaticCredentialsProvider.create(
                                AwsBasicCredentials.create(accessKey.trim(), secretKey.trim())
                        ))
                        .serviceConfiguration(S3Configuration.builder()
                                .pathStyleAccessEnabled(true)
                                .chunkedEncodingEnabled(false)
                                .build())
                        .build();
                log.info("Cloudflare R2 S3Client initialized for bucket: {}", bucketName);
            } catch (Exception e) {
                log.error("Failed to initialize Cloudflare R2 S3Client", e);
            }
        } else {
            log.warn("Cloudflare R2 credentials not configured; using local filesystem fallback.");
        }
    }

    public String uploadFile(MultipartFile file, String folder) throws IOException {
        String original = file.getOriginalFilename() != null ? file.getOriginalFilename() : "image.jpg";
        String ext = "";
        int dotIdx = original.lastIndexOf('.');
        if (dotIdx >= 0 && dotIdx < original.length() - 1) {
            ext = original.substring(dotIdx).toLowerCase();
        } else {
            ext = ".jpg";
        }
        String cleanFolder = folder.replaceAll("^/+|/+$", "");
        String filename = UUID.randomUUID() + ext;
        String key = cleanFolder + "/" + filename;

        if (s3Client == null) {
            Path folderPath = localUploadDir.resolve(cleanFolder);
            Files.createDirectories(folderPath);
            Path targetPath = folderPath.resolve(filename);
            Files.copy(file.getInputStream(), targetPath, StandardCopyOption.REPLACE_EXISTING);
            return "/api/v1/storage/r2/" + key;
        }

        String contentType = file.getContentType();
        if (contentType == null || contentType.isBlank()) {
            contentType = ext.equals(".png") ? "image/png" : "image/jpeg";
        }

        PutObjectRequest putReq = PutObjectRequest.builder()
                .bucket(bucketName)
                .key(key)
                .contentType(contentType)
                .build();

        s3Client.putObject(putReq, RequestBody.fromBytes(file.getBytes()));
        log.info("Uploaded file to Cloudflare R2: {}", key);

        if (publicUrl != null && !publicUrl.isBlank()) {
            return publicUrl.replaceAll("/+$", "") + "/" + key;
        }
        return "/api/v1/storage/r2/" + key;
    }

    public FileData getFile(String key) throws IOException {
        if (s3Client != null) {
            GetObjectRequest getReq = GetObjectRequest.builder()
                    .bucket(bucketName)
                    .key(key)
                    .build();
            ResponseBytes<GetObjectResponse> objectBytes = s3Client.getObjectAsBytes(getReq);
            String ct = objectBytes.response().contentType();
            return new FileData(objectBytes.asByteArray(), ct != null ? ct : "image/jpeg");
        }

        Path localPath = localUploadDir.resolve(key).normalize();
        if (!localPath.startsWith(localUploadDir) || !Files.exists(localPath)) {
            return null;
        }
        String ct = Files.probeContentType(localPath);
        return new FileData(Files.readAllBytes(localPath), ct != null ? ct : "image/jpeg");
    }

    public record FileData(byte[] bytes, String contentType) {}
}
