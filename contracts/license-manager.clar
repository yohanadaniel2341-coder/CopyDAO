;; CopyDAO License Manager Contract
;; Manages licensing agreements, payments, and royalty distribution

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_NOT_FOUND (err u201))
(define-constant ERR_ALREADY_EXISTS (err u202))
(define-constant ERR_INVALID_PARAMS (err u203))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u204))
(define-constant ERR_LICENSE_EXPIRED (err u205))
(define-constant ERR_LICENSE_INACTIVE (err u206))
(define-constant ERR_NOT_AUTHORIZED (err u207))
(define-constant ERR_INVALID_LICENSE_TYPE (err u208))

;; License type constants
(define-constant LICENSE_PERSONAL "personal")
(define-constant LICENSE_COMMERCIAL "commercial")
(define-constant LICENSE_EXCLUSIVE "exclusive")
(define-constant LICENSE_ROYALTY "royalty")
(define-constant LICENSE_SUBSCRIPTION "subscription")
(define-constant LICENSE_ONE_TIME "one-time")

;; License status constants
(define-constant STATUS_ACTIVE "active")
(define-constant STATUS_EXPIRED "expired")
(define-constant STATUS_SUSPENDED "suspended")
(define-constant STATUS_CANCELLED "cancelled")
(define-constant STATUS_PENDING "pending")

;; Data variables
(define-data-var next-license-id uint u1)
(define-data-var total-licenses uint u0)
(define-data-var platform-fee-rate uint u250) ;; 2.5% in basis points
(define-data-var platform-treasury principal CONTRACT_OWNER)
(define-data-var min-license-duration uint u144) ;; ~1 day in blocks
(define-data-var max-license-duration uint u52560000) ;; ~100 years in blocks

;; Data maps

;; License templates - reusable license configurations
(define-map license-templates
  { template-id: uint }
  {
    creator: principal,
    template-name: (string-ascii 100),
    license-type: (string-ascii 20),
    base-price: uint,
    duration: uint,
    usage-rights: (list 20 (string-ascii 50)),
    restrictions: (list 10 (string-ascii 100)),
    attribution-required: bool,
    commercial-allowed: bool,
    derivative-allowed: bool,
    resale-allowed: bool,
    territory-restrictions: (string-ascii 200),
    created-at: uint,
    active: bool
  }
)

;; Active licenses
(define-map active-licenses
  { license-id: uint }
  {
    content-id: uint,
    licensor: principal,
    licensee: principal,
    license-type: (string-ascii 20),
    license-template-id: (optional uint),
    purchase-price: uint,
    royalty-rate: uint,
    start-date: uint,
    end-date: uint,
    usage-rights: (list 20 (string-ascii 50)),
    restrictions: (list 10 (string-ascii 100)),
    attribution-required: bool,
    commercial-allowed: bool,
    derivative-allowed: bool,
    max-usage-count: (optional uint),
    current-usage-count: uint,
    status: (string-ascii 20),
    payment-tx: (buff 32),
    created-at: uint
  }
)

;; Payment records and transaction history
(define-map payment-records
  { payment-id: uint }
  {
    license-id: uint,
    payer: principal,
    recipient: principal,
    amount: uint,
    payment-type: (string-ascii 20),
    transaction-hash: (buff 32),
    payment-date: uint,
    royalty-payment: bool,
    platform-fee: uint,
    net-amount: uint
  }
)

;; Royalty agreements
(define-map royalty-agreements
  { content-id: uint, licensee: principal }
  {
    royalty-rate: uint,
    payment-frequency: uint,
    last-payment-date: uint,
    next-payment-date: uint,
    total-revenue: uint,
    total-royalty-paid: uint,
    active: bool,
    auto-renew: bool
  }
)

;; License usage tracking
(define-map license-usage
  { license-id: uint, usage-date: uint }
  {
    usage-type: (string-ascii 50),
    usage-context: (string-ascii 200),
    usage-count: uint,
    revenue-generated: uint,
    reported-by: principal,
    verified: bool
  }
)

;; Content licensing terms (per content item)
(define-map content-licensing-terms
  { content-id: uint }
  {
    creator: principal,
    licensing-enabled: bool,
    base-price: uint,
    royalty-rate: uint,
    min-license-duration: uint,
    max-license-duration: uint,
    available-license-types: (list 10 (string-ascii 20)),
    bulk-discount-rate: uint,
    exclusive-premium: uint,
    territory-pricing: (list 10 { territory: (string-ascii 50), multiplier: uint }),
    last-updated: uint
  }
)

;; Licensee profiles and history
(define-map licensee-profiles
  { licensee: principal }
  {
    total-licenses: uint,
    total-spent: uint,
    active-licenses: uint,
    compliance-score: uint,
    preferred-license-types: (list 5 (string-ascii 20)),
    default-usage-rights: (list 10 (string-ascii 50)),
    created-at: uint,
    last-activity: uint
  }
)

