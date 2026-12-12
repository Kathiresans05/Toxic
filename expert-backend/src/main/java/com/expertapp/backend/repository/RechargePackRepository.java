package com.expertapp.backend.repository;

import com.expertapp.backend.entity.RechargePack;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Repository;

import java.math.BigDecimal;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

@Repository
public interface RechargePackRepository extends JpaRepository<RechargePack, UUID> {
    List<RechargePack> findByActiveTrueOrderBySortOrderAscAmountAsc();
    List<RechargePack> findAllByOrderBySortOrderAscAmountAsc();
    Optional<RechargePack> findFirstByActiveTrueAndAmount(BigDecimal amount);
}
