;; Flowback - Automated Return/Refund System
;; A smart contract for handling automated returns and refunds on Stacks

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-processed (err u102))
(define-constant err-insufficient-funds (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-expired (err u106))
(define-constant err-invalid-status (err u107))

;; Status constants
(define-constant status-pending u0)
(define-constant status-approved u1)
(define-constant status-rejected u2)
(define-constant status-processed u3)

;; Data Variables
(define-data-var contract-balance uint u0)
(define-data-var next-request-id uint u1)
(define-data-var refund-window uint u604800) ;; 7 days in seconds

;; Data Maps
(define-map refund-requests 
  uint 
  {
    requester: principal,
    merchant: principal,
    amount: uint,
    reason: (string-ascii 256),
    timestamp: uint,
    expiry: uint,
    status: uint,
    auto-approve: bool
  })

(define-map merchant-settings
  principal
  {
    auto-approve-limit: uint,
    refund-percentage: uint,
    is-active: bool
  })

(define-map user-refund-history
  {user: principal, merchant: principal}
  {total-refunded: uint, request-count: uint})

;; Authorization map for merchants to set delegates
(define-map merchant-delegates
  {merchant: principal, delegate: principal}
  bool)

;; Public Functions

;; Initialize merchant settings
(define-public (register-merchant (auto-approve-limit uint) (refund-percentage uint))
  (begin
    (asserts! (<= refund-percentage u100) err-invalid-amount)
    (ok (map-set merchant-settings tx-sender {
      auto-approve-limit: auto-approve-limit,
      refund-percentage: refund-percentage,
      is-active: true
    }))))

;; Submit a refund request
(define-public (submit-refund-request 
    (merchant principal) 
    (amount uint) 
    (reason (string-ascii 256)))
  (let (
    (request-id (var-get next-request-id))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1))))
    (expiry-time (+ current-time (var-get refund-window)))
    (merchant-config (default-to {auto-approve-limit: u0, refund-percentage: u100, is-active: false}
                     (map-get? merchant-settings merchant)))
    (should-auto-approve (and 
                         (get is-active merchant-config)
                         (<= amount (get auto-approve-limit merchant-config)))))
    
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (get is-active merchant-config) err-unauthorized)
    
    (map-set refund-requests request-id {
      requester: tx-sender,
      merchant: merchant,
      amount: amount,
      reason: reason,
      timestamp: current-time,
      expiry: expiry-time,
      status: (if should-auto-approve status-approved status-pending),
      auto-approve: should-auto-approve
    })
    
    (var-set next-request-id (+ request-id u1))
    
    ;; If auto-approved, process immediately
    (if should-auto-approve
      (match (process-refund request-id)
        success (ok request-id)
        error (err error))
      (ok request-id))))

;; Process a refund (internal function made public for auto-processing)
(define-public (process-refund (request-id uint))
  (let (
    (request (unwrap! (map-get? refund-requests request-id) err-not-found))
    (merchant-config (unwrap! (map-get? merchant-settings (get merchant request)) err-not-found))
    (refund-amount (/ (* (get amount request) (get refund-percentage merchant-config)) u100)))
    
    (asserts! (is-eq (get status request) status-approved) err-invalid-status)
    (asserts! (>= (var-get contract-balance) refund-amount) err-insufficient-funds)
    
    ;; Update contract balance
    (var-set contract-balance (- (var-get contract-balance) refund-amount))
    
    ;; Update request status
    (map-set refund-requests request-id 
      (merge request {status: status-processed}))
    
    ;; Update user history
    (let ((history-key {user: (get requester request), merchant: (get merchant request)})
          (current-history (default-to {total-refunded: u0, request-count: u0}
                           (map-get? user-refund-history history-key))))
      (map-set user-refund-history history-key {
        total-refunded: (+ (get total-refunded current-history) refund-amount),
        request-count: (+ (get request-count current-history) u1)
      }))
    
    ;; Transfer refund to requester
    (as-contract (stx-transfer? refund-amount tx-sender (get requester request)))))

;; Merchant or delegate approves/rejects a refund request
(define-public (review-refund-request (request-id uint) (approve bool))
  (let (
    (request (unwrap! (map-get? refund-requests request-id) err-not-found))
    (current-time (unwrap-panic (get-block-info? time (- block-height u1)))))
    
    (asserts! (or 
              (is-eq tx-sender (get merchant request))
              (default-to false (map-get? merchant-delegates 
                                         {merchant: (get merchant request), delegate: tx-sender})))
              err-unauthorized)
    (asserts! (is-eq (get status request) status-pending) err-already-processed)
    (asserts! (< current-time (get expiry request)) err-expired)
    
    (map-set refund-requests request-id 
      (merge request {status: (if approve status-approved status-rejected)}))
    
    ;; If approved, process the refund
    (if approve
      (process-refund request-id)
      (ok true))))

;; Add funds to contract (for merchants to deposit refund reserves)
(define-public (deposit-funds (amount uint))
  (begin
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set contract-balance (+ (var-get contract-balance) amount))
    (ok true)))

;; Merchant delegates authority to another principal
(define-public (set-delegate (delegate principal) (authorized bool))
  (ok (map-set merchant-delegates {merchant: tx-sender, delegate: delegate} authorized)))

;; Update merchant settings
(define-public (update-merchant-settings 
    (auto-approve-limit uint) 
    (refund-percentage uint)
    (is-active bool))
  (begin
    (asserts! (<= refund-percentage u100) err-invalid-amount)
    (ok (map-set merchant-settings tx-sender {
      auto-approve-limit: auto-approve-limit,
      refund-percentage: refund-percentage,
      is-active: is-active
    }))))

;; Owner functions
(define-public (set-refund-window (new-window uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (var-set refund-window new-window))))

(define-public (emergency-withdraw (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= amount (var-get contract-balance)) err-insufficient-funds)
    (var-set contract-balance (- (var-get contract-balance) amount))
    (as-contract (stx-transfer? amount tx-sender contract-owner))))

;; Read-only functions

(define-read-only (get-refund-request (request-id uint))
  (map-get? refund-requests request-id))

(define-read-only (get-merchant-settings (merchant principal))
  (map-get? merchant-settings merchant))

(define-read-only (get-user-history (user principal) (merchant principal))
  (map-get? user-refund-history {user: user, merchant: merchant}))

(define-read-only (get-contract-balance)
  (var-get contract-balance))

(define-read-only (get-refund-window)
  (var-get refund-window))

(define-read-only (is-delegate (merchant principal) (delegate principal))
  (default-to false (map-get? merchant-delegates {merchant: merchant, delegate: delegate})))

(define-read-only (get-next-request-id)
  (var-get next-request-id))

;; Check if a request has expired
(define-read-only (is-request-expired (request-id uint))
  (match (map-get? refund-requests request-id)
    request (let ((current-time (unwrap-panic (get-block-info? time (- block-height u1)))))
              (> current-time (get expiry request)))
    false))

;; Get pending requests for a merchant (helper function)
(define-read-only (get-request-status (request-id uint))
  (match (map-get? refund-requests request-id)
    request (get status request)
    u404)) ;; Not found indicator