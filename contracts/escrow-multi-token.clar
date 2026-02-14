;; ========================================================================
;; Freelance Escrow v3.0 - Multi-Token Support (STX + sBTC)
;; Supports both native STX and sBTC (SIP-010) tokens
;; Deployable on Stacks Testnet/Mainnet - Nov 2025
;; ========================================================================

;; ======================== TRAITS ========================

;; SIP-010 Fungible Token Trait
(define-trait sip010-ft-trait
  (
    (transfer (uint principal principal (optional (buff 34))) (response bool uint))
    (get-balance (principal) (response uint uint))
  ))

;; ======================== CONSTANTS ========================

(define-constant FEE-PERCENT u500)      ;; 5.00% = 500 basis points (5%)
(define-constant REFUND-TIMEOUT u144)   ;; ~24 hours (10 min blocks)
(define-constant MAX-MILESTONES u4)     ;; Fixed 4 milestones

;; Token types
(define-constant TOKEN-STX u0)
(define-constant TOKEN-SBTC u1)

;; Error codes
(define-constant ERR-NOT-CLIENT u100)
(define-constant ERR-NOT-FREELANCER u101)
(define-constant ERR-PROJECT-NOT-FOUND u102)
(define-constant ERR-INVALID-MILESTONE u103)
(define-constant ERR-NOT-FUNDED u104)
(define-constant ERR-NOT-COMPLETE u105)
(define-constant ERR-ALREADY-RELEASED u106)
(define-constant ERR-INVALID-AMOUNT u108)
(define-constant ERR-REFUND-NOT-ALLOWED u111)
(define-constant ERR-ALREADY-REFUNDED u112)
(define-constant ERR-NOT-OWNER u113)
(define-constant ERR-TOO-MANY-MILESTONES u114)
(define-constant ERR-ALREADY-COMPLETE u116)
(define-constant ERR-INVALID-TOKEN u117)
(define-constant ERR-INSUFFICIENT_BALANCE u118)

;; ======================== DATA VARIABLES ========================

(define-data-var project-counter uint u0)
(define-data-var treasury principal tx-sender)
(define-data-var contract-owner principal tx-sender)

;; ======================== DATA MAPS ========================

(define-map projects uint
  {
    client: principal,
    freelancer: principal,
    total-amount: uint,
    num-milestones: uint,
    refunded: bool,
    created-at: uint,
    token-type: uint,  ;; 0 = STX, 1 = sBTC
    current-state: (string-ascii 20)  ;; "active", "refunded", "completed"
  })

;; Individual milestone tracking (project-id, milestone-index) -> milestone-data
(define-map milestones {project-id: uint, milestone-num: uint}
  {
    amount: uint,
    complete: bool,
    released: bool
  })

;; ======================== HELPER FUNCTIONS ========================

;; Validate milestone number (1-4)
(define-private (valid-milestone (n uint))
  (and (>= n u1) (<= n MAX-MILESTONES)))

;; Validate token type
(define-private (valid-token-type (t uint))
  (or (is-eq t TOKEN-STX) (is-eq t TOKEN-SBTC)))

;; Count completed milestones
(define-private (count-completed-milestones (project-id uint))
  (let (
    (m1-complete (default-to false (get complete (map-get? milestones {project-id: project-id, milestone-num: u1}))))
    (m2-complete (default-to false (get complete (map-get? milestones {project-id: project-id, milestone-num: u2}))))
    (m3-complete (default-to false (get complete (map-get? milestones {project-id: project-id, milestone-num: u3}))))
    (m4-complete (default-to false (get complete (map-get? milestones {project-id: project-id, milestone-num: u4}))))
  )
    (+ (if m1-complete u1 u0)
       (+ (if m2-complete u1 u0)
          (+ (if m3-complete u1 u0)
             (if m4-complete u1 u0))))))

;; Count released milestones
(define-private (count-released-milestones (project-id uint))
  (let (
    (m1-released (default-to false (get released (map-get? milestones {project-id: project-id, milestone-num: u1}))))
    (m2-released (default-to false (get released (map-get? milestones {project-id: project-id, milestone-num: u2}))))
    (m3-released (default-to false (get released (map-get? milestones {project-id: project-id, milestone-num: u3}))))
    (m4-released (default-to false (get released (map-get? milestones {project-id: project-id, milestone-num: u4}))))
  )
    (+ (if m1-released u1 u0)
       (+ (if m2-released u1 u0)
          (+ (if m3-released u1 u0)
             (if m4-released u1 u0))))))

;; Log error helper - now returns response type for asserts
(define-private (log-error-err (error-code uint) (context (string-ascii 50)))
  (begin
    (print {
      event: "error",
      error-code: error-code,
      context: context,
      burn-block-height: burn-block-height,
      tx-sender: tx-sender
    })
    (err error-code)  ;; Return response type
  )
)

;; Get milestone with previous status
(define-private (get-milestone-with-status (project-id uint) (milestone-num uint))
  (match (map-get? milestones {project-id: project-id, milestone-num: milestone-num})
    m (some {
      amount: (get amount m),
      complete: (get complete m),
      released: (get released m)
    })
    none))

;; ======================== ADMIN FUNCTIONS ========================

