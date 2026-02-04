;; Solar Microgrid Subscription System
;; A decentralized platform for managing solar microgrid subscriptions and energy credit micro-payments

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-amount (err u103))
(define-constant err-insufficient-credits (err u104))
(define-constant err-already-exists (err u105))
(define-constant err-invalid-plan (err u106))
(define-constant err-subscription-expired (err u107))
(define-constant err-grid-suspended (err u108))
(define-constant err-invalid-upgrade (err u109))
(define-constant err-payment-failed (err u110))
(define-constant err-no-active-subscription (err u111))
(define-constant err-grace-period-expired (err u112))
(define-constant err-below-minimum (err u113))

;; Subscription plan tier constants
(define-constant plan-basic u1)
(define-constant plan-standard u2)
(define-constant plan-premium u3)

;; Time constants (in blocks, ~10 minutes per block)
(define-constant blocks-per-day u144)
(define-constant blocks-per-month u4320) ;; 30 days
(define-constant grace-period-blocks u720) ;; 5 days

;; Data Variables
(define-data-var grid-operator principal contract-owner)
(define-data-var secondary-operator (optional principal) none)
(define-data-var energy-price-per-kwh uint u1000000) ;; 1 STX per kWh (in micro-STX)
(define-data-var grid-active bool true)
(define-data-var total-revenue uint u0)
(define-data-var total-subscribers uint u0)
(define-data-var emergency-mode bool false)

;; Plan pricing (in micro-STX)
(define-data-var basic-plan-price uint u50000000) ;; 50 STX
(define-data-var standard-plan-price uint u120000000) ;; 120 STX
(define-data-var premium-plan-price uint u200000000) ;; 200 STX

;; Plan energy allocations (in kWh * 1000 for precision)
(define-data-var basic-plan-energy uint u100000) ;; 100 kWh
(define-data-var standard-plan-energy uint u300000) ;; 300 kWh
(define-data-var premium-plan-energy uint u600000) ;; 600 kWh

;; Maximum rollover percentages
(define-data-var max-rollover-percentage uint u20) ;; 20% of plan allocation

;; Data Maps
(define-map subscriptions
  principal
  {
    plan-tier: uint,
    energy-credits: uint,
    subscription-start: uint,
    subscription-end: uint,
    last-consumption: uint,
    total-consumed: uint,
    status: (string-ascii 20),
    rollover-credits: uint,
    pending-downgrade: (optional uint)
  }
)

(define-map consumption-history
  { subscriber: principal, timestamp: uint }
  {
    amount-kwh: uint,
    cost: uint,
    meter-reading: uint
  }
)

(define-map payment-records
  { subscriber: principal, payment-id: uint }
  {
    amount: uint,
    timestamp: uint,
    payment-type: (string-ascii 20)
  }
)

(define-map subscriber-payment-counter principal uint)

(define-map operator-permissions principal bool)

;; Private Functions

(define-private (is-operator (caller principal))
  (or
    (is-eq caller (var-get grid-operator))
    (match (var-get secondary-operator)
      operator (is-eq caller operator)
      false
    )
    (default-to false (map-get? operator-permissions caller))
  )
)

(define-private (calculate-plan-price (plan-tier uint))
  (if (is-eq plan-tier plan-basic)
    (var-get basic-plan-price)
    (if (is-eq plan-tier plan-standard)
      (var-get standard-plan-price)
      (if (is-eq plan-tier plan-premium)
        (var-get premium-plan-price)
        u0
      )
    )
  )
)

(define-private (calculate-plan-energy (plan-tier uint))
  (if (is-eq plan-tier plan-basic)
    (var-get basic-plan-energy)
    (if (is-eq plan-tier plan-standard)
      (var-get standard-plan-energy)
      (if (is-eq plan-tier plan-premium)
        (var-get premium-plan-energy)
        u0
      )
    )
  )
)

