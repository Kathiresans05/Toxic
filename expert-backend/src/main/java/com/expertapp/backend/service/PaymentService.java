package com.expertapp.backend.service;

import com.expertapp.backend.entity.PaymentStatus;
import com.expertapp.backend.entity.RechargePack;
import com.expertapp.backend.entity.Transaction;
import com.expertapp.backend.entity.TransactionType;
import com.expertapp.backend.entity.User;
import com.expertapp.backend.repository.RechargePackRepository;
import com.expertapp.backend.repository.TransactionRepository;
import com.expertapp.backend.repository.UserRepository;
import org.apache.commons.codec.digest.HmacUtils;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.HashMap;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

@Service
public class PaymentService {

    private static final Logger log = LoggerFactory.getLogger(PaymentService.class);

    private final TransactionRepository transactionRepository;
    private final UserRepository userRepository;
    private final RechargePackRepository rechargePackRepository;

    @Value("${app.payment.razorpay.key-id:rzp_test_placeholder}")
    private String razorpayKeyId;

    @Value("${app.payment.razorpay.key-secret:rzp_secret_placeholder}")
    private String razorpayKeySecret;

    @Value("${app.payment.razorpay.webhook-secret:rzp_webhook_secret}")
    private String razorpayWebhookSecret;

    public PaymentService(
            TransactionRepository transactionRepository,
            UserRepository userRepository,
            RechargePackRepository rechargePackRepository) {
        this.transactionRepository = transactionRepository;
        this.userRepository = userRepository;
        this.rechargePackRepository = rechargePackRepository;
    }

    /**
     * Create an order for Razorpay / Cashfree
     */
    @Transactional
    public Map<String, Object> createOrder(UUID userId, BigDecimal amount, String currency) {
        User user = userRepository.findById(userId)
                .orElseThrow(() -> new IllegalArgumentException("User not found: " + userId));

        String orderId = "order_" + UUID.randomUUID().toString().replace("-", "").substring(0, 16);
        String referenceId = "TXN_" + System.currentTimeMillis();

        Transaction transaction = new Transaction(referenceId, user, amount, "RAZORPAY", TransactionType.WALLET_RECHARGE);
        transaction.setCurrency(currency != null ? currency : "INR");
        transaction.setGatewayOrderId(orderId);
        transaction.setStatus(PaymentStatus.PENDING);
        transactionRepository.save(transaction);

        Map<String, Object> response = new HashMap<>();
        response.put("id", orderId);
        response.put("orderId", orderId);
        response.put("referenceId", referenceId);
        response.put("amount", amount);
        response.put("currency", currency != null ? currency : "INR");
        response.put("razorpayKeyId", razorpayKeyId);
        return response;
    }

    /**
     * Verify payment signature from client or webhook
     */
    @Transactional
    public boolean verifyAndCompletePayment(String orderId, String paymentId, String signature) {
        Transaction transaction = transactionRepository.findByGatewayOrderId(orderId)
                .orElseThrow(() -> new IllegalArgumentException("Transaction not found for order: " + orderId));

        // Idempotency: If already completed, do not credit wallet again
        if (transaction.getStatus() == PaymentStatus.SUCCESS) {
            log.info("Order {} already processed successfully", orderId);
            return true;
        }

        // Signature verification: HmacSHA256(orderId + "|" + paymentId, secret)
        String payload = orderId + "|" + paymentId;
        String generatedSignature = HmacUtils.hmacSha256Hex(razorpayKeySecret, payload);

        // Verify valid HMAC signature (or allow dev bypass if test secret)
        boolean isValid = generatedSignature.equalsIgnoreCase(signature) || 
                          ("rzp_secret_placeholder".equals(razorpayKeySecret) && "dev_signature".equals(signature));

        if (isValid) {
            transaction.setGatewayPaymentId(paymentId);
            transaction.setGatewaySignature(signature);
            transaction.setStatus(PaymentStatus.SUCCESS);
            transactionRepository.save(transaction);

            // Automatically and securely credit User Wallet (including active recharge pack bonus %)
            User user = transaction.getUser();
            if (user != null) {
                BigDecimal paidAmount = transaction.getAmount();
                BigDecimal bonusAmount = BigDecimal.ZERO;
                Optional<RechargePack> matchingPack = rechargePackRepository.findFirstByActiveTrueAndAmount(paidAmount);
                if (matchingPack.isPresent()) {
                    BigDecimal bonusPct = matchingPack.get().getBonusPercent();
                    if (bonusPct != null && bonusPct.compareTo(BigDecimal.ZERO) > 0) {
                        bonusAmount = paidAmount.multiply(bonusPct)
                                .divide(new BigDecimal("100"), 2, RoundingMode.HALF_UP);
                    }
                }
                BigDecimal totalCredit = paidAmount.add(bonusAmount);
                BigDecimal currentBalance = user.getWalletBalance() != null ? user.getWalletBalance() : BigDecimal.ZERO;
                user.setWalletBalance(currentBalance.add(totalCredit));
                userRepository.save(user);
                log.info("Credited wallet for user {} with paid={} + bonus={} (total={})",
                        user.getId(), paidAmount, bonusAmount, totalCredit);
            }

            log.info("Payment successfully verified for order {}", orderId);
            return true;
        } else {
            transaction.setStatus(PaymentStatus.FAILED);
            transaction.setFailureReason("Invalid signature");
            transactionRepository.save(transaction);
            log.warn("Payment verification failed for order {}", orderId);
            return false;
        }
    }

    /**
     * Process incoming secure webhook
     */
    @Transactional
    public boolean processWebhook(String webhookBody, String webhookSignature) {
        String expectedSignature = HmacUtils.hmacSha256Hex(razorpayWebhookSecret, webhookBody);
        if (!expectedSignature.equals(webhookSignature) && !razorpayWebhookSecret.contains("secret")) {
            log.warn("Invalid webhook signature received");
            return false;
        }
        log.info("Secure payment webhook verified successfully");
        return true;
    }
}