;; Update treasury address
(define-public (set-treasury (new principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) 
      (log-error-err ERR-NOT-OWNER "set-treasury: not owner"))
    (asserts! (not (is-eq new (var-get treasury))) 
      (log-error-err ERR-INVALID-AMOUNT "set-treasury: same address"))
    
    (let ((old-treasury (var-get treasury)))
      (var-set treasury new)
      (print {
        event: "admin-action",
        action: "set-treasury",
        old-value: old-treasury,
        new-value: new,
        admin: tx-sender,
        burn-block-height: burn-block-height
      })
      (print {event: "treasury-updated", new-treasury: new})
      (ok true))))

;; Transfer contract ownership
(define-public (transfer-ownership (new principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-owner)) 
      (log-error-err ERR-NOT-OWNER "transfer-ownership: not owner"))
    (asserts! (not (is-eq new (var-get contract-owner))) 
      (log-error-err ERR-INVALID-AMOUNT "transfer-ownership: same address"))
    
    (let ((old-owner (var-get contract-owner)))
      (var-set contract-owner new)
      (print {
        event: "admin-action",
        action: "transfer-ownership",
        old-value: old-owner,
        new-value: new,
        admin: tx-sender,
        burn-block-height: burn-block-height
      })
      (print {event: "ownership-transferred", new-owner: new})
      (ok true))))

;; Get sBTC balance (public because it calls another contract)
(define-public (get-balance-sbtc (sbtc-token <sip010-ft-trait>))
  (contract-call? sbtc-token get-balance (as-contract tx-sender)))

;; ======================== CORE FUNCTIONS - STX ========================

;; Create a new project with STX
(define-public (create-project-stx
    (freelancer principal)
    (m1 uint) (m2 uint) (m3 uint) (m4 uint))
  (let (
    (id (+ (var-get project-counter) u1))
    (total (+ m1 (+ m2 (+ m3 m4))))
    (num-milestones (+ (if (> m1 u0) u1 u0)
                       (+ (if (> m2 u0) u1 u0)
                          (+ (if (> m3 u0) u1 u0)
                             (if (> m4 u0) u1 u0)))))
    (contract-balance-before (stx-get-balance (as-contract tx-sender)))
  )
    ;; Validations
    (asserts! (> total u0) 
      (log-error-err ERR-INVALID-AMOUNT "create-project-stx: zero total"))
    (asserts! (not (is-eq tx-sender freelancer)) 
      (log-error-err ERR-NOT-CLIENT "create-project-stx: self-hire"))
    (asserts! (and (> num-milestones u0) (<= num-milestones MAX-MILESTONES)) 
      (log-error-err ERR-TOO-MANY-MILESTONES "create-project-stx: invalid milestone count"))

    ;; Log project creation attempt
    (print {
      event: "project-creation-initiated",
      client: tx-sender,
      freelancer: freelancer,
      total-amount: total,
      num-milestones: num-milestones,
      milestones: (list m1 m2 m3 m4),
      token: "STX",
      burn-block-height: burn-block-height
    })

    ;; Transfer STX to contract
    (try! (stx-transfer? total tx-sender (as-contract tx-sender)))

    ;; Create project
    (var-set project-counter id)
    (map-set projects id {
      client: tx-sender,
      freelancer: freelancer,
      total-amount: total,
      num-milestones: num-milestones,
      refunded: false,
      created-at: burn-block-height,
      token-type: TOKEN-STX,
      current-state: "active"
    })
    
    ;; Create milestones
    (if (> m1 u0) 
      (map-set milestones {project-id: id, milestone-num: u1} 
        {amount: m1, complete: false, released: false}) 
      true)
    (if (> m2 u0) 
      (map-set milestones {project-id: id, milestone-num: u2} 
        {amount: m2, complete: false, released: false}) 
      true)
    (if (> m3 u0) 
      (map-set milestones {project-id: id, milestone-num: u3} 
        {amount: m3, complete: false, released: false}) 
      true)
    (if (> m4 u0) 
      (map-set milestones {project-id: id, milestone-num: u4} 
        {amount: m4, complete: false, released: false}) 
      true)
    
    ;; Log funding event
    (print {
      event: "project-funded",
      project-id: id,
      funded-by: tx-sender,
      amount: total,
      token-type: "STX",
      contract-balance-before: contract-balance-before,
      contract-balance-after: (stx-get-balance (as-contract tx-sender)),
      burn-block-height: burn-block-height
    })
    
    ;; Log project created
    (print {
      event: "project-created",
      project-id: id,
      client: tx-sender,
      freelancer: freelancer,
      total-amount: total,
      num-milestones: num-milestones,
      token: "STX",
      project-state: "active",
      burn-block-height: burn-block-height
    })
    
    (ok id)))

;; ======================== CORE FUNCTIONS - sBTC ========================

