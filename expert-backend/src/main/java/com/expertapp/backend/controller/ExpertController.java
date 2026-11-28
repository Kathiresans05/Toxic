package com.expertapp.backend.controller;

import com.expertapp.backend.entity.*;
import com.expertapp.backend.repository.*;
import com.expertapp.backend.service.StorageService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

@RestController
@RequestMapping("/api/v1/experts")
@Tag(name = "Creators & Experts", description = "Discovery and Profiles of Consultants")
public class ExpertController {

    private final ExpertProfileRepository expertProfileRepository;
    private final KycVerificationRepository kycVerificationRepository;
    private final ReviewRepository reviewRepository;
    private final UserRepository userRepository;
    private final CallSessionRepository callSessionRepository;
    private final StorageService storageService;
    private final com.expertapp.backend.websocket.CallSignalingWebSocketHandler webSocketHandler;

    public ExpertController(
            ExpertProfileRepository expertProfileRepository,
            KycVerificationRepository kycVerificationRepository,
            ReviewRepository reviewRepository,
            UserRepository userRepository,
            CallSessionRepository callSessionRepository,
            StorageService storageService,
            com.expertapp.backend.websocket.CallSignalingWebSocketHandler webSocketHandler) {
        this.expertProfileRepository = expertProfileRepository;
        this.kycVerificationRepository = kycVerificationRepository;
        this.reviewRepository = reviewRepository;
        this.userRepository = userRepository;
        this.callSessionRepository = callSessionRepository;
        this.storageService = storageService;
        this.webSocketHandler = webSocketHandler;
    }

    private UUID extractUserId(org.springframework.security.core.Authentication auth) {
        if (auth == null || !auth.isAuthenticated() || "anonymousUser".equals(auth.getPrincipal())) {
            return null;
        }
        if (auth.getPrincipal() instanceof com.expertapp.backend.config.UserPrincipal up) {
            return up.getId();
        }
        if (auth.getPrincipal() instanceof String str) {
            try {
                return UUID.fromString(str);
            } catch (Exception ignored) {}
        }
        return null;
    }

    @GetMapping("/profile")
    @Operation(summary = "Get current authenticated expert profile")
    public ResponseEntity<?> getMyProfile() {
        org.springframework.security.core.Authentication auth = org.springframework.security.core.context.SecurityContextHolder.getContext().getAuthentication();
        UUID userId = extractUserId(auth);
        if (userId == null) {
            return ResponseEntity.status(401).body(java.util.Map.of("error", "Unauthorized"));
        }
        String authName = auth.getName();
        return expertProfileRepository.findAll().stream()
                .filter(e -> e.getUser() != null && (
                        userId.equals(e.getUser().getId()) ||
                        (authName != null && (authName.equalsIgnoreCase(e.getUser().getEmail()) || authName.equalsIgnoreCase(e.getUser().getPhoneNumber())))
                ))
                .findFirst()
                .map(ResponseEntity::ok)
                .orElse(ResponseEntity.notFound().build());
    }