(define-private (is-subscription-active (subscriber principal))
  (match (map-get? subscriptions subscriber)
    subscription
      (and
        (< stacks-block-height (get subscription-end subscription))
        (is-eq (get status subscription) "active")
      )
    false
  )
)

(define-private (is-within-grace-period (subscriber principal))
  (match (map-get? subscriptions subscriber)
    subscription
      (let
        (
          (expiry (get subscription-end subscription))
          (grace-end (+ expiry grace-period-blocks))
        )
        (and
          (>= stacks-block-height expiry)
          (< stacks-block-height grace-end)
        )
      )
    false
  )
)

(define-private (calculate-consumption-cost (kwh-amount uint))
  (/ (* kwh-amount (var-get energy-price-per-kwh)) u1000)
)

(define-private (record-payment (subscriber principal) (amount uint) (payment-type (string-ascii 20)))
  (let
    (
      (current-counter (default-to u0 (map-get? subscriber-payment-counter subscriber)))
      (new-counter (+ current-counter u1))
    )
    (map-set payment-records
      { subscriber: subscriber, payment-id: new-counter }
      {
        amount: amount,
        timestamp: stacks-block-height,
        payment-type: payment-type
      }
    )
    (map-set subscriber-payment-counter subscriber new-counter)
    (ok true)
  )
)

;; Public Functions - Subscriber Operations

(define-public (subscribe-to-plan (plan-tier uint))
  (let
    (
      (subscriber tx-sender)
      (plan-price (calculate-plan-price plan-tier))
      (plan-energy (calculate-plan-energy plan-tier))
      (existing-sub (map-get? subscriptions subscriber))
    )
    (asserts! (var-get grid-active) err-grid-suspended)
    (asserts! (not (var-get emergency-mode)) err-grid-suspended)
    (asserts! (or (is-eq plan-tier plan-basic) (is-eq plan-tier plan-standard) (is-eq plan-tier plan-premium)) err-invalid-plan)
    (asserts! (> plan-price u0) err-invalid-plan)
    (asserts! (is-none existing-sub) err-already-exists)
    
    ;; Transfer payment
    (try! (stx-transfer? plan-price subscriber (as-contract tx-sender)))
    
    ;; Create subscription
    (map-set subscriptions
      subscriber
      {
        plan-tier: plan-tier,
        energy-credits: plan-energy,
        subscription-start: stacks-block-height,
        subscription-end: (+ stacks-block-height blocks-per-month),
        last-consumption: stacks-block-height,
        total-consumed: u0,
        status: "active",
        rollover-credits: u0,
        pending-downgrade: none
      }
    )
    
    ;; Update counters and record payment
    (var-set total-revenue (+ (var-get total-revenue) plan-price))
    (var-set total-subscribers (+ (var-get total-subscribers) u1))
    (unwrap-panic (record-payment subscriber plan-price "subscription"))
    
    (ok true)
  )
)

(define-public (consume-energy (kwh-amount uint) (meter-reading uint))
  (let
    (
      (subscriber tx-sender)
      (subscription (unwrap! (map-get? subscriptions subscriber) err-not-found))
      (current-credits (get energy-credits subscription))
      (kwh-milli (+ (* kwh-amount u1000) meter-reading)) ;; Convert to milli-kWh for precision
    )
    (asserts! (var-get grid-active) err-grid-suspended)
    (asserts! (or (is-subscription-active subscriber) (is-within-grace-period subscriber)) err-subscription-expired)
    (asserts! (> kwh-amount u0) err-invalid-amount)
    (asserts! (>= current-credits kwh-milli) err-insufficient-credits)
    
    ;; Deduct energy credits
    (map-set subscriptions
      subscriber
      (merge subscription {
        energy-credits: (- current-credits kwh-milli),
        last-consumption: stacks-block-height,
        total-consumed: (+ (get total-consumed subscription) kwh-milli)
      })
    )
    
    ;; Record consumption history
    (map-set consumption-history
      { subscriber: subscriber, timestamp: stacks-block-height }
      {
        amount-kwh: kwh-milli,
        cost: (calculate-consumption-cost kwh-milli),
        meter-reading: meter-reading
      }
    )
    
    (ok true)
  )
)