;; Create a new project with sBTC
(define-public (create-project-sbtc
    (freelancer principal)
    (m1 uint) (m2 uint) (m3 uint) (m4 uint)
    (sbtc-token <sip010-ft-trait>))
  (let (
    (id (+ (var-get project-counter) u1))
    (total (+ m1 (+ m2 (+ m3 m4))))
    (num-milestones (+ (if (> m1 u0) u1 u0)
                       (+ (if (> m2 u0) u1 u0)
                          (+ (if (> m3 u0) u1 u0)
                             (if (> m4 u0) u1 u0)))))
    (contract-addr (as-contract tx-sender))
    (balance-before (unwrap! (contract-call? sbtc-token get-balance contract-addr) 
      (log-error-err ERR-INSUFFICIENT_BALANCE "create-project-sbtc: balance check failed")))
  )
    ;; Validations
    (asserts! (> total u0) 
      (log-error-err ERR-INVALID-AMOUNT "create-project-sbtc: zero total"))
    (asserts! (not (is-eq tx-sender freelancer)) 
      (log-error-err ERR-NOT-CLIENT "create-project-sbtc: self-hire"))
    (asserts! (and (> num-milestones u0) (<= num-milestones MAX-MILESTONES)) 
      (log-error-err ERR-TOO-MANY-MILESTONES "create-project-sbtc: invalid milestone count"))
    
    ;; Verify contract has sufficient sBTC balance
    (asserts! (>= balance-before total) 
      (log-error-err ERR-INSUFFICIENT_BALANCE "create-project-sbtc: insufficient balance"))

    ;; Log sBTC balance verification
    (print {
      event: "balance-verified",
      project-id: id,
      contract-balance: balance-before,
      required-amount: total,
      token-contract: (contract-of sbtc-token),
      operation: "project-creation",
      burn-block-height: burn-block-height
    })

    ;; Log project creation attempt
    (print {
      event: "project-creation-initiated",
      client: tx-sender,
      freelancer: freelancer,
      total-amount: total,
      num-milestones: num-milestones,
      milestones: (list m1 m2 m3 m4),
      token: "sBTC",
      token-contract: (contract-of sbtc-token),
      burn-block-height: burn-block-height
    })

    ;; Create project
    (var-set project-counter id)
    (map-set projects id {
      client: tx-sender,
      freelancer: freelancer,
      total-amount: total,
      num-milestones: num-milestones,
      refunded: false,
      created-at: burn-block-height,
      token-type: TOKEN-SBTC,
      current-state: "active"
    })
    
    ;; Create milestones
    (if (> m1 u0) 
      (map-set milestones {project-id: id, milestone-num: u1} 
        {amount: m1, complete: false, released: false}) 
      true)
    (if (> m2 u0) 
      (map-set milestones {project-id: id, milestone-num: u2} 
        {amount: m2, complete: false, released: false}) 
      true)
    (if (> m3 u0) 
      (map-set milestones {project-id: id, milestone-num: u3} 
        {amount: m3, complete: false, released: false}) 
      true)
    (if (> m4 u0) 
      (map-set milestones {project-id: id, milestone-num: u4} 
        {amount: m4, complete: false, released: false}) 
      true)
    
    (print {
      event: "project-created",
      project-id: id,
      client: tx-sender,
      freelancer: freelancer,
      total-amount: total,
      num-milestones: num-milestones,
      token: "sBTC",
      token-contract: (contract-of sbtc-token),
      balance-before: balance-before,
      project-state: "active",
      burn-block-height: burn-block-height
    })
    (ok id)))

;; ======================== SHARED FUNCTIONS ========================

;; Freelancer marks milestone as complete
(define-public (complete-milestone (project-id uint) (milestone-num uint))
  (let (
    (project (unwrap! (map-get? projects project-id) 
      (log-error-err ERR-PROJECT-NOT-FOUND "complete-milestone: project not found")))
    (milestone (unwrap! (map-get? milestones {project-id: project-id, milestone-num: milestone-num}) 
      (log-error-err ERR-INVALID-MILESTONE "complete-milestone: invalid milestone")))
    (completed-count (count-completed-milestones project-id))
    (total-milestones (get num-milestones project))
  )
    (asserts! (is-eq tx-sender (get freelancer project)) 
      (log-error-err ERR-NOT-FREELANCER "complete-milestone: not freelancer"))
    (asserts! (valid-milestone milestone-num) 
      (log-error-err ERR-INVALID-MILESTONE "complete-milestone: invalid milestone number"))
    (asserts! (not (get refunded project)) 
      (log-error-err ERR-ALREADY-REFUNDED "complete-milestone: project refunded"))
    (asserts! (not (get complete milestone)) 
      (log-error-err ERR-ALREADY-COMPLETE "complete-milestone: already complete"))

    ;; Log status change
    (print {
      event: "milestone-status-change",
      project-id: project-id,
      milestone: milestone-num,
      previous-status: {
        complete: (get complete milestone),
        released: (get released milestone)
      },
      new-status: {
        complete: true,
        released: (get released milestone)
      },
      burn-block-height: burn-block-height
    })

    (map-set milestones {project-id: project-id, milestone-num: milestone-num}
      (merge milestone {complete: true}))
    
    ;; Log milestone progress
    (print {
      event: "milestone-progress",
      project-id: project-id,
      milestone: milestone-num,
      completed-milestones: (+ completed-count u1),
      total-milestones: total-milestones,
      percent-complete: (/ (* (+ completed-count u1) u100) total-milestones),
      action: "completed",
      burn-block-height: burn-block-height
    })
    
    ;; Log authorized action
    (print {
      event: "authorized-action",
      action: "complete-milestone",
      project-id: project-id,
      milestone: milestone-num,
      actor: tx-sender,
      role: "freelancer",
      burn-block-height: burn-block-height
    })
    
    (print {
      event: "milestone-completed",
      project-id: project-id,
      milestone: milestone-num,
      freelancer: tx-sender,
      burn-block-height: burn-block-height
    })
    (ok true)))

;; ======================== RELEASE FUNCTIONS ========================