;; License escrow for disputed payments
(define-map license-escrow
  { license-id: uint }
  {
    amount: uint,
    depositor: principal,
    release-date: uint,
    dispute-id: (optional uint),
    auto-release: bool,
    released: bool
  }
)

;; Private functions

(define-private (is-valid-license-type (license-type (string-ascii 20)))
  (or
    (is-eq license-type LICENSE_PERSONAL)
    (or
      (is-eq license-type LICENSE_COMMERCIAL)
      (or
        (is-eq license-type LICENSE_EXCLUSIVE)
        (or
          (is-eq license-type LICENSE_ROYALTY)
          (or
            (is-eq license-type LICENSE_SUBSCRIPTION)
            (is-eq license-type LICENSE_ONE_TIME)
          )
        )
      )
    )
  )
)

(define-private (is-valid-license-status (status (string-ascii 20)))
  (or
    (is-eq status STATUS_ACTIVE)
    (or
      (is-eq status STATUS_EXPIRED)
      (or
        (is-eq status STATUS_SUSPENDED)
        (or
          (is-eq status STATUS_CANCELLED)
          (is-eq status STATUS_PENDING)
        )
      )
    )
  )
)

(define-private (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-rate)) u10000)
)

(define-private (calculate-net-amount (amount uint))
  (- amount (calculate-platform-fee amount))
)

(define-private (is-license-active (license-id uint))
  (match (map-get? active-licenses { license-id: license-id })
    license
      (and
        (is-eq (get status license) STATUS_ACTIVE)
        (>= burn-block-height (get start-date license))
        (<= burn-block-height (get end-date license))
      )
    false
  )
)

;; Public functions

;; Initialize contract
(define-public (initialize-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (ok true)
  )
)

;; Set platform fee rate (admin only)
(define-public (set-platform-fee-rate (new-rate uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= new-rate u1000) ERR_INVALID_PARAMS) ;; Max 10%
    (var-set platform-fee-rate new-rate)
    (ok true)
  )
)

;; Create license template
(define-public (create-license-template
  (template-name (string-ascii 100))
  (license-type (string-ascii 20))
  (base-price uint)
  (duration uint)
  (usage-rights (list 20 (string-ascii 50)))
  (restrictions (list 10 (string-ascii 100)))
  (attribution-required bool)
  (commercial-allowed bool)
  (derivative-allowed bool)
  (resale-allowed bool)
  (territory-restrictions (string-ascii 200))
)
  (let (
    (template-id (var-get next-license-id))
  )
    (asserts! (> (len template-name) u0) ERR_INVALID_PARAMS)
    (asserts! (is-valid-license-type license-type) ERR_INVALID_LICENSE_TYPE)
    (asserts! (>= duration (var-get min-license-duration)) ERR_INVALID_PARAMS)
    (asserts! (<= duration (var-get max-license-duration)) ERR_INVALID_PARAMS)
    
    (map-set license-templates
      { template-id: template-id }
      {
        creator: tx-sender,
        template-name: template-name,
        license-type: license-type,
        base-price: base-price,
        duration: duration,
        usage-rights: usage-rights,
        restrictions: restrictions,
        attribution-required: attribution-required,
        commercial-allowed: commercial-allowed,
        derivative-allowed: derivative-allowed,
        resale-allowed: resale-allowed,
        territory-restrictions: territory-restrictions,
        created-at: burn-block-height,
        active: true
      }
    )
    
    (var-set next-license-id (+ template-id u1))
    (ok template-id)
  )
)

;; Set content licensing terms
(define-public (set-content-licensing-terms
  (content-id uint)
  (licensing-enabled bool)
  (base-price uint)
  (royalty-rate uint)
  (available-license-types (list 10 (string-ascii 20)))
  (bulk-discount-rate uint)
  (exclusive-premium uint)
)
  (begin
    (asserts! (<= royalty-rate u10000) ERR_INVALID_PARAMS) ;; Max 100%
    (asserts! (<= bulk-discount-rate u5000) ERR_INVALID_PARAMS) ;; Max 50%
    (asserts! (<= exclusive-premium u50000) ERR_INVALID_PARAMS) ;; Max 500%
    
    (map-set content-licensing-terms
      { content-id: content-id }
      {
        creator: tx-sender,
        licensing-enabled: licensing-enabled,
        base-price: base-price,
        royalty-rate: royalty-rate,
        min-license-duration: (var-get min-license-duration),
        max-license-duration: (var-get max-license-duration),
        available-license-types: available-license-types,
        bulk-discount-rate: bulk-discount-rate,
        exclusive-premium: exclusive-premium,
        territory-pricing: (list),
        last-updated: burn-block-height
      }
    )
    (ok true)
  )
)

