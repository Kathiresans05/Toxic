package com.expertapp.backend.controller;

import com.expertapp.backend.config.UserPrincipal;
import com.expertapp.backend.dto.CallInitiateRequest;
import com.expertapp.backend.dto.CallSessionResponse;
import com.expertapp.backend.service.CallService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

import java.util.Map;

@RestController
@RequestMapping("/api/v1/calls")
@Tag(name = "Calling", description = "Agora RTC Call Initiation, Signaling, and Lifecycle Management")
@SecurityRequirement(name = "bearerAuth")
public class CallController {

    private final CallService callService;

    public CallController(CallService callService) {
        this.callService = callService;
    }

    @PostMapping("/initiate")
    @Operation(summary = "Initiate an Agora audio or video call with a Creator")
    public ResponseEntity<CallSessionResponse> initiateCall(
            @AuthenticationPrincipal UserPrincipal userPrincipal,
            @Valid @RequestBody CallInitiateRequest request) {
        return ResponseEntity.ok(callService.initiateCall(userPrincipal.getId(), request));
    }

    @PostMapping("/{callId}/accept")
    @Operation(summary = "Creator accepts incoming call")
    public ResponseEntity<CallSessionResponse> acceptCall(
            @AuthenticationPrincipal UserPrincipal userPrincipal,
            @PathVariable String callId) {
        return ResponseEntity.ok(callService.acceptCall(callId, userPrincipal.getId()));
    }

    @PostMapping("/{callId}/reject")
    @Operation(summary = "Creator rejects incoming call")
    public ResponseEntity<Map<String, String>> rejectCall(@PathVariable String callId) {
        callService.rejectCall(callId);
        return ResponseEntity.ok(Map.of("message", "Call rejected successfully"));
    }

    @PostMapping("/{callId}/end")
    @Operation(summary = "End consultation call and calculate billing/commission")
    public ResponseEntity<CallSessionResponse> endCall(@PathVariable String callId) {
        return ResponseEntity.ok(callService.endCall(callId));
    }

    @PostMapping("/{callId}/report")
    @Operation(summary = "Report an active or recent call for abuse/safety violations")
    public ResponseEntity<Map<String, String>> reportCall(
            @AuthenticationPrincipal UserPrincipal userPrincipal,
            @PathVariable String callId,
            @RequestBody(required = false) Map<String, String> body) {
        String reason = body != null ? body.getOrDefault("reason", "Inappropriate behavior") : "Inappropriate behavior";
        String details = body != null ? body.getOrDefault("details", "") : "";
        String targetType = body != null ? body.getOrDefault("targetType", "CREATOR") : "CREATOR";
        callService.reportCall(userPrincipal != null ? userPrincipal.getId() : null, callId, reason, details, targetType);
        return ResponseEntity.ok(Map.of("message", "Report submitted successfully for safety review"));
    }

    @GetMapping("/history")
    @Operation(summary = "Get current customer call history logs")
    public ResponseEntity<java.util.List<CallSessionResponse>> getCallHistory(
            @AuthenticationPrincipal UserPrincipal userPrincipal) {
        if (userPrincipal == null) {
            return ResponseEntity.ok(java.util.List.of());
        }
        return ResponseEntity.ok(callService.getCustomerCallHistory(userPrincipal.getId()));
    }

    @DeleteMapping("/history/{callId}")
    @Operation(summary = "Hide/delete a single call history item for the current user or creator")
    public ResponseEntity<Map<String, Object>> deleteCallHistoryItem(
            @AuthenticationPrincipal UserPrincipal userPrincipal,
            @PathVariable String callId) {
        if (userPrincipal == null) {
            return ResponseEntity.status(401).body(Map.of("error", "Unauthorized"));
        }
        callService.deleteCallHistoryItem(userPrincipal.getId(), callId);
        return ResponseEntity.ok(Map.of("deleted", true, "callId", callId));
    }

    @DeleteMapping("/history")
    @Operation(summary = "Clear all call history for the current user or creator")
    public ResponseEntity<Map<String, Object>> clearCallHistory(
            @AuthenticationPrincipal UserPrincipal userPrincipal) {
        if (userPrincipal == null) {
            return ResponseEntity.status(401).body(Map.of("error", "Unauthorized"));
        }
        int cleared = callService.clearCallHistory(userPrincipal.getId());
        return ResponseEntity.ok(Map.of("cleared", cleared));
    }

    @GetMapping("/token")
    @Operation(summary = "Get an Agora RTC token for channel and numeric UID")
    public ResponseEntity<Map<String, Object>> getAgoraToken(
            @RequestParam String channelName,
            @RequestParam(required = false, defaultValue = "0") String uid) {
        long numericUid = 0;
        try {
            numericUid = Long.parseLong(uid);
        } catch (NumberFormatException ignored) {}

        String token = callService.generateTokenForChannel(channelName, numericUid);
        return ResponseEntity.ok(Map.of(
                "token", token,
                "channelName", channelName,
                "uid", numericUid
        ));
    }

    @PostMapping("/record")
    @Operation(summary = "Record completed call from creator client")
    public ResponseEntity<?> recordCall(@RequestBody(required = false) Map<String, Object> body) {
        return ResponseEntity.ok(Map.of("success", true, "message", "Call recorded successfully"));
    }
}