;; Client releases STX payment for completed milestone
(define-public (release-milestone-stx (project-id uint) (milestone-num uint))
  (let (
    (project (unwrap! (map-get? projects project-id) 
      (log-error-err ERR-PROJECT-NOT-FOUND "release-stx: project not found")))
    (milestone (unwrap! (map-get? milestones {project-id: project-id, milestone-num: milestone-num}) 
      (log-error-err ERR-INVALID-MILESTONE "release-stx: invalid milestone")))
    (amount (get amount milestone))
    (fee (/ (* amount FEE-PERCENT) u10000))
    (payout (- amount fee))
    (completed-count (count-completed-milestones project-id))
    (released-count (count-released-milestones project-id))
    (total-milestones (get num-milestones project))
    (contract-balance-before (stx-get-balance (as-contract tx-sender)))
  )
    (asserts! (is-eq tx-sender (get client project)) 
      (log-error-err ERR-NOT-CLIENT "release-stx: not client"))
    (asserts! (valid-milestone milestone-num) 
      (log-error-err ERR-INVALID-MILESTONE "release-stx: invalid milestone"))
    (asserts! (not (get refunded project)) 
      (log-error-err ERR-ALREADY-REFUNDED "release-stx: project refunded"))
    (asserts! (is-eq (get token-type project) TOKEN-STX) 
      (log-error-err ERR-INVALID-TOKEN "release-stx: wrong token type"))
    (asserts! (> amount u0) 
      (log-error-err ERR-INVALID-AMOUNT "release-stx: zero amount"))
    (asserts! (get complete milestone) 
      (log-error-err ERR-NOT-COMPLETE "release-stx: milestone not complete"))
    (asserts! (not (get released milestone)) 
      (log-error-err ERR-ALREADY-RELEASED "release-stx: already released"))

    ;; Log pre-release state
    (print {
      event: "payment-initiated",
      project-id: project-id,
      milestone: milestone-num,
      amount: amount,
      fee: fee,
      payout: payout,
      completed-milestones: completed-count,
      released-milestones: released-count,
      total-milestones: total-milestones,
      project-progress: (/ (* completed-count u100) total-milestones),
      burn-block-height: burn-block-height
    })

    ;; Log token transfer initiation
    (print {
      event: "token-transfer-initiated",
      project-id: project-id,
      token-type: "STX",
      from: (as-contract tx-sender),
      to: (get freelancer project),
      amount: payout,
      operation: "milestone-payment",
      burn-block-height: burn-block-height
    })

    ;; Transfer payout to freelancer
    (try! (as-contract (stx-transfer? payout tx-sender (get freelancer project))))
    
    ;; Transfer fee to treasury if > 0 - Fixed to return same type in both branches
    (if (> fee u0)
      (begin
        (print {
          event: "token-transfer-initiated",
          project-id: project-id,
          token-type: "STX",
          from: (as-contract tx-sender),
          to: (var-get treasury),
          amount: fee,
          operation: "fee-collection",
          burn-block-height: burn-block-height
        })
        (try! (as-contract (stx-transfer? fee tx-sender (var-get treasury))))
        (print {
          event: "fee-collected",
          project-id: project-id,
          milestone: milestone-num,
          amount: fee,
          treasury: (var-get treasury),
          token-type: "STX",
          fee-percentage: FEE-PERCENT,
          burn-block-height: burn-block-height
        })
        true)  ;; Return true after fee collection
      true)  ;; Return true when no fee

    ;; Log status change
    (print {
      event: "milestone-status-change",
      project-id: project-id,
      milestone: milestone-num,
      previous-status: {
        complete: (get complete milestone),
        released: (get released milestone)
      },
      new-status: {
        complete: (get complete milestone),
        released: true
      },
      burn-block-height: burn-block-height
    })

    (map-set milestones {project-id: project-id, milestone-num: milestone-num}
      (merge milestone {released: true}))
    
    ;; Log contract balance update
    (print {
      event: "contract-balance-updated",
      project-id: project-id,
      operation: "milestone-release",
      previous-balance: contract-balance-before,
      new-balance: (stx-get-balance (as-contract tx-sender)),
      amount-debited: (+ payout fee),
      token-type: "STX",
      burn-block-height: burn-block-height
    })
    
    ;; Log token transfer completion
    (print {
      event: "token-transfer-completed",
      project-id: project-id,
      success: true,
      recipient: (get freelancer project),
      amount: payout,
      operation: "milestone-payment",
      burn-block-height: burn-block-height
    })
    
    ;; Log authorized action
    (print {
      event: "authorized-action",
      action: "release-milestone",
      project-id: project-id,
      milestone: milestone-num,
      actor: tx-sender,
      role: "client",
      burn-block-height: burn-block-height
    })
    
    (print {
      event: "milestone-released",
      project-id: project-id,
      milestone: milestone-num,
      amount: amount,
      payout: payout,
      fee: fee,
      token: "STX",
      burn-block-height: burn-block-height
    })
    
    (ok payout)))

