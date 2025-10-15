;; CopyDAO Content Registry Contract
;; Manages content registration, ownership verification, and creator profiles

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_ALREADY_EXISTS (err u102))
(define-constant ERR_INVALID_PARAMS (err u103))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u104))
(define-constant ERR_INVALID_STATUS (err u105))
(define-constant ERR_NOT_OWNER (err u106))

;; Content status constants
(define-constant STATUS_ACTIVE "active")
(define-constant STATUS_INACTIVE "inactive")
(define-constant STATUS_DISPUTED "disputed")
(define-constant STATUS_TAKEDOWN "takedown")

;; Content type constants
(define-constant TYPE_IMAGE "image")
(define-constant TYPE_VIDEO "video")
(define-constant TYPE_AUDIO "audio")
(define-constant TYPE_TEXT "text")
(define-constant TYPE_SOFTWARE "software")
(define-constant TYPE_DOCUMENT "document")
(define-constant TYPE_OTHER "other")

;; Data variables
(define-data-var next-content-id uint u1)
(define-data-var total-content uint u0)
(define-data-var next-creator-id uint u1)
(define-data-var registration-fee uint u1000000) ;; 1 STX in microSTX
(define-data-var platform-treasury principal CONTRACT_OWNER)

;; Data maps

;; Content registry - core content information
(define-map content-registry
  { id: uint }
  {
    creator: principal,
    title: (string-ascii 200),
    description: (string-ascii 1000),
    content-type: (string-ascii 20),
    content-hash: (buff 32),
    metadata-uri: (string-ascii 500),
    registration-date: uint,
    last-updated: uint,
    status: (string-ascii 20),
    tags: (list 10 (string-ascii 50)),
    license-available: bool,
    view-count: uint,
    like-count: uint
  }
)

;; Creator profiles
(define-map creator-profiles
  { creator: principal }
  {
    id: uint,
    display-name: (string-ascii 100),
    bio: (string-ascii 500),
    profile-uri: (string-ascii 300),
    contact-info: (string-ascii 200),
    website: (string-ascii 200),
    social-handles: (list 5 (string-ascii 100)),
    created-at: uint,
    content-count: uint,
    total-earnings: uint,
    reputation-score: uint,
    verified: bool
  }
)

;; Content ownership verification
(define-map content-ownership
  { content-id: uint }
  {
    owner: principal,
    ownership-proof: (buff 32),
    registration-tx: (buff 32),
    co-owners: (list 5 principal),
    ownership-percentage: (list 5 uint),
    transfer-history: (list 10 principal)
  }
)

;; Content categories and tags
(define-map content-categories
  { content-id: uint }
  {
    primary-category: (string-ascii 50),
    secondary-categories: (list 3 (string-ascii 50)),
    custom-tags: (list 20 (string-ascii 30)),
    difficulty-level: uint,
    target-audience: (string-ascii 50),
    content-rating: (string-ascii 20)
  }
)

;; Content statistics and analytics
(define-map content-analytics
  { content-id: uint }
  {
    total-views: uint,
    unique-viewers: uint,
    total-likes: uint,
    total-downloads: uint,
    total-licenses: uint,
    revenue-generated: uint,
    last-accessed: uint,
    trending-score: uint
  }
)

;; Content reports and disputes
(define-map content-reports
  { content-id: uint, reporter: principal }
  {
    report-type: (string-ascii 50),
    report-reason: (string-ascii 500),
    evidence-uri: (string-ascii 300),
    report-date: uint,
    status: (string-ascii 20),
    resolution: (string-ascii 500)
  }
)

;; Creator content lists
(define-map creator-content-list
  { creator: principal }
  { content-ids: (list 1000 uint) }
)

;; Private functions

(define-private (is-valid-content-type (content-type (string-ascii 20)))
  (or
    (is-eq content-type TYPE_IMAGE)
    (or
      (is-eq content-type TYPE_VIDEO)
      (or
        (is-eq content-type TYPE_AUDIO)
        (or
          (is-eq content-type TYPE_TEXT)
          (or
            (is-eq content-type TYPE_SOFTWARE)
            (or
              (is-eq content-type TYPE_DOCUMENT)
              (is-eq content-type TYPE_OTHER)
            )
          )
        )
      )
    )
  )
)

(define-private (is-valid-status (status (string-ascii 20)))
  (or
    (is-eq status STATUS_ACTIVE)
    (or
      (is-eq status STATUS_INACTIVE)
      (or
        (is-eq status STATUS_DISPUTED)
        (is-eq status STATUS_TAKEDOWN)
      )
    )
  )
)

(define-private (add-content-to-creator-list (creator principal) (content-id uint))
  (let (
    (current-list (default-to
      { content-ids: (list) }
      (map-get? creator-content-list { creator: creator })
    ))
    (current-ids (get content-ids current-list))
  )
    (begin
      (map-set creator-content-list
        { creator: creator }
        { content-ids: (unwrap! (as-max-len? (append current-ids content-id) u1000) (err u999)) }
      )
      (ok true)
    )
  )
)