(define-public (top-up-energy (kwh-amount uint))
  (let
    (
      (subscriber tx-sender)
      (subscription (unwrap! (map-get? subscriptions subscriber) err-not-found))
      (kwh-milli (* kwh-amount u1000))
      (top-up-cost (calculate-consumption-cost kwh-milli))
    )
    (asserts! (var-get grid-active) err-grid-suspended)
    (asserts! (> kwh-amount u0) err-invalid-amount)
    (asserts! (or (is-subscription-active subscriber) (is-within-grace-period subscriber)) err-subscription-expired)
    
    ;; Transfer payment
    (try! (stx-transfer? top-up-cost subscriber (as-contract tx-sender)))
    
    ;; Add energy credits
    (map-set subscriptions
      subscriber
      (merge subscription {
        energy-credits: (+ (get energy-credits subscription) kwh-milli)
      })
    )
    
    ;; Update revenue and record payment
    (var-set total-revenue (+ (var-get total-revenue) top-up-cost))
    (unwrap-panic (record-payment subscriber top-up-cost "top-up"))
    
    (ok true)
  )
)

(define-public (renew-subscription)
  (let
    (
      (subscriber tx-sender)
      (subscription (unwrap! (map-get? subscriptions subscriber) err-not-found))
      (plan-tier (get plan-tier subscription))
      (plan-price (calculate-plan-price plan-tier))
      (plan-energy (calculate-plan-energy plan-tier))
      (current-credits (get energy-credits subscription))
      (rollover-credits (get rollover-credits subscription))
      (max-rollover (/ (* plan-energy (var-get max-rollover-percentage)) u100))
      (actual-rollover (if (> current-credits max-rollover) max-rollover current-credits))
    )
    (asserts! (var-get grid-active) err-grid-suspended)
    (asserts! (>= stacks-block-height (get subscription-end subscription)) err-unauthorized)
    
    ;; Transfer payment
    (try! (stx-transfer? plan-price subscriber (as-contract tx-sender)))
    
    ;; Renew subscription with rollover
    (map-set subscriptions
      subscriber
      (merge subscription {
        energy-credits: (+ plan-energy actual-rollover),
        subscription-start: stacks-block-height,
        subscription-end: (+ stacks-block-height blocks-per-month),
        status: "active",
        rollover-credits: actual-rollover,
        pending-downgrade: none
      })
    )
    
    ;; Update revenue and record payment
    (var-set total-revenue (+ (var-get total-revenue) plan-price))
    (unwrap-panic (record-payment subscriber plan-price "renewal"))
    
    (ok true)
  )
)

(define-public (upgrade-subscription (new-plan-tier uint))
  (let
    (
      (subscriber tx-sender)
      (subscription (unwrap! (map-get? subscriptions subscriber) err-not-found))
      (current-tier (get plan-tier subscription))
      (current-price (calculate-plan-price current-tier))
      (new-price (calculate-plan-price new-plan-tier))
      (new-energy (calculate-plan-energy new-plan-tier))
      (price-difference (- new-price current-price))
    )
    (asserts! (var-get grid-active) err-grid-suspended)
    (asserts! (is-subscription-active subscriber) err-subscription-expired)
    (asserts! (> new-plan-tier current-tier) err-invalid-upgrade)
    (asserts! (or (is-eq new-plan-tier plan-standard) (is-eq new-plan-tier plan-premium)) err-invalid-plan)
    
    ;; Transfer price difference
    (try! (stx-transfer? price-difference subscriber (as-contract tx-sender)))
    
    ;; Upgrade subscription
    (map-set subscriptions
      subscriber
      (merge subscription {
        plan-tier: new-plan-tier,
        energy-credits: (+ (get energy-credits subscription) (- new-energy (calculate-plan-energy current-tier)))
      })
    )
    
    ;; Update revenue and record payment
    (var-set total-revenue (+ (var-get total-revenue) price-difference))
    (unwrap-panic (record-payment subscriber price-difference "upgrade"))
    
    (ok true)
  )
)