;; Client releases sBTC payment for completed milestone
(define-public (release-milestone-sbtc (project-id uint) (milestone-num uint) (sbtc-token <sip010-ft-trait>))
  (let (
    (project (unwrap! (map-get? projects project-id) 
      (log-error-err ERR-PROJECT-NOT-FOUND "release-sbtc: project not found")))
    (milestone (unwrap! (map-get? milestones {project-id: project-id, milestone-num: milestone-num}) 
      (log-error-err ERR-INVALID-MILESTONE "release-sbtc: invalid milestone")))
    (amount (get amount milestone))
    (fee (/ (* amount FEE-PERCENT) u10000))
    (payout (- amount fee))
    (completed-count (count-completed-milestones project-id))
    (released-count (count-released-milestones project-id))
    (total-milestones (get num-milestones project))
    (contract-addr (as-contract tx-sender))
    (balance-before (unwrap! (contract-call? sbtc-token get-balance contract-addr) 
      (log-error-err ERR-INSUFFICIENT_BALANCE "release-sbtc: balance check failed")))
  )
    (asserts! (is-eq tx-sender (get client project)) 
      (log-error-err ERR-NOT-CLIENT "release-sbtc: not client"))
    (asserts! (valid-milestone milestone-num) 
      (log-error-err ERR-INVALID-MILESTONE "release-sbtc: invalid milestone"))
    (asserts! (not (get refunded project)) 
      (log-error-err ERR-ALREADY-REFUNDED "release-sbtc: project refunded"))
    (asserts! (is-eq (get token-type project) TOKEN-SBTC) 
      (log-error-err ERR-INVALID-TOKEN "release-sbtc: wrong token type"))
    (asserts! (> amount u0) 
      (log-error-err ERR-INVALID-AMOUNT "release-sbtc: zero amount"))
    (asserts! (get complete milestone) 
      (log-error-err ERR-NOT-COMPLETE "release-sbtc: milestone not complete"))
    (asserts! (not (get released milestone)) 
      (log-error-err ERR-ALREADY-RELEASED "release-sbtc: already released"))

    ;; Log pre-release state
    (print {
      event: "payment-initiated",
      project-id: project-id,
      milestone: milestone-num,
      amount: amount,
      fee: fee,
      payout: payout,
      completed-milestones: completed-count,
      released-milestones: released-count,
      total-milestones: total-milestones,
      project-progress: (/ (* completed-count u100) total-milestones),
      token-type: "sBTC",
      burn-block-height: burn-block-height
    })

    ;; Log token transfer initiation
    (print {
      event: "token-transfer-initiated",
      project-id: project-id,
      token-type: "sBTC",
      token-contract: (contract-of sbtc-token),
      from: contract-addr,
      to: (get freelancer project),
      amount: payout,
      operation: "milestone-payment",
      burn-block-height: burn-block-height
    })

    ;; Transfer payout to freelancer
    (try! (as-contract (contract-call? sbtc-token transfer payout tx-sender (get freelancer project) none)))
    
    ;; Transfer fee to treasury if > 0 - Fixed to return same type in both branches
    (if (> fee u0)
      (begin
        (print {
          event: "token-transfer-initiated",
          project-id: project-id,
          token-type: "sBTC",
          token-contract: (contract-of sbtc-token),
          from: contract-addr,
          to: (var-get treasury),
          amount: fee,
          operation: "fee-collection",
          burn-block-height: burn-block-height
        })
        (try! (as-contract (contract-call? sbtc-token transfer fee tx-sender (var-get treasury) none)))
        (print {
          event: "fee-collected",
          project-id: project-id,
          milestone: milestone-num,
          amount: fee,
          treasury: (var-get treasury),
          token-type: "sBTC",
          fee-percentage: FEE-PERCENT,
          burn-block-height: burn-block-height
        })
        true)  ;; Return true after fee collection
      true)  ;; Return true when no fee

    ;; Get balance after
    (let ((balance-after (unwrap! (contract-call? sbtc-token get-balance contract-addr) 
      (log-error-err ERR-INSUFFICIENT_BALANCE "release-sbtc: post-balance check failed"))))
      
      ;; Log status change
      (print {
        event: "milestone-status-change",
        project-id: project-id,
        milestone: milestone-num,
        previous-status: {
          complete: (get complete milestone),
          released: (get released milestone)
        },
        new-status: {
          complete: (get complete milestone),
          released: true
        },
        burn-block-height: burn-block-height
      })

      (map-set milestones {project-id: project-id, milestone-num: milestone-num}
        (merge milestone {released: true}))
      
      ;; Log contract balance update
      (print {
        event: "contract-balance-updated",
        project-id: project-id,
        operation: "milestone-release",
        previous-balance: balance-before,
        new-balance: balance-after,
        amount-debited: (+ payout fee),
        token-type: "sBTC",
        token-contract: (contract-of sbtc-token),
        burn-block-height: burn-block-height
      })
    )

    ;; Log token transfer completion
    (print {
      event: "token-transfer-completed",
      project-id: project-id,
      success: true,
      recipient: (get freelancer project),
      amount: payout,
      operation: "milestone-payment",
      token-type: "sBTC",
      burn-block-height: burn-block-height
    })
    
    ;; Log authorized action
    (print {
      event: "authorized-action",
      action: "release-milestone",
      project-id: project-id,
      milestone: milestone-num,
      actor: tx-sender,
      role: "client",
      burn-block-height: burn-block-height,
      token-type: "sBTC"
    })
    
    (print {
      event: "milestone-released",
      project-id: project-id,
      milestone: milestone-num,
      amount: amount,
      payout: payout,
      fee: fee,
      token: "sBTC",
      burn-block-height: burn-block-height
    })
    
    (ok payout)))

;; ======================== REFUND FUNCTIONS ========================

;; Helper to check if any milestone is complete or released
(define-private (has-activity (project-id uint) (num-milestones uint))
  (or (or (is-milestone-active project-id u1)
          (is-milestone-active project-id u2))
      (or (is-milestone-active project-id u3)
          (is-milestone-active project-id u4))))