;; Purchase license
(define-public (purchase-license
  (content-id uint)
  (license-type (string-ascii 20))
  (duration uint)
  (usage-rights (list 20 (string-ascii 50)))
  (max-usage-count (optional uint))
  (payment-amount uint)
)
  (let (
    (license-id (var-get next-license-id))
    (licensing-terms (unwrap! (map-get? content-licensing-terms { content-id: content-id }) ERR_NOT_FOUND))
    (platform-fee (calculate-platform-fee payment-amount))
    (net-amount (calculate-net-amount payment-amount))
    (payment-tx-hash (keccak256 (unwrap-panic (to-consensus-buff? burn-block-height))))
  )
    (asserts! (get licensing-enabled licensing-terms) ERR_NOT_AUTHORIZED)
    (asserts! (is-valid-license-type license-type) ERR_INVALID_LICENSE_TYPE)
    (asserts! (>= duration (get min-license-duration licensing-terms)) ERR_INVALID_PARAMS)
    (asserts! (<= duration (get max-license-duration licensing-terms)) ERR_INVALID_PARAMS)
    (asserts! (>= payment-amount (get base-price licensing-terms)) ERR_INSUFFICIENT_PAYMENT)
    
    ;; Transfer payment to creator (minus platform fee)
    (unwrap! (stx-transfer? net-amount tx-sender (get creator licensing-terms)) ERR_INSUFFICIENT_PAYMENT)
    
    ;; Transfer platform fee to treasury
    (if (> platform-fee u0)
      (unwrap! (stx-transfer? platform-fee tx-sender (var-get platform-treasury)) ERR_INSUFFICIENT_PAYMENT)
      true
    )
    
    ;; Create license record
    (map-set active-licenses
      { license-id: license-id }
      {
        content-id: content-id,
        licensor: (get creator licensing-terms),
        licensee: tx-sender,
        license-type: license-type,
        license-template-id: none,
        purchase-price: payment-amount,
        royalty-rate: (get royalty-rate licensing-terms),
        start-date: burn-block-height,
        end-date: (+ burn-block-height duration),
        usage-rights: usage-rights,
        restrictions: (list),
        attribution-required: true,
        commercial-allowed: (is-eq license-type LICENSE_COMMERCIAL),
        derivative-allowed: false,
        max-usage-count: max-usage-count,
        current-usage-count: u0,
        status: STATUS_ACTIVE,
        payment-tx: payment-tx-hash,
        created-at: burn-block-height
      }
    )
    
    ;; Record payment transaction
    (map-set payment-records
      { payment-id: license-id }
      {
        license-id: license-id,
        payer: tx-sender,
        recipient: (get creator licensing-terms),
        amount: payment-amount,
        payment-type: "license-purchase",
        transaction-hash: payment-tx-hash,
        payment-date: burn-block-height,
        royalty-payment: false,
        platform-fee: platform-fee,
        net-amount: net-amount
      }
    )
    
    ;; Update licensee profile
    (let (
      (current-profile (default-to
        {
          total-licenses: u0,
          total-spent: u0,
          active-licenses: u0,
          compliance-score: u100,
          preferred-license-types: (list),
          default-usage-rights: (list),
          created-at: burn-block-height,
          last-activity: burn-block-height
        }
        (map-get? licensee-profiles { licensee: tx-sender })
      ))
    )
      (map-set licensee-profiles
        { licensee: tx-sender }
        (merge current-profile {
          total-licenses: (+ (get total-licenses current-profile) u1),
          total-spent: (+ (get total-spent current-profile) payment-amount),
          active-licenses: (+ (get active-licenses current-profile) u1),
          last-activity: burn-block-height
        })
      )
    )
    
    ;; Update counters
    (var-set next-license-id (+ license-id u1))
    (var-set total-licenses (+ (var-get total-licenses) u1))
    
    (ok license-id)
  )
)

;; Record license usage
(define-public (record-usage
  (license-id uint)
  (usage-type (string-ascii 50))
  (usage-context (string-ascii 200))
  (usage-count uint)
  (revenue-generated uint)
)
  (let (
    (license (unwrap! (map-get? active-licenses { license-id: license-id }) ERR_NOT_FOUND))
  )
    (asserts! (is-license-active license-id) ERR_LICENSE_INACTIVE)
    (asserts! (is-eq tx-sender (get licensee license)) ERR_UNAUTHORIZED)
    
    ;; Check usage limits
    (match (get max-usage-count license)
      max-count
        (asserts! (< (get current-usage-count license) max-count) ERR_INVALID_PARAMS)
      true ;; No usage limit
    )
    
    ;; Record usage
    (map-set license-usage
      { license-id: license-id, usage-date: burn-block-height }
      {
        usage-type: usage-type,
        usage-context: usage-context,
        usage-count: usage-count,
        revenue-generated: revenue-generated,
        reported-by: tx-sender,
        verified: false
      }
    )
    
    ;; Update license usage count
    (map-set active-licenses
      { license-id: license-id }
      (merge license {
        current-usage-count: (+ (get current-usage-count license) usage-count)
      })
    )
    
    (ok true)
  )
)