    @GetMapping("/stats")
    @Operation(summary = "Get current authenticated creator dashboard statistics")
    public ResponseEntity<?> getMyStats() {
        org.springframework.security.core.Authentication auth = org.springframework.security.core.context.SecurityContextHolder.getContext().getAuthentication();
        UUID userId = extractUserId(auth);
        String authName = auth != null ? auth.getName() : null;

        ExpertProfile expert = null;
        if (userId != null) {
            expert = expertProfileRepository.findByUserId(userId).orElse(null);
        }
        if (expert == null && authName != null && !authName.equals("anonymousUser")) {
            expert = expertProfileRepository.findAll().stream()
                    .filter(e -> e.getUser() != null && (
                            authName.equalsIgnoreCase(e.getUser().getEmail()) ||
                            authName.equalsIgnoreCase(e.getUser().getPhoneNumber())
                    ))
                    .findFirst().orElse(null);
        }

        if (expert == null) {
            return ResponseEntity.status(401).body(Map.of("error", "Creator profile not found"));
        }

        BigDecimal walletBal = expert.getWalletBalance() != null ? expert.getWalletBalance() : BigDecimal.ZERO;
        int totalCalls = expert.getTotalConsultations() != null ? expert.getTotalConsultations() : 0;
        BigDecimal rating = expert.getRatingAverage() != null ? expert.getRatingAverage() : BigDecimal.valueOf(5.0);

        Long totalDurationSec = 0L;
        Long missedCount = 0L;
        try {
            List<CallSession> sessions = callSessionRepository.findAllByExpertId(expert.getId());
            if (sessions != null) {
                for (CallSession s : sessions) {
                    if (s.getStatus() == CallStatus.ENDED) {
                        if (s.getDurationSeconds() != null && s.getDurationSeconds() > 0) {
                            totalDurationSec += s.getDurationSeconds();
                        }
                    } else if (s.getStatus() == CallStatus.REJECTED || s.getStatus() == CallStatus.MISSED || s.getStatus() == CallStatus.CANCELLED) {
                        missedCount++;
                    }
                }
            }
        } catch (Exception ignored) {}

        if (totalDurationSec == null) totalDurationSec = 0L;
        if (missedCount == null) missedCount = 0L;

        long hours = totalDurationSec / 3600;
        long mins = (totalDurationSec % 3600) / 60;
        long secs = totalDurationSec % 60;
        String formattedDuration = String.format("%02d:%02d:%02d", hours, mins, secs);

        Map<String, Object> stats = new HashMap<>();
        stats.put("todayEarnings", "₹ " + walletBal.setScale(2, RoundingMode.HALF_UP));
        stats.put("totalEarnings", "₹ " + walletBal.setScale(2, RoundingMode.HALF_UP));
        stats.put("walletBalance", walletBal);
        stats.put("totalCalls", totalCalls);
        stats.put("duration", formattedDuration);
        stats.put("durationSeconds", totalDurationSec);
        stats.put("rating", rating);
        stats.put("missedCalls", missedCount);
        if (expert.getUser() != null && expert.getUser().getAvatarUrl() != null) {
            stats.put("avatarUrl", expert.getUser().getAvatarUrl());
        }

        return ResponseEntity.ok(stats);
    }