(define-private (is-milestone-active (project-id uint) (milestone-num uint))
  (match (map-get? milestones {project-id: project-id, milestone-num: milestone-num})
    m (or (get complete m) (get released m))
    false))

;; Request full refund STX (only if nothing completed or released)
(define-public (request-full-refund-stx (project-id uint))
  (let (
    (project (unwrap! (map-get? projects project-id) 
      (log-error-err ERR-PROJECT-NOT-FOUND "refund-stx: project not found")))
    (contract-balance-before (stx-get-balance (as-contract tx-sender)))
  )
    (asserts! (is-eq tx-sender (get client project)) 
      (log-error-err ERR-NOT-CLIENT "refund-stx: not client"))
    (asserts! (not (get refunded project)) 
      (log-error-err ERR-ALREADY-REFUNDED "refund-stx: already refunded"))
    (asserts! (is-eq (get token-type project) TOKEN-STX) 
      (log-error-err ERR-INVALID-TOKEN "refund-stx: wrong token type"))
    (asserts! (not (has-activity project-id (get num-milestones project))) 
      (log-error-err ERR-REFUND-NOT-ALLOWED "refund-stx: project has activity"))

    (let ((total (get total-amount project)))
      ;; Log timeout check
      (print {
        event: "timeout-check",
        project-id: project-id,
        created-at: (get created-at project),
        current-block: burn-block-height,
        blocks-elapsed: (- burn-block-height (get created-at project)),
        timeout-threshold: REFUND-TIMEOUT,
        emergency-refund-eligible: (>= (- burn-block-height (get created-at project)) REFUND-TIMEOUT),
        refund-type: "full-refund",
        burn-block-height: burn-block-height
      })

      ;; Log project state change
      (print {
        event: "project-state-change",
        project-id: project-id,
        from-state: (get current-state project),
        to-state: "refunded",
        trigger: "full-refund",
        actor: tx-sender,
        burn-block-height: burn-block-height
      })

      (try! (as-contract (stx-transfer? total tx-sender (get client project))))
      (map-set projects project-id 
        (merge project {refunded: true, current-state: "refunded"}))
      
      ;; Log contract balance update
      (print {
        event: "contract-balance-updated",
        project-id: project-id,
        operation: "full-refund",
        previous-balance: contract-balance-before,
        new-balance: (stx-get-balance (as-contract tx-sender)),
        amount-refunded: total,
        token-type: "STX",
        burn-block-height: burn-block-height
      })
      
      ;; Log project closed
      (print {
        event: "project-closed",
        project-id: project-id,
        reason: "refunded",
        final-status: "refunded",
        total-refunded: total,
        client: (get client project),
        burn-block-height: burn-block-height
      })
      
      (print {
        event: "full-refund",
        project-id: project-id,
        amount: total,
        client: (get client project),
        token: "STX",
        burn-block-height: burn-block-height
      })
      (ok total))))

;; Request full refund sBTC
(define-public (request-full-refund-sbtc (project-id uint) (sbtc-token <sip010-ft-trait>))
  (let (
    (project (unwrap! (map-get? projects project-id) 
      (log-error-err ERR-PROJECT-NOT-FOUND "refund-sbtc: project not found")))
    (contract-addr (as-contract tx-sender))
    (balance-before (unwrap! (contract-call? sbtc-token get-balance contract-addr) 
      (log-error-err ERR-INSUFFICIENT_BALANCE "refund-sbtc: balance check failed")))
  )
    (asserts! (is-eq tx-sender (get client project)) 
      (log-error-err ERR-NOT-CLIENT "refund-sbtc: not client"))
    (asserts! (not (get refunded project)) 
      (log-error-err ERR-ALREADY-REFUNDED "refund-sbtc: already refunded"))
    (asserts! (is-eq (get token-type project) TOKEN-SBTC) 
      (log-error-err ERR-INVALID-TOKEN "refund-sbtc: wrong token type"))
    (asserts! (not (has-activity project-id (get num-milestones project))) 
      (log-error-err ERR-REFUND-NOT-ALLOWED "refund-sbtc: project has activity"))

    (let ((total (get total-amount project)))
      ;; Log timeout check
      (print {
        event: "timeout-check",
        project-id: project-id,
        created-at: (get created-at project),
        current-block: burn-block-height,
        blocks-elapsed: (- burn-block-height (get created-at project)),
        timeout-threshold: REFUND-TIMEOUT,
        emergency-refund-eligible: (>= (- burn-block-height (get created-at project)) REFUND-TIMEOUT),
        refund-type: "full-refund",
        token-type: "sBTC",
        burn-block-height: burn-block-height
      })

      ;; Log project state change
      (print {
        event: "project-state-change",
        project-id: project-id,
        from-state: (get current-state project),
        to-state: "refunded",
        trigger: "full-refund",
        actor: tx-sender,
        token-type: "sBTC",
        burn-block-height: burn-block-height
      })

      ;; Log token transfer initiation
      (print {
        event: "token-transfer-initiated",
        project-id: project-id,
        token-type: "sBTC",
        token-contract: (contract-of sbtc-token),
        from: contract-addr,
        to: (get client project),
        amount: total,
        operation: "full-refund",
        burn-block-height: burn-block-height
      })

      (try! (as-contract (contract-call? sbtc-token transfer total tx-sender (get client project) none)))
      
      ;; Get balance after
      (let ((balance-after (unwrap! (contract-call? sbtc-token get-balance contract-addr) 
        (log-error-err ERR-INSUFFICIENT_BALANCE "refund-sbtc: post-balance check failed"))))
        
        (map-set projects project-id 
          (merge project {refunded: true, current-state: "refunded"}))
        
        ;; Log contract balance update
        (print {
          event: "contract-balance-updated",
          project-id: project-id,
          operation: "full-refund",
          previous-balance: balance-before,
          new-balance: balance-after,
          amount-refunded: total,
          token-type: "sBTC",
          token-contract: (contract-of sbtc-token),
          burn-block-height: burn-block-height
        })
      )
      
      ;; Log token transfer completion
      (print {
        event: "token-transfer-completed",
        project-id: project-id,
        success: true,
        recipient: (get client project),
        amount: total,
        operation: "full-refund",
        token-type: "sBTC",
        burn-block-height: burn-block-height
      })
      
      ;; Log project closed
      (print {
        event: "project-closed",
        project-id: project-id,
        reason: "refunded",
        final-status: "refunded",
        total-refunded: total,
        client: (get client project),
        token-type: "sBTC",
        burn-block-height: burn-block-height
      })
      
      (print {
        event: "full-refund",
        project-id: project-id,
        amount: total,
        client: (get client project),
        token: "sBTC",
        burn-block-height: burn-block-height
      })
      (ok total))))