;; Pay royalties
(define-public (pay-royalties (content-id uint) (revenue-amount uint))
  (let (
    (licensing-terms (unwrap! (map-get? content-licensing-terms { content-id: content-id }) ERR_NOT_FOUND))
    (royalty-amount (/ (* revenue-amount (get royalty-rate licensing-terms)) u10000))
    (platform-fee (calculate-platform-fee royalty-amount))
    (net-royalty (calculate-net-amount royalty-amount))
  )
    (asserts! (> revenue-amount u0) ERR_INVALID_PARAMS)
    (asserts! (> royalty-amount u0) ERR_INVALID_PARAMS)
    
    ;; Transfer royalty to creator
    (unwrap! (stx-transfer? net-royalty tx-sender (get creator licensing-terms)) ERR_INSUFFICIENT_PAYMENT)
    
    ;; Transfer platform fee
    (if (> platform-fee u0)
      (unwrap! (stx-transfer? platform-fee tx-sender (var-get platform-treasury)) ERR_INSUFFICIENT_PAYMENT)
      true
    )
    
    ;; Update royalty agreement if exists
    (match (map-get? royalty-agreements { content-id: content-id, licensee: tx-sender })
      agreement
        (map-set royalty-agreements
          { content-id: content-id, licensee: tx-sender }
          (merge agreement {
            last-payment-date: burn-block-height,
            total-revenue: (+ (get total-revenue agreement) revenue-amount),
            total-royalty-paid: (+ (get total-royalty-paid agreement) royalty-amount)
          })
        )
      true ;; No existing agreement
    )
    
    (ok royalty-amount)
  )
)

;; Cancel license
(define-public (cancel-license (license-id uint))
  (let (
    (license (unwrap! (map-get? active-licenses { license-id: license-id }) ERR_NOT_FOUND))
  )
    (asserts! (or (is-eq tx-sender (get licensee license)) (is-eq tx-sender (get licensor license))) ERR_UNAUTHORIZED)
    
    (map-set active-licenses
      { license-id: license-id }
      (merge license { status: STATUS_CANCELLED })
    )
    
    ;; Update licensee profile active count
    (match (map-get? licensee-profiles { licensee: (get licensee license) })
      profile
        (map-set licensee-profiles
          { licensee: (get licensee license) }
          (merge profile {
            active-licenses: (- (get active-licenses profile) u1)
          })
        )
      true
    )
    
    (ok true)
  )
)

;; Read-only functions

;; Get license by ID
(define-read-only (get-license (license-id uint))
  (map-get? active-licenses { license-id: license-id })
)

;; Get license template
(define-read-only (get-license-template (template-id uint))
  (map-get? license-templates { template-id: template-id })
)

;; Get content licensing terms
(define-read-only (get-content-licensing-terms (content-id uint))
  (map-get? content-licensing-terms { content-id: content-id })
)

;; Get payment record
(define-read-only (get-payment-record (payment-id uint))
  (map-get? payment-records { payment-id: payment-id })
)

;; Get licensee profile
(define-read-only (get-licensee-profile (licensee principal))
  (map-get? licensee-profiles { licensee: licensee })
)

;; Check if license is active
(define-read-only (check-license-active (license-id uint))
  (is-license-active license-id)
)

;; Get platform fee rate
(define-read-only (get-platform-fee-rate)
  (var-get platform-fee-rate)
)

;; Calculate license price
(define-read-only (calculate-license-price (content-id uint) (license-type (string-ascii 20)) (duration uint))
  (match (map-get? content-licensing-terms { content-id: content-id })
    terms
      (let (
        (base-price (get base-price terms))
        (duration-multiplier (/ duration (var-get min-license-duration)))
        (type-multiplier (if (is-eq license-type LICENSE_EXCLUSIVE)
                           (+ u10000 (get exclusive-premium terms))
                           u10000))
      )
        (ok (/ (* (* base-price duration-multiplier) type-multiplier) u10000))
      )
    ERR_NOT_FOUND
  )
)

;; Get total licenses count
(define-read-only (get-total-licenses)
  (var-get total-licenses)
)

;; Verify license ownership
(define-read-only (verify-license-ownership (license-id uint) (claimed-licensee principal))
  (match (map-get? active-licenses { license-id: license-id })
    license (is-eq claimed-licensee (get licensee license))
    false
  )
)

;; title: license-manager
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

