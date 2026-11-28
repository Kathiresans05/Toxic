package com.expertapp.backend.controller;

import com.expertapp.backend.service.StorageService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.concurrent.TimeUnit;

@RestController
@RequestMapping("/api/v1/storage")
@Tag(name = "Storage", description = "Media Retrieval Proxy for Cloudflare R2")
public class StorageController {

    private final StorageService storageService;

    public StorageController(StorageService storageService) {
        this.storageService = storageService;
    }

    @GetMapping("/r2/{folder}/{filename}")
    @Operation(summary = "Serve stored media object from Cloudflare R2 or local fallback")
    public ResponseEntity<byte[]> getObject(
            @PathVariable String folder,
            @PathVariable String filename) {
        try {
            String key = folder + "/" + filename;
            StorageService.FileData data = storageService.getFile(key);
            if (data == null) {
                return ResponseEntity.notFound().build();
            }
            MediaType mediaType = MediaType.IMAGE_JPEG;
            try {
                mediaType = MediaType.parseMediaType(data.contentType());
            } catch (Exception ignored) {}

            return ResponseEntity.ok()
                    .contentType(mediaType)
                    .cacheControl(CacheControl.maxAge(7, TimeUnit.DAYS).cachePublic())
                    .body(data.bytes());
        } catch (Exception e) {
            return ResponseEntity.notFound().build();
        }
    }
}