    @PostMapping(value = "/avatar", consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    @Operation(summary = "Upload or update creator profile photo to Cloudflare R2")
    public ResponseEntity<?> uploadAvatar(@RequestParam("file") MultipartFile file) {
        if (file == null || file.isEmpty()) {
            return ResponseEntity.badRequest().body(Map.of("error", "Image file is required"));
        }
        if (file.getSize() > 5 * 1024 * 1024) {
            return ResponseEntity.badRequest().body(Map.of("error", "Image size must be under 5MB"));
        }

        org.springframework.security.core.Authentication auth = org.springframework.security.core.context.SecurityContextHolder.getContext().getAuthentication();
        UUID userId = extractUserId(auth);
        String authName = auth != null ? auth.getName() : null;

        ExpertProfile expert = null;
        if (userId != null) {
            expert = expertProfileRepository.findByUserId(userId).orElse(null);
        }
        if (expert == null && authName != null && !authName.equals("anonymousUser")) {
            expert = expertProfileRepository.findAll().stream()
                    .filter(e -> e.getUser() != null && (
                            authName.equalsIgnoreCase(e.getUser().getEmail()) ||
                            authName.equalsIgnoreCase(e.getUser().getPhoneNumber())
                    ))
                    .findFirst().orElse(null);
        }

        User targetUser = expert != null ? expert.getUser() : (userId != null ? userRepository.findById(userId).orElse(null) : null);
        if (targetUser == null) {
            return ResponseEntity.status(401).body(Map.of("error", "Authenticated user not found"));
        }

        try {
            String url = storageService.uploadFile(file, "avatars");
            if (url.startsWith("/")) {
                url = "https://toxic-g6q7.onrender.com" + url;
            }
            targetUser.setAvatarUrl(url);
            userRepository.save(targetUser);
            return ResponseEntity.ok(Map.of(
                    "avatarUrl", url,
                    "message", "Profile photo updated successfully"
            ));
        } catch (Exception e) {
            return ResponseEntity.internalServerError().body(Map.of("error", "Upload failed: " + e.getMessage()));
        }
    }

    @GetMapping("/earnings")
    @Operation(summary = "Get creator earnings breakdown")
    public ResponseEntity<?> getMyEarnings(@RequestParam(defaultValue = "today") String filter) {
        org.springframework.security.core.Authentication auth = org.springframework.security.core.context.SecurityContextHolder.getContext().getAuthentication();
        UUID userId = extractUserId(auth);
        String authName = auth != null ? auth.getName() : null;

        ExpertProfile expert = null;
        if (userId != null) {
            expert = expertProfileRepository.findByUserId(userId).orElse(null);
        }
        if (expert == null && authName != null && !authName.equals("anonymousUser")) {
            expert = expertProfileRepository.findAll().stream()
                    .filter(e -> e.getUser() != null && (
                            authName.equalsIgnoreCase(e.getUser().getEmail()) ||
                            authName.equalsIgnoreCase(e.getUser().getPhoneNumber())
                    ))
                    .findFirst().orElse(null);
        }

        if (expert == null) {
            return ResponseEntity.status(401).body(Map.of("error", "Creator profile not found"));
        }

        BigDecimal walletBal = expert.getWalletBalance() != null ? expert.getWalletBalance() : BigDecimal.ZERO;
        String formattedTotal = "₹ " + walletBal.setScale(2, RoundingMode.HALF_UP);

        Map<String, Object> earnings = new HashMap<>();
        earnings.put("totalEarnings", formattedTotal);
        earnings.put("breakdown", Map.of(
                "callEarnings", formattedTotal,
                "bonus", "₹ 0.00",
                "tips", "₹ 0.00"
        ));
        earnings.put("hourlyBreakdown", java.util.List.of(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, walletBal.intValue()));

        return ResponseEntity.ok(earnings);
    }

    @PutMapping("/profile")
    @Operation(summary = "Update current authenticated expert profile")
    public ResponseEntity<?> updateMyProfile(@RequestBody java.util.Map<String, Object> body) {
        org.springframework.security.core.Authentication auth = org.springframework.security.core.context.SecurityContextHolder.getContext().getAuthentication();
        UUID userId = extractUserId(auth);
        if (userId == null) {
            return ResponseEntity.status(401).body(java.util.Map.of("error", "Unauthorized"));
        }
        String authName = auth.getName();
        ExpertProfile expert = expertProfileRepository.findAll().stream()
                .filter(e -> e.getUser() != null && (
                        userId.equals(e.getUser().getId()) ||
                        (authName != null && (authName.equalsIgnoreCase(e.getUser().getEmail()) || authName.equalsIgnoreCase(e.getUser().getPhoneNumber())))
                ))
                .findFirst()
                .orElse(null);

        if (expert == null) {
            return ResponseEntity.notFound().build();
        }

        if (body.containsKey("bio") && body.get("bio") != null) {
            expert.setBio(body.get("bio").toString());
        }
        if (body.containsKey("headline") && body.get("headline") != null) {
            expert.setHeadline(body.get("headline").toString());
        }
        if (body.containsKey("experienceYears") && body.get("experienceYears") != null) {
            expert.setExperienceYears(((Number) body.get("experienceYears")).intValue());
        }
        if (body.containsKey("audioRate") && body.get("audioRate") != null) {
            expert.setAudioRatePerMin(new java.math.BigDecimal(body.get("audioRate").toString()));
        }
        if (body.containsKey("videoRate") && body.get("videoRate") != null) {
            expert.setVideoRatePerMin(new java.math.BigDecimal(body.get("videoRate").toString()));
        }
        if (body.containsKey("languages") && body.get("languages") != null) {
            Object langs = body.get("languages");
            if (langs instanceof java.util.List) {
                expert.setLanguages(String.join(", ", ((java.util.List<?>) langs).stream().map(Object::toString).toList()));
            } else {
                expert.setLanguages(langs.toString());
            }
        }
        expertProfileRepository.save(expert);
        return ResponseEntity.ok(expert);
    }

    @PutMapping("/status")
    @org.springframework.transaction.annotation.Transactional
    @Operation(summary = "Toggle creator online/offline availability status")
    public ResponseEntity<?> toggleOnlineStatus(@RequestBody Map<String, Object> body) {
        org.springframework.security.core.Authentication auth = org.springframework.security.core.context.SecurityContextHolder.getContext().getAuthentication();
        UUID userId = extractUserId(auth);
        String authName = auth != null ? auth.getName() : null;

        ExpertProfile expert = null;
        if (userId != null) {
            expert = expertProfileRepository.findByUserId(userId).orElse(null);
        }
        if (expert == null && authName != null && !authName.equals("anonymousUser")) {
            expert = expertProfileRepository.findAll().stream()
                    .filter(e -> e.getUser() != null && (
                            authName.equalsIgnoreCase(e.getUser().getEmail()) ||
                            authName.equalsIgnoreCase(e.getUser().getPhoneNumber())
                    ))
                    .findFirst().orElse(null);
        }
        // Fallback: Support expertId, userId, or phoneNumber directly from request body
        if (expert == null && body.containsKey("expertId")) {
            try {
                expert = expertProfileRepository.findById(UUID.fromString(body.get("expertId").toString())).orElse(null);
            } catch (Exception ignored) {}
        }
        if (expert == null && body.containsKey("userId")) {
            try {
                expert = expertProfileRepository.findByUserId(UUID.fromString(body.get("userId").toString())).orElse(null);
            } catch (Exception ignored) {}
        }
        if (expert == null && body.containsKey("phoneNumber")) {
            String phone = body.get("phoneNumber").toString().trim();
            expert = expertProfileRepository.findAll().stream()
                    .filter(e -> e.getUser() != null && phone.equalsIgnoreCase(e.getUser().getPhoneNumber()))
                    .findFirst().orElse(null);
        }

        if (expert == null) {
            return ResponseEntity.status(404).body(Map.of("error", "Creator profile not found"));
        }

        boolean isOnline = false;
        if (body.containsKey("isOnline")) {
            isOnline = Boolean.parseBoolean(body.get("isOnline").toString());
        } else if (body.containsKey("available")) {
            isOnline = Boolean.parseBoolean(body.get("available").toString());
        }

        expert.setAvailable(isOnline);
        expertProfileRepository.saveAndFlush(expert);

        // Broadcast status change via WebSocket
        Map<String, Object> wsAlert = new HashMap<>();
        wsAlert.put("event", "CREATOR_STATUS_CHANGED");
        wsAlert.put("expertId", expert.getId().toString());
        if (expert.getUser() != null) {
            wsAlert.put("userId", expert.getUser().getId().toString());
            wsAlert.put("creatorName", expert.getUser().getFullName());
        }
        wsAlert.put("available", isOnline);
        wsAlert.put("isOnline", isOnline);
        webSocketHandler.broadcast(wsAlert);

        return ResponseEntity.ok(Map.of(
                "success", true,
                "isOnline", expert.isAvailable(),
                "available", expert.isAvailable(),
                "message", "Creator status updated to " + (expert.isAvailable() ? "ONLINE" : "OFFLINE")
        ));
    }

    @GetMapping("/online")
    @Operation(summary = "Get approved experts (online first)")
    public ResponseEntity<java.util.List<ExpertProfile>> getOnlineExperts(
            @RequestParam(required = false) String preferredLanguage) {
        return ResponseEntity.ok(expertProfileRepository.findByApprovedTrue(PageRequest.of(0, 50, org.springframework.data.domain.Sort.by(org.springframework.data.domain.Sort.Direction.DESC, "available"))).getContent());
    }

    @GetMapping
    @Operation(summary = "Browse approved experts (online first)")
    public ResponseEntity<Page<ExpertProfile>> getExperts(
            @RequestParam(required = false) UUID categoryId,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int size) {
        if (categoryId != null) {
            return ResponseEntity.ok(expertProfileRepository.findByCategoryIdAndApprovedTrueAndAvailableTrue(categoryId, PageRequest.of(page, size)));
        }
        return ResponseEntity.ok(expertProfileRepository.findByApprovedTrue(PageRequest.of(page, size, org.springframework.data.domain.Sort.by(org.springframework.data.domain.Sort.Direction.DESC, "available"))));
    }

    @GetMapping("/{id}")
    @Operation(summary = "Get expert profile details")
    public ResponseEntity<ExpertProfile> getExpertById(@PathVariable UUID id) {
        return expertProfileRepository.findById(id)
                .map(ResponseEntity::ok)
                .orElse(ResponseEntity.notFound().build());
    }

    @PostMapping("/kyc")
    @Operation(summary = "Submit KYC verification documents for creator audit")
    public ResponseEntity<?> submitKyc(@RequestBody Map<String, Object> body) {
        org.springframework.security.core.Authentication auth = org.springframework.security.core.context.SecurityContextHolder.getContext().getAuthentication();
        UUID userId = extractUserId(auth);
        if (userId == null) {
            return ResponseEntity.status(401).body(Map.of("error", "Unauthorized"));
        }

        String authName = auth.getName();
        ExpertProfile expert = expertProfileRepository.findAll().stream()
                .filter(e -> e.getUser() != null && (
                        userId.equals(e.getUser().getId()) ||
                        (authName != null && (authName.equalsIgnoreCase(e.getUser().getEmail()) || authName.equalsIgnoreCase(e.getUser().getPhoneNumber())))
                ))
                .findFirst()
                .orElse(null);

        if (expert == null) {
            return ResponseEntity.badRequest().body(Map.of("error", "No creator profile found for this account"));
        }

        String idType = (String) body.getOrDefault("idType", "AADHAAR");
        String idNumber = (String) body.getOrDefault("idNumber", "8923 4512 7890");
        String frontUrl = (String) body.getOrDefault("documentFrontUrl", "https://images.unsplash.com/photo-1618005182384-a83a8bd57fbe?w=600");
        String backUrl = (String) body.getOrDefault("documentBackUrl", "https://images.unsplash.com/photo-1554224155-8d04cb21cd6c?w=600");
        String selfieUrl = (String) body.getOrDefault("selfieUrl", "https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=400");

        // Find existing pending or create new
        KycVerification kyc = kycVerificationRepository.findTopByExpertIdOrderByCreatedAtDesc(expert.getId())
                .filter(k -> k.getStatus() == KycStatus.PENDING)
                .orElseGet(KycVerification::new);

        kyc.setExpert(expert);
        kyc.setIdType(idType);
        kyc.setIdNumber(idNumber);
        kyc.setDocumentFrontUrl(frontUrl);
        kyc.setDocumentBackUrl(backUrl);
        kyc.setSelfieUrl(selfieUrl);
        kyc.setStatus(KycStatus.PENDING);
        kycVerificationRepository.save(kyc);

        expert.setKycStatus(KycStatus.PENDING);
        expertProfileRepository.save(expert);

        return ResponseEntity.ok(Map.of(
                "success", true,
                "message", "KYC documents submitted successfully. Pending Admin verification.",
                "kycId", kyc.getId(),
                "idType", idType,
                "idNumber", idNumber,
                "status", KycStatus.PENDING.name()
        ));
    }

    @GetMapping("/kyc")
    @Operation(summary = "Get current authenticated creator KYC status")
    public ResponseEntity<?> getKycStatus() {
        org.springframework.security.core.Authentication auth = org.springframework.security.core.context.SecurityContextHolder.getContext().getAuthentication();
        UUID userId = extractUserId(auth);
        if (userId == null) {
            return ResponseEntity.status(401).body(Map.of("error", "Unauthorized"));
        }

        String authName = auth.getName();
        ExpertProfile expert = expertProfileRepository.findAll().stream()
                .filter(e -> e.getUser() != null && (
                        userId.equals(e.getUser().getId()) ||
                        (authName != null && (authName.equalsIgnoreCase(e.getUser().getEmail()) || authName.equalsIgnoreCase(e.getUser().getPhoneNumber())))
                ))
                .findFirst()
                .orElse(null);

        if (expert == null) {
            return ResponseEntity.notFound().build();
        }

        return kycVerificationRepository.findTopByExpertIdOrderByCreatedAtDesc(expert.getId())
                .map(k -> ResponseEntity.ok(Map.of(
                        "kycId", k.getId(),
                        "status", k.getStatus().name(),
                        "idType", k.getIdType(),
                        "idNumber", k.getIdNumber(),
                        "rejectionReason", k.getRejectionReason() != null ? k.getRejectionReason() : "",
                        "reviewedAt", k.getReviewedAt() != null ? k.getReviewedAt().toString() : ""
                )))
                .orElse(ResponseEntity.ok(Map.of(
                        "status", expert.getKycStatus() != null ? expert.getKycStatus().name() : "NOT_SUBMITTED"
                )));
    }

    @PostMapping("/{expertId}/reviews")
    @Operation(summary = "Submit a customer rating and review for a creator")
    public ResponseEntity<?> submitReview(
            @PathVariable UUID expertId,
            @RequestBody Map<String, Object> body) {
        org.springframework.security.core.Authentication auth = org.springframework.security.core.context.SecurityContextHolder.getContext().getAuthentication();
        UUID userId = extractUserId(auth);
        if (userId == null) {
            return ResponseEntity.status(401).body(Map.of("error", "Unauthorized"));
        }

        User customer = userRepository.findById(userId)
                .or(() -> auth.getName() != null ? userRepository.findByEmail(auth.getName()) : java.util.Optional.empty())
                .or(() -> auth.getName() != null ? userRepository.findByPhoneNumber(auth.getName()) : java.util.Optional.empty())
                .orElse(null);
        if (customer == null) {
            return ResponseEntity.status(401).body(Map.of("error", "Customer user not found"));
        }

        ExpertProfile expert = expertProfileRepository.findById(expertId)
                .or(() -> expertProfileRepository.findByUserId(expertId))
                .orElse(null);
        if (expert == null) {
            return ResponseEntity.notFound().build();
        }

        int rating = 5;
        if (body.containsKey("rating")) {
            rating = Math.max(1, Math.min(5, ((Number) body.get("rating")).intValue()));
        }

        String comment = "";
        if (body.containsKey("reviewText") && body.get("reviewText") != null) {
            comment = body.get("reviewText").toString();
        } else if (body.containsKey("comment") && body.get("comment") != null) {
            comment = body.get("comment").toString();
        }

        CallSession callSession = null;
        if (body.containsKey("callId") && body.get("callId") != null) {
            callSession = callSessionRepository.findByCallId(body.get("callId").toString()).orElse(null);
        }

        Review review = new Review();
        review.setCustomer(customer);
        review.setExpert(expert);
        review.setRating(rating);
        review.setComment(comment);
        if (callSession != null) {
            review.setCallSession(callSession);
        }
        reviewRepository.save(review);

        // Recalculate Expert Average Rating & Total Reviews
        int currentTotal = expert.getTotalReviews() != null ? expert.getTotalReviews() : 0;
        BigDecimal currentAvg = expert.getRatingAverage() != null ? expert.getRatingAverage() : BigDecimal.valueOf(5.00);

        int newTotal = currentTotal + 1;
        BigDecimal totalScore = currentAvg.multiply(BigDecimal.valueOf(currentTotal)).add(BigDecimal.valueOf(rating));
        BigDecimal newAvg = totalScore.divide(BigDecimal.valueOf(newTotal), 2, java.math.RoundingMode.HALF_UP);

        expert.setTotalReviews(newTotal);
        expert.setRatingAverage(newAvg);
        expertProfileRepository.save(expert);

        return ResponseEntity.ok(Map.of(
                "success", true,
                "message", "Review submitted successfully",
                "reviewId", review.getId(),
                "rating", rating,
                "comment", comment,
                "ratingAverage", newAvg,
                "totalReviews", newTotal
        ));
    }

    @GetMapping("/{expertId}/reviews")
    @Operation(summary = "Get list of reviews for a creator")
    public ResponseEntity<?> getReviews(
            @PathVariable UUID expertId,
            @RequestParam(defaultValue = "0") int page,
            @RequestParam(defaultValue = "20") int size) {
        ExpertProfile expert = expertProfileRepository.findById(expertId)
                .or(() -> expertProfileRepository.findByUserId(expertId))
                .orElse(null);
        if (expert == null) {
            return ResponseEntity.notFound().build();
        }

        Page<Review> reviews = reviewRepository.findByExpertId(expert.getId(), PageRequest.of(page, size));
        return ResponseEntity.ok(reviews.map(r -> Map.of(
                "id", r.getId(),
                "customerName", r.getCustomer() != null ? r.getCustomer().getFullName() : "Customer",
                "rating", r.getRating(),
                "comment", r.getComment() != null ? r.getComment() : "",
                "createdAt", r.getCreatedAt().toString()
        )));
    }
}