(define-public (downgrade-subscription (new-plan-tier uint))
  (let
    (
      (subscriber tx-sender)
      (subscription (unwrap! (map-get? subscriptions subscriber) err-not-found))
      (current-tier (get plan-tier subscription))
    )
    (asserts! (var-get grid-active) err-grid-suspended)
    (asserts! (is-subscription-active subscriber) err-subscription-expired)
    (asserts! (< new-plan-tier current-tier) err-invalid-upgrade)
    (asserts! (or (is-eq new-plan-tier plan-basic) (is-eq new-plan-tier plan-standard)) err-invalid-plan)
    
    ;; Schedule downgrade for next renewal
    (map-set subscriptions
      subscriber
      (merge subscription {
        pending-downgrade: (some new-plan-tier)
      })
    )
    
    (ok true)
  )
)

(define-public (cancel-subscription)
  (let
    (
      (subscriber tx-sender)
      (subscription (unwrap! (map-get? subscriptions subscriber) err-not-found))
    )
    (asserts! (is-subscription-active subscriber) err-no-active-subscription)
    
    ;; Mark subscription as cancelled
    (map-set subscriptions
      subscriber
      (merge subscription {
        status: "cancelled"
      })
    )
    
    (ok true)
  )
)

;; Public Functions - Grid Operator Operations

(define-public (record-consumption (subscriber principal) (kwh-amount uint) (meter-reading uint))
  (let
    (
      (subscription (unwrap! (map-get? subscriptions subscriber) err-not-found))
      (current-credits (get energy-credits subscription))
      (kwh-milli (* kwh-amount u1000))
    )
    (asserts! (is-operator tx-sender) err-unauthorized)
    (asserts! (var-get grid-active) err-grid-suspended)
    (asserts! (> kwh-amount u0) err-invalid-amount)
    (asserts! (>= current-credits kwh-milli) err-insufficient-credits)
    
    ;; Deduct energy credits
    (map-set subscriptions
      subscriber
      (merge subscription {
        energy-credits: (- current-credits kwh-milli),
        last-consumption: stacks-block-height,
        total-consumed: (+ (get total-consumed subscription) kwh-milli)
      })
    )
    
    ;; Record consumption history
    (map-set consumption-history
      { subscriber: subscriber, timestamp: stacks-block-height }
      {
        amount-kwh: kwh-milli,
        cost: (calculate-consumption-cost kwh-milli),
        meter-reading: meter-reading
      }
    )
    
    (ok true)
  )
)

(define-public (adjust-energy-price (new-price-per-kwh uint))
  (begin
    (asserts! (is-operator tx-sender) err-unauthorized)
    (asserts! (> new-price-per-kwh u0) err-invalid-amount)
    (asserts! (>= new-price-per-kwh u100000) err-below-minimum) ;; Minimum 0.1 STX per kWh
    (var-set energy-price-per-kwh new-price-per-kwh)
    (ok true)
  )
)

(define-public (adjust-plan-pricing (plan-tier uint) (new-price uint) (new-energy uint))
  (begin
    (asserts! (is-operator tx-sender) err-unauthorized)
    (asserts! (> new-price u0) err-invalid-amount)
    (asserts! (> new-energy u0) err-invalid-amount)
    
    (if (is-eq plan-tier plan-basic)
      (begin
        (var-set basic-plan-price new-price)
        (var-set basic-plan-energy new-energy)
        (ok true)
      )
      (if (is-eq plan-tier plan-standard)
        (begin
          (var-set standard-plan-price new-price)
          (var-set standard-plan-energy new-energy)
          (ok true)
        )
        (if (is-eq plan-tier plan-premium)
          (begin
            (var-set premium-plan-price new-price)
            (var-set premium-plan-energy new-energy)
            (ok true)
          )
          err-invalid-plan
        )
      )
    )
  )
)