(define-private (update-creator-content-count (creator principal))
  (match (map-get? creator-profiles { creator: creator })
    profile
      (begin
        (map-set creator-profiles
          { creator: creator }
          (merge profile { content-count: (+ (get content-count profile) u1) })
        )
        (ok true)
      )
    (err ERR_NOT_FOUND)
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

;; Set registration fee (admin only)
(define-public (set-registration-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set registration-fee new-fee)
    (ok true)
  )
)

;; Create creator profile
(define-public (create-creator-profile
  (display-name (string-ascii 100))
  (bio (string-ascii 500))
  (profile-uri (string-ascii 300))
  (contact-info (string-ascii 200))
  (website (string-ascii 200))
  (social-handles (list 5 (string-ascii 100)))
)
  (let (
    (creator-id (var-get next-creator-id))
  )
    (asserts! (> (len display-name) u0) ERR_INVALID_PARAMS)
    (asserts! (is-none (map-get? creator-profiles { creator: tx-sender })) ERR_ALREADY_EXISTS)
    
    (map-set creator-profiles
      { creator: tx-sender }
      {
        id: creator-id,
        display-name: display-name,
        bio: bio,
        profile-uri: profile-uri,
        contact-info: contact-info,
        website: website,
        social-handles: social-handles,
        created-at: burn-block-height,
        content-count: u0,
        total-earnings: u0,
        reputation-score: u100,
        verified: false
      }
    )
    
    ;; Initialize empty content list
    (map-set creator-content-list
      { creator: tx-sender }
      { content-ids: (list) }
    )
    
    (var-set next-creator-id (+ creator-id u1))
    (ok creator-id)
  )
)

;; Register new content
(define-public (register-content
  (title (string-ascii 200))
  (description (string-ascii 1000))
  (content-type (string-ascii 20))
  (content-hash (buff 32))
  (metadata-uri (string-ascii 500))
  (tags (list 10 (string-ascii 50)))
  (license-available bool)
)
  (let (
    (content-id (var-get next-content-id))
    (registration-cost (var-get registration-fee))
  )
    (asserts! (> (len title) u0) ERR_INVALID_PARAMS)
    (asserts! (is-valid-content-type content-type) ERR_INVALID_PARAMS)
    (asserts! (is-some (map-get? creator-profiles { creator: tx-sender })) ERR_NOT_FOUND)
    
    ;; Transfer registration fee to treasury
    (if (> registration-cost u0)
      (unwrap! (stx-transfer? registration-cost tx-sender (var-get platform-treasury)) ERR_INSUFFICIENT_PAYMENT)
      true
    )
    
    ;; Create content registry entry
    (map-set content-registry
      { id: content-id }
      {
        creator: tx-sender,
        title: title,
        description: description,
        content-type: content-type,
        content-hash: content-hash,
        metadata-uri: metadata-uri,
        registration-date: burn-block-height,
        last-updated: burn-block-height,
        status: STATUS_ACTIVE,
        tags: tags,
        license-available: license-available,
        view-count: u0,
        like-count: u0
      }
    )
    
    ;; Create ownership record
    (map-set content-ownership
      { content-id: content-id }
      {
        owner: tx-sender,
        ownership-proof: content-hash,
        registration-tx: (keccak256 (unwrap-panic (to-consensus-buff? burn-block-height))),
        co-owners: (list),
        ownership-percentage: (list u100),
        transfer-history: (list tx-sender)
      }
    )
    
    ;; Initialize analytics
    (map-set content-analytics
      { content-id: content-id }
      {
        total-views: u0,
        unique-viewers: u0,
        total-likes: u0,
        total-downloads: u0,
        total-licenses: u0,
        revenue-generated: u0,
        last-accessed: burn-block-height,
        trending-score: u0
      }
    )
    
    ;; Add to creator's content list
    (unwrap! (add-content-to-creator-list tx-sender content-id) ERR_INVALID_PARAMS)
    (unwrap! (update-creator-content-count tx-sender) ERR_NOT_FOUND)
    
    ;; Update counters
    (var-set next-content-id (+ content-id u1))
    (var-set total-content (+ (var-get total-content) u1))
    
    (ok content-id)
  )
)

;; Update content metadata
(define-public (update-content
  (content-id uint)
  (title (string-ascii 200))
  (description (string-ascii 1000))
  (metadata-uri (string-ascii 500))
  (tags (list 10 (string-ascii 50)))
  (license-available bool)
)
  (let (
    (content (unwrap! (map-get? content-registry { id: content-id }) ERR_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender (get creator content)) ERR_NOT_OWNER)
    (asserts! (> (len title) u0) ERR_INVALID_PARAMS)
    
    (map-set content-registry
      { id: content-id }
      (merge content {
        title: title,
        description: description,
        metadata-uri: metadata-uri,
        last-updated: burn-block-height,
        tags: tags,
        license-available: license-available
      })
    )
    (ok true)
  )
)

;; Update content status
(define-public (update-content-status (content-id uint) (new-status (string-ascii 20)))
  (let (
    (content (unwrap! (map-get? content-registry { id: content-id }) ERR_NOT_FOUND))
  )
    (asserts! (or (is-eq tx-sender (get creator content)) (is-eq tx-sender CONTRACT_OWNER)) ERR_UNAUTHORIZED)
    (asserts! (is-valid-status new-status) ERR_INVALID_PARAMS)
    
    (map-set content-registry
      { id: content-id }
      (merge content {
        status: new-status,
        last-updated: burn-block-height
      })
    )
    (ok true)
  )
)

;; Increment view count
(define-public (increment-view-count (content-id uint))
  (let (
    (content (unwrap! (map-get? content-registry { id: content-id }) ERR_NOT_FOUND))
    (analytics (default-to
      {
        total-views: u0,
        unique-viewers: u0,
        total-likes: u0,
        total-downloads: u0,
        total-licenses: u0,
        revenue-generated: u0,
        last-accessed: burn-block-height,
        trending-score: u0
      }
      (map-get? content-analytics { content-id: content-id })
    ))
  )
    ;; Update content view count
    (map-set content-registry
      { id: content-id }
      (merge content { view-count: (+ (get view-count content) u1) })
    )
    
    ;; Update analytics
    (map-set content-analytics
      { content-id: content-id }
      (merge analytics {
        total-views: (+ (get total-views analytics) u1),
        last-accessed: burn-block-height
      })
    )
    (ok true)
  )
)

;; Like content
(define-public (like-content (content-id uint))
  (let (
    (content (unwrap! (map-get? content-registry { id: content-id }) ERR_NOT_FOUND))
    (analytics (default-to
      {
        total-views: u0,
        unique-viewers: u0,
        total-likes: u0,
        total-downloads: u0,
        total-licenses: u0,
        revenue-generated: u0,
        last-accessed: burn-block-height,
        trending-score: u0
      }
      (map-get? content-analytics { content-id: content-id })
    ))
  )
    ;; Update content like count
    (map-set content-registry
      { id: content-id }
      (merge content { like-count: (+ (get like-count content) u1) })
    )
    
    ;; Update analytics
    (map-set content-analytics
      { content-id: content-id }
      (merge analytics { total-likes: (+ (get total-likes analytics) u1) })
    )
    (ok true)
  )
)

;; Report content
(define-public (report-content
  (content-id uint)
  (report-type (string-ascii 50))
  (report-reason (string-ascii 500))
  (evidence-uri (string-ascii 300))
)
  (begin
    (asserts! (is-some (map-get? content-registry { id: content-id })) ERR_NOT_FOUND)
    (asserts! (> (len report-reason) u0) ERR_INVALID_PARAMS)
    
    (map-set content-reports
      { content-id: content-id, reporter: tx-sender }
      {
        report-type: report-type,
        report-reason: report-reason,
        evidence-uri: evidence-uri,
        report-date: burn-block-height,
        status: "pending",
        resolution: ""
      }
    )
    (ok true)
  )
)

;; Read-only functions

;; Get content by ID
(define-read-only (get-content (content-id uint))
  (map-get? content-registry { id: content-id })
)

;; Get content ownership
(define-read-only (get-content-ownership (content-id uint))
  (map-get? content-ownership { content-id: content-id })
)

;; Get creator profile
(define-read-only (get-creator-profile (creator principal))
  (map-get? creator-profiles { creator: creator })
)

;; Get creator content list
(define-read-only (get-creator-content-list (creator principal))
  (map-get? creator-content-list { creator: creator })
)

;; Get content analytics
(define-read-only (get-content-analytics (content-id uint))
  (map-get? content-analytics { content-id: content-id })
)

;; Check if content exists
(define-read-only (content-exists (content-id uint))
  (is-some (map-get? content-registry { id: content-id }))
)

;; Check if user is content owner
(define-read-only (is-content-owner (content-id uint) (user principal))
  (match (map-get? content-registry { id: content-id })
    content (is-eq user (get creator content))
    false
  )
)

;; Get registration fee
(define-read-only (get-registration-fee)
  (var-get registration-fee)
)

;; Get total content count
(define-read-only (get-total-content)
  (var-get total-content)
)

;; Get next content ID
(define-read-only (get-next-content-id)
  (var-get next-content-id)
)

;; Verify content ownership
(define-read-only (verify-content-ownership (content-id uint) (claimed-owner principal))
  (match (map-get? content-ownership { content-id: content-id })
    ownership (is-eq claimed-owner (get owner ownership))
    false
  )
)

;; title: content-registry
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

