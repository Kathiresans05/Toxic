package com.expertapp.backend.entity;

import jakarta.persistence.*;
import java.time.Instant;
import java.util.UUID;

@Entity
@Table(name = "users")
public class User {

    @Id
    @GeneratedValue(strategy = GenerationType.AUTO)
    private UUID id;

    @Column(unique = true)
    private String email;

    @Column(name = "phone_number", unique = true)
    private String phoneNumber;

    @Column(name = "password_hash", nullable = false)
    private String passwordHash;

    @Column(name = "full_name", nullable = false)
    private String fullName;

    @Column(name = "avatar_url")
    private String avatarUrl;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false)
    private Role role = Role.ROLE_CUSTOMER;

    @Column(name = "is_active", nullable = false)
    private boolean active = true;

    @Column(name = "is_verified", nullable = false)
    private boolean verified = false;

    @Column(name = "fcm_token")
    private String fcmToken;

    @Column(name = "wallet_balance", precision = 12, scale = 2)
    private java.math.BigDecimal walletBalance = java.math.BigDecimal.ZERO;

    @Column(name = "preferred_languages", columnDefinition = "TEXT")
    private String preferredLanguages;

    @Column(name = "favorite_expert_ids", columnDefinition = "TEXT")
    private String favoriteExpertIds;

    @Column(name = "free_minutes")
    private Integer freeMinutes = 0;

    @Column(name = "free_minutes_scope", length = 20)
    private String freeMinutesScope = "BOTH";

    @Column(name = "created_at", updatable = false)
    private Instant createdAt = Instant.now();

    @Column(name = "updated_at")
    private Instant updatedAt = Instant.now();

    public User() {}

    public User(String email, String phoneNumber, String passwordHash, String fullName, Role role) {
        this.email = email;
        this.phoneNumber = phoneNumber;
        this.passwordHash = passwordHash;
        this.fullName = fullName;
        this.role = role;
    }

    @PreUpdate
    public void onUpdate() {
        this.updatedAt = Instant.now();
    }

    public UUID getId() { return id; }
    public void setId(UUID id) { this.id = id; }

    public String getEmail() { return email; }
    public void setEmail(String email) { this.email = email; }

    public String getPhoneNumber() { return phoneNumber; }
    public void setPhoneNumber(String phoneNumber) { this.phoneNumber = phoneNumber; }

    public String getPasswordHash() { return passwordHash; }
    public void setPasswordHash(String passwordHash) { this.passwordHash = passwordHash; }

    public String getFullName() { return fullName; }
    public void setFullName(String fullName) { this.fullName = fullName; }

    public String getAvatarUrl() { return avatarUrl; }
    public void setAvatarUrl(String avatarUrl) { this.avatarUrl = avatarUrl; }

    public Role getRole() { return role; }
    public void setRole(Role role) { this.role = role; }

    public boolean isActive() { return active; }
    public void setActive(boolean active) { this.active = active; }

    public boolean isVerified() { return verified; }
    public void setVerified(boolean verified) { this.verified = verified; }

    public String getFcmToken() { return fcmToken; }
    public void setFcmToken(String fcmToken) { this.fcmToken = fcmToken; }

    public java.math.BigDecimal getWalletBalance() { return walletBalance != null ? walletBalance : java.math.BigDecimal.ZERO; }
    public void setWalletBalance(java.math.BigDecimal walletBalance) { this.walletBalance = walletBalance; }

    public Instant getCreatedAt() { return createdAt; }
    public void setCreatedAt(Instant createdAt) { this.createdAt = createdAt; }

    public Instant getUpdatedAt() { return updatedAt; }
    public void setUpdatedAt(Instant updatedAt) { this.updatedAt = updatedAt; }

    public String getPreferredLanguages() { return preferredLanguages; }
    public void setPreferredLanguages(String preferredLanguages) { this.preferredLanguages = preferredLanguages; }

    public String getFavoriteExpertIds() { return favoriteExpertIds; }
    public void setFavoriteExpertIds(String favoriteExpertIds) { this.favoriteExpertIds = favoriteExpertIds; }

    public int getFreeMinutes() { return freeMinutes != null ? Math.max(0, freeMinutes) : 0; }
    public void setFreeMinutes(Integer freeMinutes) { this.freeMinutes = freeMinutes != null ? Math.max(0, freeMinutes) : 0; }

    public String getFreeMinutesScope() { return (freeMinutesScope != null && !freeMinutesScope.isBlank()) ? freeMinutesScope.toUpperCase() : "BOTH"; }
    public void setFreeMinutesScope(String freeMinutesScope) {
        if (freeMinutesScope == null || freeMinutesScope.isBlank()) {
            this.freeMinutesScope = "BOTH";
        } else {
            String upper = freeMinutesScope.trim().toUpperCase();
            this.freeMinutesScope = ("AUDIO".equals(upper) || "VIDEO".equals(upper)) ? upper : "BOTH";
        }
    }

    public boolean allowsFreeMinutesFor(CallType callType) {
        if (getFreeMinutes() <= 0 || callType == null) return false;
        String scope = getFreeMinutesScope();
        if ("BOTH".equals(scope)) return true;
        return ("AUDIO".equals(scope) && callType == CallType.AUDIO)
                || ("VIDEO".equals(scope) && callType == CallType.VIDEO);
    }
}
