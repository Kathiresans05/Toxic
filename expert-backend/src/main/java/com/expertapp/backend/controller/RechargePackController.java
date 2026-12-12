package com.expertapp.backend.controller;

import com.expertapp.backend.entity.RechargePack;
import com.expertapp.backend.repository.RechargePackRepository;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.http.ResponseEntity;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;

import java.math.BigDecimal;
import java.util.List;
import java.util.Map;
import java.util.UUID;

@RestController
@Tag(name = "Recharge Packs", description = "Wallet recharge pack amounts and bonus percentages")
public class RechargePackController {

    private final RechargePackRepository rechargePackRepository;

    public RechargePackController(RechargePackRepository rechargePackRepository) {
        this.rechargePackRepository = rechargePackRepository;
    }

    private void ensureDefaultPacks() {
        if (rechargePackRepository.count() == 0) {
            rechargePackRepository.saveAll(List.of(
                    new RechargePack(new BigDecimal("50"), new BigDecimal("5"), false, true, 1),
                    new RechargePack(new BigDecimal("100"), new BigDecimal("10"), false, true, 2),
                    new RechargePack(new BigDecimal("200"), new BigDecimal("15"), false, true, 3),
                    new RechargePack(new BigDecimal("500"), new BigDecimal("20"), true, true, 4),
                    new RechargePack(new BigDecimal("1000"), new BigDecimal("25"), false, true, 5),
                    new RechargePack(new BigDecimal("2000"), new BigDecimal("30"), false, true, 6)
            ));
        }
    }

    @GetMapping("/api/v1/recharge-packs")
    @Operation(summary = "List active wallet recharge packs for customer app")
    @Transactional
    public ResponseEntity<List<RechargePack>> getActivePacks() {
        ensureDefaultPacks();
        return ResponseEntity.ok(rechargePackRepository.findByActiveTrueOrderBySortOrderAscAmountAsc());
    }

    @GetMapping("/api/v1/admin/recharge-packs")
    @Operation(summary = "Admin list all wallet recharge packs")
    @Transactional
    public ResponseEntity<List<RechargePack>> getAllPacksAdmin() {
        ensureDefaultPacks();
        return ResponseEntity.ok(rechargePackRepository.findAllByOrderBySortOrderAscAmountAsc());
    }

    @PostMapping("/api/v1/admin/recharge-packs")
    @Operation(summary = "Admin create wallet recharge pack")
    public ResponseEntity<RechargePack> createPack(@RequestBody Map<String, Object> body) {
        BigDecimal amount = new BigDecimal(body.get("amount").toString());
        if (amount.compareTo(BigDecimal.ZERO) <= 0) {
            throw new IllegalArgumentException("Amount must be greater than zero");
        }
        BigDecimal bonusPercent = body.get("bonusPercent") != null
                ? new BigDecimal(body.get("bonusPercent").toString())
                : BigDecimal.ZERO;
        if (bonusPercent.compareTo(BigDecimal.ZERO) < 0 || bonusPercent.compareTo(new BigDecimal("100")) > 0) {
            throw new IllegalArgumentException("Bonus percent must be between 0 and 100");
        }
        boolean popular = Boolean.TRUE.equals(body.get("popular"));
        boolean active = body.get("active") == null || Boolean.TRUE.equals(body.get("active"));
        int sortOrder = body.get("sortOrder") != null
                ? Integer.parseInt(body.get("sortOrder").toString())
                : (int) rechargePackRepository.count() + 1;

        RechargePack pack = new RechargePack(amount, bonusPercent, popular, active, sortOrder);
        return ResponseEntity.ok(rechargePackRepository.save(pack));
    }

    @PutMapping("/api/v1/admin/recharge-packs/{id}")
    @Operation(summary = "Admin update wallet recharge pack")
    public ResponseEntity<RechargePack> updatePack(@PathVariable UUID id, @RequestBody Map<String, Object> body) {
        RechargePack pack = rechargePackRepository.findById(id)
                .orElseThrow(() -> new IllegalArgumentException("Recharge pack not found: " + id));

        if (body.get("amount") != null) {
            BigDecimal amount = new BigDecimal(body.get("amount").toString());
            if (amount.compareTo(BigDecimal.ZERO) <= 0) {
                throw new IllegalArgumentException("Amount must be greater than zero");
            }
            pack.setAmount(amount);
        }
        if (body.get("bonusPercent") != null) {
            BigDecimal bonusPercent = new BigDecimal(body.get("bonusPercent").toString());
            if (bonusPercent.compareTo(BigDecimal.ZERO) < 0 || bonusPercent.compareTo(new BigDecimal("100")) > 0) {
                throw new IllegalArgumentException("Bonus percent must be between 0 and 100");
            }
            pack.setBonusPercent(bonusPercent);
        }
        if (body.containsKey("popular") && body.get("popular") != null) {
            pack.setPopular(Boolean.parseBoolean(body.get("popular").toString()));
        }
        if (body.containsKey("active") && body.get("active") != null) {
            pack.setActive(Boolean.parseBoolean(body.get("active").toString()));
        }
        if (body.containsKey("sortOrder") && body.get("sortOrder") != null) {
            pack.setSortOrder(Integer.parseInt(body.get("sortOrder").toString()));
        }

        return ResponseEntity.ok(rechargePackRepository.save(pack));
    }

    @DeleteMapping("/api/v1/admin/recharge-packs/{id}")
    @Operation(summary = "Admin delete wallet recharge pack")
    public ResponseEntity<Map<String, Object>> deletePack(@PathVariable UUID id) {
        rechargePackRepository.deleteById(id);
        return ResponseEntity.ok(Map.of("deleted", true, "id", id.toString()));
    }
}
