package com.expertapp.backend.repository;

import com.expertapp.backend.entity.CallSession;
import com.expertapp.backend.entity.CallStatus;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.stereotype.Repository;

import java.math.BigDecimal;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

@Repository
public interface CallSessionRepository extends JpaRepository<CallSession, UUID> {
    Optional<CallSession> findByCallId(String callId);
    Page<CallSession> findByCustomerId(UUID customerId, Pageable pageable);
    Page<CallSession> findByExpertId(UUID expertId, Pageable pageable);

    @Query("SELECT c FROM CallSession c WHERE (c.customer.id = :userId AND (c.deletedByCustomer IS NULL OR c.deletedByCustomer = false)) OR (c.expert IS NOT NULL AND c.expert.user.id = :userId AND (c.deletedByExpert IS NULL OR c.deletedByExpert = false)) ORDER BY c.createdAt DESC")
    Page<CallSession> findByUserId(@org.springframework.data.repository.query.Param("userId") UUID userId, Pageable pageable);

    @Query("SELECT c FROM CallSession c WHERE (c.customer.id = :userId AND (c.deletedByCustomer IS NULL OR c.deletedByCustomer = false)) OR (c.expert IS NOT NULL AND c.expert.user.id = :userId AND (c.deletedByExpert IS NULL OR c.deletedByExpert = false))")
    List<CallSession> findAllVisibleForUser(@org.springframework.data.repository.query.Param("userId") UUID userId);
    Page<CallSession> findByStatus(CallStatus status, Pageable pageable);
    List<CallSession> findByStatus(CallStatus status);
    long countByStatus(CallStatus status);

    @Query("SELECT COALESCE(SUM(c.durationSeconds), 0) FROM CallSession c WHERE c.expert.id = :expertId AND c.status = 'ENDED'")
    Long getTotalDurationSecondsByExpertId(@org.springframework.data.repository.query.Param("expertId") UUID expertId);

    @Query("SELECT COUNT(c) FROM CallSession c WHERE c.expert.id = :expertId AND (c.status = 'REJECTED' OR c.status = 'MISSED')")
    Long getMissedCallsCountByExpertId(@org.springframework.data.repository.query.Param("expertId") UUID expertId);

    @Query("SELECT c FROM CallSession c WHERE c.expert.id = :expertId ORDER BY c.createdAt DESC")
    List<CallSession> findAllByExpertId(@org.springframework.data.repository.query.Param("expertId") UUID expertId);

    @Query("SELECT COALESCE(SUM(c.totalAmount), 0) FROM CallSession c WHERE c.status = 'ENDED'")
    BigDecimal calculateTotalGrossVolume();

    @Query("SELECT COALESCE(SUM(c.commissionAmount), 0) FROM CallSession c WHERE c.status = 'ENDED'")
    BigDecimal calculateTotalPlatformRevenue();
}
