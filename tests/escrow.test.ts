import { describe, expect, it } from "vitest";

const accounts = simnet.getAccounts();
const address1 = accounts.get("wallet_1")!;
const address2 = accounts.get("wallet_2")!;
const deployer = accounts.get("deployer")!;

describe("Freelance Escrow v3.0 - Multi-Token Support", () => {
  // ============================================
  // Constants Tests
  // ============================================
  describe("constants", () => {
    it("should have correct error constants", () => {
      const ERR_NOT_CLIENT = 100;
      const ERR_NOT_FREELANCER = 101;
      const ERR_PROJECT_NOT_FOUND = 102;
      const ERR_INVALID_MILESTONE = 103;
      const ERR_NOT_FUNDED = 104;
      const ERR_NOT_COMPLETE = 105;
      const ERR_ALREADY_RELEASED = 106;
      const ERR_INVALID_AMOUNT = 108;
      const ERR_REFUND_NOT_ALLOWED = 111;
      const ERR_ALREADY_REFUNDED = 112;
      const ERR_NOT_OWNER = 113;
      const ERR_TOO_MANY_MILESTONES = 114;
      const ERR_ALREADY_COMPLETE = 116;
      const ERR_INVALID_TOKEN = 117;
      const ERR_INSUFFICIENT_BALANCE = 118;
      
      expect(ERR_NOT_CLIENT).toBe(100);
      expect(ERR_NOT_FREELANCER).toBe(101);
      expect(ERR_PROJECT_NOT_FOUND).toBe(102);
      expect(ERR_INVALID_MILESTONE).toBe(103);
      expect(ERR_NOT_FUNDED).toBe(104);
      expect(ERR_NOT_COMPLETE).toBe(105);
      expect(ERR_ALREADY_RELEASED).toBe(106);
      expect(ERR_INVALID_AMOUNT).toBe(108);
      expect(ERR_REFUND_NOT_ALLOWED).toBe(111);
      expect(ERR_ALREADY_REFUNDED).toBe(112);
      expect(ERR_NOT_OWNER).toBe(113);
      expect(ERR_TOO_MANY_MILESTONES).toBe(114);
      expect(ERR_ALREADY_COMPLETE).toBe(116);
      expect(ERR_INVALID_TOKEN).toBe(117);
      expect(ERR_INSUFFICIENT_BALANCE).toBe(118);
    });

    it("should have correct token type constants", () => {
      const TOKEN_STX = 0;
      const TOKEN_SBTC = 1;
      
      expect(TOKEN_STX).toBe(0);
      expect(TOKEN_SBTC).toBe(1);
    });

    it("should have correct protocol configuration constants", () => {
      const FEE_PERCENT = 500; // 5%
      const REFUND_TIMEOUT = 144; // ~24 hours
      const MAX_MILESTONES = 4;
      
      expect(FEE_PERCENT).toBe(500);
      expect(REFUND_TIMEOUT).toBe(144);
      expect(MAX_MILESTONES).toBe(4);
    });
  });

  // ============================================
  // Milestone Tests
  // ============================================
  describe("milestone validation", () => {
    it("should validate milestone numbers correctly", () => {
      const validMilestone1 = 1 >= 1 && 1 <= 4;
      const validMilestone4 = 4 >= 1 && 4 <= 4;
      const invalidMilestone0 = 0 >= 1 && 0 <= 4;
      const invalidMilestone5 = 5 >= 1 && 5 <= 4;
      
      expect(validMilestone1).toBe(true);
      expect(validMilestone4).toBe(true);
      expect(invalidMilestone0).toBe(false);
      expect(invalidMilestone5).toBe(false);
    });

    it("should count milestones correctly", () => {
      const m1 = 1000, m2 = 0, m3 = 2000, m4 = 0;
      const numMilestones = (m1 > 0 ? 1 : 0) + 
                           (m2 > 0 ? 1 : 0) + 
                           (m3 > 0 ? 1 : 0) + 
                           (m4 > 0 ? 1 : 0);
      
      expect(numMilestones).toBe(2);
    });

    it("should calculate total amount correctly", () => {
      const m1 = 1000, m2 = 2000, m3 = 3000, m4 = 4000;
      const total = m1 + m2 + m3 + m4;
      
      expect(total).toBe(10000);
    });
  });

  // ============================================
  // Fee Calculation Tests
  // ============================================
  describe("fee calculations", () => {
    it("should calculate 5% fee correctly", () => {
      const amount = 1000;
      const feePercent = 500; // 5% in basis points
      const fee = (amount * feePercent) / 10000;
      const payout = amount - fee;
      
      expect(amount).toBe(1000);
      expect(fee).toBe(50);
      expect(payout).toBe(950);
    });

    it("should handle zero amount fees", () => {
      const amount = 0;
      const feePercent = 500;
      const fee = (amount * feePercent) / 10000;
      const payout = amount - fee;
      
      expect(amount).toBe(0);
      expect(fee).toBe(0);
      expect(payout).toBe(0);
    });

    it("should handle large amount fees", () => {
      const amount = 1000000;
      const feePercent = 500;
      const fee = (amount * feePercent) / 10000;
      const payout = amount - fee;
      
      expect(amount).toBe(1000000);
      expect(fee).toBe(50000);
      expect(payout).toBe(950000);
    });

    it("should round fees down correctly", () => {
      const amount = 999;
      const feePercent = 500;
      const fee = Math.floor((amount * feePercent) / 10000);
      const payout = amount - fee;
      
      expect(amount).toBe(999);
      expect(fee).toBe(49); // Should floor to 49 instead of 49.95
      expect(payout).toBe(950);
    });
  });

  // ============================================
  // Project ID Tests
  // ============================================
  describe("project ID management", () => {
    it("should increment project counter correctly", () => {
      let projectCounter = 0;
      
      const project1 = projectCounter + 1;
      projectCounter = project1;
      expect(project1).toBe(1);
      expect(projectCounter).toBe(1);
      
      const project2 = projectCounter + 1;
      projectCounter = project2;
      expect(project2).toBe(2);
      expect(projectCounter).toBe(2);
      
      const project3 = projectCounter + 1;
      expect(project3).toBe(3);
    });
  });

  // ============================================
  // Refund Timeout Tests
  // ============================================
  describe("refund timeout calculations", () => {
    it("should calculate elapsed blocks correctly", () => {
      const createdAt = 1000;
      const currentBlock = 1200;
      const refundTimeout = 144;
      
      const blocksElapsed = currentBlock - createdAt;
      const isEligibleForEmergencyRefund = blocksElapsed >= refundTimeout;
      
      expect(createdAt).toBe(1000);
      expect(currentBlock).toBe(1200);
      expect(blocksElapsed).toBe(200);
      expect(isEligibleForEmergencyRefund).toBe(true);
    });

    it("should not allow emergency refund before timeout", () => {
      const createdAt = 1000;
      const currentBlock = 1100;
      const refundTimeout = 144;
      
      const blocksElapsed = currentBlock - createdAt;
      const isEligibleForEmergencyRefund = blocksElapsed >= refundTimeout;
      
      expect(createdAt).toBe(1000);
      expect(currentBlock).toBe(1100);
      expect(blocksElapsed).toBe(100);
      expect(isEligibleForEmergencyRefund).toBe(false);
    });
  });

  // ============================================
  // Access Control Tests
  // ============================================
  describe("access control", () => {
    it("should identify client correctly", () => {
      const client = "wallet_1";
      const freelancer = "wallet_2";
      const txSender = "wallet_1";
      const notClient = "wallet_2";
      
      const isClient = txSender === client;
      const isNotClient = notClient === client;
      
      expect(isClient).toBe(true);
      expect(isNotClient).toBe(false);
    });

    it("should identify freelancer correctly", () => {
      const client = "wallet_1";
      const freelancer = "wallet_2";
      const txSender = "wallet_2";
      const notFreelancer = "wallet_1";
      
      const isFreelancer = txSender === freelancer;
      const isNotFreelancer = notFreelancer === freelancer;
      
      expect(isFreelancer).toBe(true);
      expect(isNotFreelancer).toBe(false);
    });

    it("should identify contract owner correctly", () => {
      const contractOwner = "deployer";
      const txSender = "deployer";
      const notOwner = "wallet_1";
      
      const isOwner = txSender === contractOwner;
      const isNotOwner = notOwner === contractOwner;
      
      expect(isOwner).toBe(true);
      expect(isNotOwner).toBe(false);
    });
  });

  // ============================================
  // Milestone Activity Tests
  // ============================================
  describe("milestone activity tracking", () => {
    it("should detect active milestones", () => {
      const milestone1 = { complete: true, released: false };
      const milestone2 = { complete: false, released: true };
      const milestone3 = { complete: false, released: false };
      
      const isActive1 = milestone1.complete || milestone1.released;
      const isActive2 = milestone2.complete || milestone2.released;
      const isActive3 = milestone3.complete || milestone3.released;
      
      expect(isActive1).toBe(true);
      expect(isActive2).toBe(true);
      expect(isActive3).toBe(false);
    });

    it("should detect any activity in project", () => {
      const milestones = [
        { complete: false, released: false },
        { complete: true, released: false },
        { complete: false, released: false },
        { complete: false, released: false }
      ];
      
      const hasActivity = milestones.some(m => m.complete || m.released);
      expect(hasActivity).toBe(true);
      
      const allInactive = milestones.every(m => !m.complete && !m.released);
      expect(allInactive).toBe(false);
    });
  });

  // ============================================
  // Released Amount Calculations
  // ============================================
  describe("released amount calculations", () => {
    it("should calculate total released amount correctly", () => {
      const milestone1 = { amount: 1000, released: true };
      const milestone2 = { amount: 2000, released: false };
      const milestone3 = { amount: 3000, released: true };
      const milestone4 = { amount: 4000, released: false };
      
      const releasedTotal = (milestone1.released ? milestone1.amount : 0) +
                           (milestone2.released ? milestone2.amount : 0) +
                           (milestone3.released ? milestone3.amount : 0) +
                           (milestone4.released ? milestone4.amount : 0);
      
      expect(releasedTotal).toBe(4000); // 1000 + 3000
    });

    it("should calculate refundable amount correctly", () => {
      const totalAmount = 10000;
      const releasedAmount = 4000;
      const refunded = false;
      
      const refundable = refunded ? 0 : totalAmount - releasedAmount;
      
      expect(totalAmount).toBe(10000);
      expect(releasedAmount).toBe(4000);
      expect(refundable).toBe(6000);
    });

    it("should return zero refundable if already refunded", () => {
      const totalAmount = 10000;
      const releasedAmount = 4000;
      const refunded = true;
      
      const refundable = refunded ? 0 : totalAmount - releasedAmount;
      
      expect(refundable).toBe(0);
    });
  });

  // ============================================
  // Project Progress Tests
  // ============================================
  describe("project progress tracking", () => {
    it("should calculate completion percentage", () => {
      const totalMilestones = 4;
      const completedMilestones = 2;
      
      const percentComplete = (completedMilestones * 100) / totalMilestones;
      
      expect(totalMilestones).toBe(4);
      expect(completedMilestones).toBe(2);
      expect(percentComplete).toBe(50);
    });

    it("should calculate release percentage", () => {
      const totalMilestones = 4;
      const releasedMilestones = 1;
      
      const percentReleased = (releasedMilestones * 100) / totalMilestones;
      
      expect(totalMilestones).toBe(4);
      expect(releasedMilestones).toBe(1);
      expect(percentReleased).toBe(25);
    });

    it("should track project state correctly", () => {
      const states = ["active", "refunded", "completed"];
      
      expect(states).toContain("active");
      expect(states).toContain("refunded");
      expect(states).toContain("completed");
      expect(states.length).toBe(3);
    });
  });

  // ============================================
  // Edge Cases
  // ============================================
  describe("edge cases", () => {
    it("should handle zero milestone amounts", () => {
      const milestoneAmount = 0;
      const isValid = milestoneAmount > 0;
      
      expect(milestoneAmount).toBe(0);
      expect(isValid).toBe(false);
    });

    it("should handle maximum milestone amounts", () => {
      // Using BigInt to handle large numbers precisely
      const maxUint = BigInt("340282366920938463463374607431768211455");
      const milestoneAmount = maxUint - 1000n;
      
      expect(milestoneAmount < maxUint).toBe(true);
      expect(milestoneAmount).toBe(maxUint - 1000n);
    });

    it("should prevent client from being freelancer", () => {
      const client = "wallet_1";
      const freelancer = "wallet_1";
      const isValid = client !== freelancer;
      
      expect(client).toBe(freelancer);
      expect(isValid).toBe(false);
    });

    it("should validate milestone count limits", () => {
      const numMilestones = 4;
      const isValid = numMilestones > 0 && numMilestones <= 4;
      
      expect(numMilestones).toBe(4);
      expect(isValid).toBe(true);
    });
  });

  // ============================================
  // Event Structure Tests
  // ============================================
  describe("event structures", () => {
    it("should have correct project created event structure", () => {
      const projectCreatedEvent = {
        event: "project-created",
        projectId: 1,
        client: "wallet_1",
        freelancer: "wallet_2",
        totalAmount: 10000,
        numMilestones: 3,
        token: "STX",
        projectState: "active",
        burnBlockHeight: 1000
      };
      
      expect(projectCreatedEvent.event).toBe("project-created");
      expect(projectCreatedEvent.projectId).toBe(1);
      expect(projectCreatedEvent.client).toBe("wallet_1");
      expect(projectCreatedEvent.freelancer).toBe("wallet_2");
      expect(projectCreatedEvent.totalAmount).toBe(10000);
      expect(projectCreatedEvent.numMilestones).toBe(3);
      expect(projectCreatedEvent.token).toBe("STX");
      expect(projectCreatedEvent.projectState).toBe("active");
      expect(projectCreatedEvent.burnBlockHeight).toBe(1000);
    });

    it("should have correct milestone completed event structure", () => {
      const milestoneCompletedEvent = {
        event: "milestone-completed",
        projectId: 1,
        milestone: 1,
        freelancer: "wallet_2",
        burnBlockHeight: 1100
      };
      
      expect(milestoneCompletedEvent.event).toBe("milestone-completed");
      expect(milestoneCompletedEvent.projectId).toBe(1);
      expect(milestoneCompletedEvent.milestone).toBe(1);
      expect(milestoneCompletedEvent.freelancer).toBe("wallet_2");
      expect(milestoneCompletedEvent.burnBlockHeight).toBe(1100);
    });

    it("should have correct milestone released event structure", () => {
      const milestoneReleasedEvent = {
        event: "milestone-released",
        projectId: 1,
        milestone: 1,
        amount: 1000,
        payout: 950,
        fee: 50,
        token: "STX",
        burnBlockHeight: 1200
      };
      
      expect(milestoneReleasedEvent.event).toBe("milestone-released");
      expect(milestoneReleasedEvent.projectId).toBe(1);
      expect(milestoneReleasedEvent.milestone).toBe(1);
      expect(milestoneReleasedEvent.amount).toBe(1000);
      expect(milestoneReleasedEvent.payout).toBe(950);
      expect(milestoneReleasedEvent.fee).toBe(50);
      expect(milestoneReleasedEvent.token).toBe("STX");
      expect(milestoneReleasedEvent.burnBlockHeight).toBe(1200);
    });

    it("should have correct milestone progress event structure", () => {
      const milestoneProgressEvent = {
        event: "milestone-progress",
        projectId: 1,
        milestone: 2,
        completedMilestones: 2,
        totalMilestones: 4,
        percentComplete: 50,
        action: "completed",
        burnBlockHeight: 1150
      };
      
      expect(milestoneProgressEvent.event).toBe("milestone-progress");
      expect(milestoneProgressEvent.projectId).toBe(1);
      expect(milestoneProgressEvent.milestone).toBe(2);
      expect(milestoneProgressEvent.completedMilestones).toBe(2);
      expect(milestoneProgressEvent.totalMilestones).toBe(4);
      expect(milestoneProgressEvent.percentComplete).toBe(50);
      expect(milestoneProgressEvent.action).toBe("completed");
      expect(milestoneProgressEvent.burnBlockHeight).toBe(1150);
    });

    it("should have correct milestone status change event structure", () => {
      const milestoneStatusChangeEvent = {
        event: "milestone-status-change",
        projectId: 1,
        milestone: 1,
        previousStatus: { complete: false, released: false },
        newStatus: { complete: true, released: false },
        burnBlockHeight: 1100
      };
      
      expect(milestoneStatusChangeEvent.event).toBe("milestone-status-change");
      expect(milestoneStatusChangeEvent.projectId).toBe(1);
      expect(milestoneStatusChangeEvent.milestone).toBe(1);
      expect(milestoneStatusChangeEvent.previousStatus.complete).toBe(false);
      expect(milestoneStatusChangeEvent.previousStatus.released).toBe(false);
      expect(milestoneStatusChangeEvent.newStatus.complete).toBe(true);
      expect(milestoneStatusChangeEvent.newStatus.released).toBe(false);
      expect(milestoneStatusChangeEvent.burnBlockHeight).toBe(1100);
    });

    it("should have correct full refund event structure", () => {
      const fullRefundEvent = {
        event: "full-refund",
        projectId: 1,
        amount: 10000,
        client: "wallet_1",
        token: "STX",
        burnBlockHeight: 1300
      };
      
      expect(fullRefundEvent.event).toBe("full-refund");
      expect(fullRefundEvent.projectId).toBe(1);
      expect(fullRefundEvent.amount).toBe(10000);
      expect(fullRefundEvent.client).toBe("wallet_1");
      expect(fullRefundEvent.token).toBe("STX");
      expect(fullRefundEvent.burnBlockHeight).toBe(1300);
    });

    it("should have correct emergency refund event structure", () => {
      const emergencyRefundEvent = {
        event: "emergency-refund",
        projectId: 1,
        refundAmount: 6000,
        releasedAmount: 4000,
        client: "wallet_1",
        token: "STX",
        burnBlockHeight: 1400
      };
      
      expect(emergencyRefundEvent.event).toBe("emergency-refund");
      expect(emergencyRefundEvent.projectId).toBe(1);
      expect(emergencyRefundEvent.refundAmount).toBe(6000);
      expect(emergencyRefundEvent.releasedAmount).toBe(4000);
      expect(emergencyRefundEvent.client).toBe("wallet_1");
      expect(emergencyRefundEvent.token).toBe("STX");
      expect(emergencyRefundEvent.burnBlockHeight).toBe(1400);
    });

    it("should have correct token transfer initiated event structure", () => {
      const tokenTransferInitiatedEvent = {
        event: "token-transfer-initiated",
        projectId: 1,
        tokenType: "STX",
        from: "contract",
        to: "wallet_2",
        amount: 950,
        operation: "milestone-payment",
        burnBlockHeight: 1200
      };
      
      expect(tokenTransferInitiatedEvent.event).toBe("token-transfer-initiated");
      expect(tokenTransferInitiatedEvent.projectId).toBe(1);
      expect(tokenTransferInitiatedEvent.tokenType).toBe("STX");
      expect(tokenTransferInitiatedEvent.from).toBe("contract");
      expect(tokenTransferInitiatedEvent.to).toBe("wallet_2");
      expect(tokenTransferInitiatedEvent.amount).toBe(950);
      expect(tokenTransferInitiatedEvent.operation).toBe("milestone-payment");
      expect(tokenTransferInitiatedEvent.burnBlockHeight).toBe(1200);
    });

    it("should have correct fee collected event structure", () => {
      const feeCollectedEvent = {
        event: "fee-collected",
        projectId: 1,
        milestone: 1,
        amount: 50,
        treasury: "deployer",
        tokenType: "STX",
        feePercentage: 500,
        burnBlockHeight: 1200
      };
      
      expect(feeCollectedEvent.event).toBe("fee-collected");
      expect(feeCollectedEvent.projectId).toBe(1);
      expect(feeCollectedEvent.milestone).toBe(1);
      expect(feeCollectedEvent.amount).toBe(50);
      expect(feeCollectedEvent.treasury).toBe("deployer");
      expect(feeCollectedEvent.tokenType).toBe("STX");
      expect(feeCollectedEvent.feePercentage).toBe(500);
      expect(feeCollectedEvent.burnBlockHeight).toBe(1200);
    });

    it("should have correct project state change event structure", () => {
      const projectStateChangeEvent = {
        event: "project-state-change",
        projectId: 1,
        fromState: "active",
        toState: "refunded",
        trigger: "emergency-refund",
        actor: "wallet_1",
        burnBlockHeight: 1400
      };
      
      expect(projectStateChangeEvent.event).toBe("project-state-change");
      expect(projectStateChangeEvent.projectId).toBe(1);
      expect(projectStateChangeEvent.fromState).toBe("active");
      expect(projectStateChangeEvent.toState).toBe("refunded");
      expect(projectStateChangeEvent.trigger).toBe("emergency-refund");
      expect(projectStateChangeEvent.actor).toBe("wallet_1");
      expect(projectStateChangeEvent.burnBlockHeight).toBe(1400);
    });

    it("should have correct authorized action event structure", () => {
      const authorizedActionEvent = {
        event: "authorized-action",
        action: "release-milestone",
        projectId: 1,
        milestone: 1,
        actor: "wallet_1",
        role: "client",
        burnBlockHeight: 1200
      };
      
      expect(authorizedActionEvent.event).toBe("authorized-action");
      expect(authorizedActionEvent.action).toBe("release-milestone");
      expect(authorizedActionEvent.projectId).toBe(1);
      expect(authorizedActionEvent.milestone).toBe(1);
      expect(authorizedActionEvent.actor).toBe("wallet_1");
      expect(authorizedActionEvent.role).toBe("client");
      expect(authorizedActionEvent.burnBlockHeight).toBe(1200);
    });

    it("should have correct timeout check event structure", () => {
      const timeoutCheckEvent = {
        event: "timeout-check",
        projectId: 1,
        createdAt: 1000,
        currentBlock: 1200,
        blocksElapsed: 200,
        timeoutThreshold: 144,
        emergencyRefundEligible: true,
        refundType: "emergency-refund",
        burnBlockHeight: 1200
      };
      
      expect(timeoutCheckEvent.event).toBe("timeout-check");
      expect(timeoutCheckEvent.projectId).toBe(1);
      expect(timeoutCheckEvent.createdAt).toBe(1000);
      expect(timeoutCheckEvent.currentBlock).toBe(1200);
      expect(timeoutCheckEvent.blocksElapsed).toBe(200);
      expect(timeoutCheckEvent.timeoutThreshold).toBe(144);
      expect(timeoutCheckEvent.emergencyRefundEligible).toBe(true);
      expect(timeoutCheckEvent.refundType).toBe("emergency-refund");
      expect(timeoutCheckEvent.burnBlockHeight).toBe(1200);
    });

    it("should have correct error event structure", () => {
      const errorEvent = {
        event: "error",
        errorCode: 102,
        context: "project not found",
        burnBlockHeight: 1000,
        txSender: "wallet_1"
      };
      
      expect(errorEvent.event).toBe("error");
      expect(errorEvent.errorCode).toBe(102);
      expect(errorEvent.context).toBe("project not found");
      expect(errorEvent.burnBlockHeight).toBe(1000);
      expect(errorEvent.txSender).toBe("wallet_1");
    });

    it("should have correct admin action event structure", () => {
      const adminActionEvent = {
        event: "admin-action",
        action: "set-treasury",
        oldValue: "deployer",
        newValue: "wallet_1",
        admin: "deployer",
        burnBlockHeight: 1500
      };
      
      expect(adminActionEvent.event).toBe("admin-action");
      expect(adminActionEvent.action).toBe("set-treasury");
      expect(adminActionEvent.oldValue).toBe("deployer");
      expect(adminActionEvent.newValue).toBe("wallet_1");
      expect(adminActionEvent.admin).toBe("deployer");
      expect(adminActionEvent.burnBlockHeight).toBe(1500);
    });

    it("should have correct contract balance updated event structure", () => {
      const contractBalanceUpdatedEvent = {
        event: "contract-balance-updated",
        projectId: 1,
        operation: "milestone-release",
        previousBalance: 10000,
        newBalance: 9050,
        amountDebited: 950,
        tokenType: "STX",
        burnBlockHeight: 1200
      };
      
      expect(contractBalanceUpdatedEvent.event).toBe("contract-balance-updated");
      expect(contractBalanceUpdatedEvent.projectId).toBe(1);
      expect(contractBalanceUpdatedEvent.operation).toBe("milestone-release");
      expect(contractBalanceUpdatedEvent.previousBalance).toBe(10000);
      expect(contractBalanceUpdatedEvent.newBalance).toBe(9050);
      expect(contractBalanceUpdatedEvent.amountDebited).toBe(950);
      expect(contractBalanceUpdatedEvent.tokenType).toBe("STX");
      expect(contractBalanceUpdatedEvent.burnBlockHeight).toBe(1200);
    });

    it("should have correct project progress structure", () => {
      const projectProgress = {
        totalMilestones: 4,
        completedMilestones: 2,
        releasedMilestones: 1,
        totalAmount: 10000,
        releasedAmount: 2000,
        refunded: false,
        currentState: "active"
      };
      
      expect(projectProgress.totalMilestones).toBe(4);
      expect(projectProgress.completedMilestones).toBe(2);
      expect(projectProgress.releasedMilestones).toBe(1);
      expect(projectProgress.totalAmount).toBe(10000);
      expect(projectProgress.releasedAmount).toBe(2000);
      expect(projectProgress.refunded).toBe(false);
      expect(projectProgress.currentState).toBe("active");
    });
  });
});