(define-public (suspend-subscriber (subscriber principal))
  (let
    (
      (subscription (unwrap! (map-get? subscriptions subscriber) err-not-found))
    )
    (asserts! (is-operator tx-sender) err-unauthorized)
    
    (map-set subscriptions
      subscriber
      (merge subscription {
        status: "suspended"
      })
    )
    (ok true)
  )
)

(define-public (reactivate-subscriber (subscriber principal))
  (let
    (
      (subscription (unwrap! (map-get? subscriptions subscriber) err-not-found))
    )
    (asserts! (is-operator tx-sender) err-unauthorized)
    
    (map-set subscriptions
      subscriber
      (merge subscription {
        status: "active"
      })
    )
    (ok true)
  )
)

(define-public (toggle-emergency-mode)
  (begin
    (asserts! (is-operator tx-sender) err-unauthorized)
    (var-set emergency-mode (not (var-get emergency-mode)))
    (ok true)
  )
)

(define-public (toggle-grid-status)
  (begin
    (asserts! (is-operator tx-sender) err-unauthorized)
    (var-set grid-active (not (var-get grid-active)))
    (ok true)
  )
)

(define-public (add-operator (new-operator principal))
  (begin
    (asserts! (is-eq tx-sender (var-get grid-operator)) err-owner-only)
    (map-set operator-permissions new-operator true)
    (ok true)
  )
)

(define-public (remove-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender (var-get grid-operator)) err-owner-only)
    (map-set operator-permissions operator false)
    (ok true)
  )
)

(define-public (set-secondary-operator (operator principal))
  (begin
    (asserts! (is-eq tx-sender (var-get grid-operator)) err-owner-only)
    (var-set secondary-operator (some operator))
    (ok true)
  )
)

(define-public (withdraw-revenue (amount uint))
  (let
    (
      (current-revenue (var-get total-revenue))
    )
    (asserts! (is-eq tx-sender (var-get grid-operator)) err-owner-only)
    (asserts! (<= amount current-revenue) err-invalid-amount)
    
    (try! (as-contract (stx-transfer? amount tx-sender (var-get grid-operator))))
    (var-set total-revenue (- current-revenue amount))
    (ok true)
  )
)

;; Read-only Functions

(define-read-only (get-subscription (subscriber principal))
  (ok (map-get? subscriptions subscriber))
)

(define-read-only (get-energy-credits (subscriber principal))
  (ok (get energy-credits (default-to 
    {
      plan-tier: u0,
      energy-credits: u0,
      subscription-start: u0,
      subscription-end: u0,
      last-consumption: u0,
      total-consumed: u0,
      status: "none",
      rollover-credits: u0,
      pending-downgrade: none
    }
    (map-get? subscriptions subscriber)
  )))
)

(define-read-only (get-consumption-history (subscriber principal) (timestamp uint))
  (ok (map-get? consumption-history { subscriber: subscriber, timestamp: timestamp }))
)

(define-read-only (get-payment-record (subscriber principal) (payment-id uint))
  (ok (map-get? payment-records { subscriber: subscriber, payment-id: payment-id }))
)

(define-read-only (get-grid-status)
  (ok {
    active: (var-get grid-active),
    emergency-mode: (var-get emergency-mode),
    energy-price: (var-get energy-price-per-kwh),
    total-subscribers: (var-get total-subscribers),
    total-revenue: (var-get total-revenue)
  })
)

(define-read-only (get-plan-details (plan-tier uint))
  (ok {
    price: (calculate-plan-price plan-tier),
    energy: (calculate-plan-energy plan-tier)
  })
)

(define-read-only (check-subscription-status (subscriber principal))
  (ok {
    is-active: (is-subscription-active subscriber),
    in-grace-period: (is-within-grace-period subscriber)
  })
)

(define-read-only (get-operator-status (caller principal))
  (ok (is-operator caller))
)

;; title: solar-microgrid
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