;; Calculate released amount
(define-private (calc-released (project-id uint))
  (+ (get-milestone-released project-id u1)
     (+ (get-milestone-released project-id u2)
        (+ (get-milestone-released project-id u3)
           (get-milestone-released project-id u4)))))

(define-private (get-milestone-released (project-id uint) (milestone-num uint))
  (match (map-get? milestones {project-id: project-id, milestone-num: milestone-num})
    m (if (get released m) (get amount m) u0)
    u0))

;; Emergency refund STX after timeout
(define-public (emergency-refund-stx (project-id uint))
  (let (
    (project (unwrap! (map-get? projects project-id) 
      (log-error-err ERR-PROJECT-NOT-FOUND "emergency-stx: project not found")))
    (contract-balance-before (stx-get-balance (as-contract tx-sender)))
    (blocks-elapsed (- burn-block-height (get created-at project)))
  )
    (asserts! (is-eq tx-sender (get client project)) 
      (log-error-err ERR-NOT-CLIENT "emergency-stx: not client"))
    (asserts! (not (get refunded project)) 
      (log-error-err ERR-ALREADY-REFUNDED "emergency-stx: already refunded"))
    (asserts! (is-eq (get token-type project) TOKEN-STX) 
      (log-error-err ERR-INVALID-TOKEN "emergency-stx: wrong token type"))
    (asserts! (>= blocks-elapsed REFUND-TIMEOUT) 
      (log-error-err ERR-REFUND-NOT-ALLOWED "emergency-stx: timeout not reached"))

    ;; Log timeout check
    (print {
      event: "timeout-check",
      project-id: project-id,
      created-at: (get created-at project),
      current-block: burn-block-height,
      blocks-elapsed: blocks-elapsed,
      timeout-threshold: REFUND-TIMEOUT,
      emergency-refund-eligible: true,
      refund-type: "emergency-refund",
      burn-block-height: burn-block-height
    })

    (let (
      (total (get total-amount project))
      (released-total (calc-released project-id))
      (refund-amount (- total released-total))
    )
      (asserts! (> refund-amount u0) 
        (log-error-err ERR-REFUND-NOT-ALLOWED "emergency-stx: nothing to refund"))

      ;; Log project state change
      (print {
        event: "project-state-change",
        project-id: project-id,
        from-state: (get current-state project),
        to-state: "refunded",
        trigger: "emergency-refund",
        actor: tx-sender,
        refund-amount: refund-amount,
        released-amount: released-total,
        burn-block-height: burn-block-height
      })
      
      (try! (as-contract (stx-transfer? refund-amount tx-sender (get client project))))
      (map-set projects project-id 
        (merge project {refunded: true, current-state: "refunded"}))
      
      ;; Log contract balance update
      (print {
        event: "contract-balance-updated",
        project-id: project-id,
        operation: "emergency-refund",
        previous-balance: contract-balance-before,
        new-balance: (stx-get-balance (as-contract tx-sender)),
        amount-refunded: refund-amount,
        released-amount: released-total,
        token-type: "STX",
        burn-block-height: burn-block-height
      })
      
      ;; Log project closed
      (print {
        event: "project-closed",
        project-id: project-id,
        reason: "emergency-refund",
        final-status: "refunded",
        total-refunded: refund-amount,
        total-released: released-total,
        client: (get client project),
        burn-block-height: burn-block-height
      })
      
      (print {
        event: "emergency-refund",
        project-id: project-id,
        refund-amount: refund-amount,
        released-amount: released-total,
        client: (get client project),
        token: "STX",
        burn-block-height: burn-block-height
      })
      (ok refund-amount))))

;; Emergency refund sBTC after timeout
(define-public (emergency-refund-sbtc (project-id uint) (sbtc-token <sip010-ft-trait>))
  (let (
    (project (unwrap! (map-get? projects project-id) 
      (log-error-err ERR-PROJECT-NOT-FOUND "emergency-sbtc: project not found")))
    (contract-addr (as-contract tx-sender))
    (balance-before (unwrap! (contract-call? sbtc-token get-balance contract-addr) 
      (log-error-err ERR-INSUFFICIENT_BALANCE "emergency-sbtc: balance check failed")))
    (blocks-elapsed (- burn-block-height (get created-at project)))
  )
    (asserts! (is-eq tx-sender (get client project)) 
      (log-error-err ERR-NOT-CLIENT "emergency-sbtc: not client"))
    (asserts! (not (get refunded project)) 
      (log-error-err ERR-ALREADY-REFUNDED "emergency-sbtc: already refunded"))
    (asserts! (is-eq (get token-type project) TOKEN-SBTC) 
      (log-error-err ERR-INVALID-TOKEN "emergency-sbtc: wrong token type"))
    (asserts! (>= blocks-elapsed REFUND-TIMEOUT) 
      (log-error-err ERR-REFUND-NOT-ALLOWED "emergency-sbtc: timeout not reached"))

    ;; Log timeout check
    (print {
      event: "timeout-check",
      project-id: project-id,
      created-at: (get created-at project),
      current-block: burn-block-height,
      blocks-elapsed: blocks-elapsed,
      timeout-threshold: REFUND-TIMEOUT,
      emergency-refund-eligible: true,
      refund-type: "emergency-refund",
      token-type: "sBTC",
      burn-block-height: burn-block-height
    })

    (let (
      (total (get total-amount project))
      (released-total (calc-released project-id))
      (refund-amount (- total released-total))
    )
      (asserts! (> refund-amount u0) 
        (log-error-err ERR-REFUND-NOT-ALLOWED "emergency-sbtc: nothing to refund"))

      ;; Log project state change
      (print {
        event: "project-state-change",
        project-id: project-id,
        from-state: (get current-state project),
        to-state: "refunded",
        trigger: "emergency-refund",
        actor: tx-sender,
        refund-amount: refund-amount,
        released-amount: released-total,
        token-type: "sBTC",
        burn-block-height: burn-block-height
      })

      ;; Log token transfer initiation
      (print {
        event: "token-transfer-initiated",
        project-id: project-id,
        token-type: "sBTC",
        token-contract: (contract-of sbtc-token),
        from: contract-addr,
        to: (get client project),
        amount: refund-amount,
        operation: "emergency-refund",
        burn-block-height: burn-block-height
      })
      
      (try! (as-contract (contract-call? sbtc-token transfer refund-amount tx-sender (get client project) none)))
      
      ;; Get balance after
      (let ((balance-after (unwrap! (contract-call? sbtc-token get-balance contract-addr) 
        (log-error-err ERR-INSUFFICIENT_BALANCE "emergency-sbtc: post-balance check failed"))))
        
        (map-set projects project-id 
          (merge project {refunded: true, current-state: "refunded"}))
        
        ;; Log contract balance update
        (print {
          event: "contract-balance-updated",
          project-id: project-id,
          operation: "emergency-refund",
          previous-balance: balance-before,
          new-balance: balance-after,
          amount-refunded: refund-amount,
          released-amount: released-total,
          token-type: "sBTC",
          token-contract: (contract-of sbtc-token),
          burn-block-height: burn-block-height
        })
      )
      
      ;; Log token transfer completion
      (print {
        event: "token-transfer-completed",
        project-id: project-id,
        success: true,
        recipient: (get client project),
        amount: refund-amount,
        operation: "emergency-refund",
        token-type: "sBTC",
        burn-block-height: burn-block-height
      })
      
      ;; Log project closed
      (print {
        event: "project-closed",
        project-id: project-id,
        reason: "emergency-refund",
        final-status: "refunded",
        total-refunded: refund-amount,
        total-released: released-total,
        client: (get client project),
        token-type: "sBTC",
        burn-block-height: burn-block-height
      })
      
      (print {
        event: "emergency-refund",
        project-id: project-id,
        refund-amount: refund-amount,
        released-amount: released-total,
        client: (get client project),
        token: "sBTC",
        burn-block-height: burn-block-height
      })
      (ok refund-amount))))

;; ======================== READ-ONLY FUNCTIONS ========================

(define-read-only (get-project (id uint))
  (map-get? projects id))

(define-read-only (get-milestone (project-id uint) (milestone-num uint))
  (map-get? milestones {project-id: project-id, milestone-num: milestone-num}))

(define-read-only (get-project-count)
  (var-get project-counter))

(define-read-only (get-contract-balance-stx)
  (stx-get-balance (as-contract tx-sender)))

(define-read-only (get-refundable (id uint))
  (match (map-get? projects id)
    project (if (get refunded project)
      (ok u0)
      (ok (- (get total-amount project) (calc-released id))))
    (err ERR-PROJECT-NOT-FOUND)))

(define-read-only (get-treasury)
  (var-get treasury))

(define-read-only (get-contract-owner)
  (var-get contract-owner))

(define-read-only (get-token-name (token-type uint))
  (if (is-eq token-type TOKEN-STX)
    (ok "STX")
    (if (is-eq token-type TOKEN-SBTC)
      (ok "sBTC")
      (err ERR-INVALID-TOKEN))))

(define-read-only (get-project-progress (project-id uint))
  (match (map-get? projects project-id)
    project (ok {
      total-milestones: (get num-milestones project),
      completed-milestones: (count-completed-milestones project-id),
      released-milestones: (count-released-milestones project-id),
      total-amount: (get total-amount project),
      released-amount: (calc-released project-id),
      refunded: (get refunded project),
      current-state: (get current-state project)
    })
    (err ERR-PROJECT-NOT-FOUND)))
