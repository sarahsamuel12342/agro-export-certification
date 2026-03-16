;; title: agro-export-cert
;; version: 1.0.0
;; summary: Blockchain-powered certification system for agricultural exports
;; description: Manages producer registration, product certification, inspector authorization,
;;              and compliance verification for agricultural products destined for export markets

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-producer-not-found (err u102))
(define-constant err-producer-exists (err u103))
(define-constant err-inspector-not-found (err u104))
(define-constant err-inspector-exists (err u105))
(define-constant err-batch-not-found (err u106))
(define-constant err-batch-exists (err u107))
(define-constant err-certificate-not-found (err u108))
(define-constant err-certificate-exists (err u109))
(define-constant err-invalid-status (err u110))
(define-constant err-producer-inactive (err u111))
(define-constant err-inspector-inactive (err u112))
(define-constant err-invalid-grade (err u113))
(define-constant err-invalid-quantity (err u114))
(define-constant err-certificate-revoked (err u115))
(define-constant err-batch-expired (err u116))

;; Status codes
(define-constant status-pending u1)
(define-constant status-certified u2)
(define-constant status-rejected u3)
(define-constant status-in-transit u4)
(define-constant status-delivered u5)
(define-constant status-expired u6)

;; Grade codes
(define-constant grade-premium u1)
(define-constant grade-a u2)
(define-constant grade-b u3)
(define-constant grade-c u4)

;; Data Variables
(define-data-var producer-counter uint u0)
(define-data-var batch-counter uint u0)
(define-data-var certificate-counter uint u0)
(define-data-var total-inspectors uint u0)
(define-data-var total-certified-batches uint u0)
(define-data-var total-rejected-batches uint u0)

;; Data Maps

;; Producer registry
(define-map producers
  { producer-id: uint }
  {
    owner: principal,
    farm-name: (string-ascii 100),
    location: (string-ascii 100),
    country: (string-ascii 50),
    coordinates: (string-ascii 50),
    registration-block: uint,
    is-active: bool,
    total-batches: uint,
    certified-batches: uint,
    reputation-score: uint
  }
)

;; Producer lookup by principal
(define-map producer-by-principal
  { owner: principal }
  { producer-id: uint }
)

;; Inspector registry
(define-map inspectors
  { inspector: principal }
  {
    name: (string-ascii 100),
    license-number: (string-ascii 50),
    specialization: (string-ascii 100),
    authorization-block: uint,
    is-active: bool,
    total-inspections: uint,
    total-certifications: uint
  }
)

;; Product batch records
(define-map batches
  { batch-id: uint }
  {
    producer-id: uint,
    product-type: (string-ascii 50),
    product-name: (string-ascii 100),
    quantity-kg: uint,
    harvest-date: uint,
    processing-date: uint,
    storage-location: (string-ascii 100),
    destination-country: (string-ascii 50),
    current-status: uint,
    creation-block: uint,
    expiry-block: uint
  }
)

;; Certificate records
(define-map certificates
  { certificate-id: uint }
  {
    batch-id: uint,
    inspector: principal,
    issue-date: uint,
    quality-grade: uint,
    moisture-content: uint,
    temperature-celsius: uint,
    ph-level: uint,
    pesticide-test: bool,
    contamination-test: bool,
    phytosanitary-cleared: bool,
    compliance-standards: (string-ascii 100),
    status: uint,
    notes: (string-ascii 200),
    is-revoked: bool
  }
)

;; Certificate lookup by batch
(define-map batch-certificate
  { batch-id: uint }
  { certificate-id: uint }
)

;; Inspection history
(define-map inspection-history
  { batch-id: uint, inspector: principal }
  {
    inspection-count: uint,
    last-inspection-block: uint
  }
)

;; Public Functions

;; Register a new producer
(define-public (register-producer
  (farm-name (string-ascii 100))
  (location (string-ascii 100))
  (country (string-ascii 50))
  (coordinates (string-ascii 50)))
  (let
    (
      (producer-id (+ (var-get producer-counter) u1))
      (existing-producer (map-get? producer-by-principal { owner: tx-sender }))
    )
    (asserts! (is-none existing-producer) err-producer-exists)
    (map-set producers
      { producer-id: producer-id }
      {
        owner: tx-sender,
        farm-name: farm-name,
        location: location,
        country: country,
        coordinates: coordinates,
        registration-block: stacks-block-height,
        is-active: true,
        total-batches: u0,
        certified-batches: u0,
        reputation-score: u100
      }
    )
    (map-set producer-by-principal
      { owner: tx-sender }
      { producer-id: producer-id }
    )
    (var-set producer-counter producer-id)
    (ok producer-id)
  )
)

;; Authorize an inspector
(define-public (authorize-inspector
  (inspector principal)
  (name (string-ascii 100))
  (license-number (string-ascii 50))
  (specialization (string-ascii 100)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? inspectors { inspector: inspector })) err-inspector-exists)
    (map-set inspectors
      { inspector: inspector }
      {
        name: name,
        license-number: license-number,
        specialization: specialization,
        authorization-block: stacks-block-height,
        is-active: true,
        total-inspections: u0,
        total-certifications: u0
      }
    )
    (var-set total-inspectors (+ (var-get total-inspectors) u1))
    (ok true)
  )
)

;; Create a product batch
(define-public (create-batch
  (product-type (string-ascii 50))
  (product-name (string-ascii 100))
  (quantity-kg uint)
  (harvest-date uint)
  (processing-date uint)
  (storage-location (string-ascii 100))
  (destination-country (string-ascii 50))
  (expiry-blocks uint))
  (let
    (
      (batch-id (+ (var-get batch-counter) u1))
      (producer-lookup (map-get? producer-by-principal { owner: tx-sender }))
      (producer-id (get producer-id (unwrap! producer-lookup err-producer-not-found)))
      (producer-data (unwrap! (map-get? producers { producer-id: producer-id }) err-producer-not-found))
    )
    (asserts! (get is-active producer-data) err-producer-inactive)
    (asserts! (> quantity-kg u0) err-invalid-quantity)
    (map-set batches
      { batch-id: batch-id }
      {
        producer-id: producer-id,
        product-type: product-type,
        product-name: product-name,
        quantity-kg: quantity-kg,
        harvest-date: harvest-date,
        processing-date: processing-date,
        storage-location: storage-location,
        destination-country: destination-country,
        current-status: status-pending,
        creation-block: stacks-block-height,
        expiry-block: (+ stacks-block-height expiry-blocks)
      }
    )
    (map-set producers
      { producer-id: producer-id }
      (merge producer-data { total-batches: (+ (get total-batches producer-data) u1) })
    )
    (var-set batch-counter batch-id)
    (ok batch-id)
  )
)

;; Issue a certificate for a batch
(define-public (issue-certificate
  (batch-id uint)
  (quality-grade uint)
  (moisture-content uint)
  (temperature-celsius uint)
  (ph-level uint)
  (pesticide-test bool)
  (contamination-test bool)
  (phytosanitary-cleared bool)
  (compliance-standards (string-ascii 100))
  (notes (string-ascii 200)))
  (let
    (
      (certificate-id (+ (var-get certificate-counter) u1))
      (inspector-data (unwrap! (map-get? inspectors { inspector: tx-sender }) err-not-authorized))
      (batch-data (unwrap! (map-get? batches { batch-id: batch-id }) err-batch-not-found))
      (existing-cert (map-get? batch-certificate { batch-id: batch-id }))
      (producer-id (get producer-id batch-data))
      (producer-data (unwrap! (map-get? producers { producer-id: producer-id }) err-producer-not-found))
    )
    (asserts! (get is-active inspector-data) err-inspector-inactive)
    (asserts! (is-none existing-cert) err-certificate-exists)
    (asserts! (or (is-eq quality-grade grade-premium)
                  (is-eq quality-grade grade-a)
                  (is-eq quality-grade grade-b)
                  (is-eq quality-grade grade-c)) err-invalid-grade)
    (asserts! (< stacks-block-height (get expiry-block batch-data)) err-batch-expired)
    
    ;; Determine certification status based on tests
    (let
      (
        (cert-status (if (and pesticide-test contamination-test phytosanitary-cleared)
                        status-certified
                        status-rejected))
      )
      (map-set certificates
        { certificate-id: certificate-id }
        {
          batch-id: batch-id,
          inspector: tx-sender,
          issue-date: stacks-block-height,
          quality-grade: quality-grade,
          moisture-content: moisture-content,
          temperature-celsius: temperature-celsius,
          ph-level: ph-level,
          pesticide-test: pesticide-test,
          contamination-test: contamination-test,
          phytosanitary-cleared: phytosanitary-cleared,
          compliance-standards: compliance-standards,
          status: cert-status,
          notes: notes,
          is-revoked: false
        }
      )
      (map-set batch-certificate
        { batch-id: batch-id }
        { certificate-id: certificate-id }
      )
      (map-set batches
        { batch-id: batch-id }
        (merge batch-data { current-status: cert-status })
      )
      (map-set inspectors
        { inspector: tx-sender }
        (merge inspector-data {
          total-inspections: (+ (get total-inspections inspector-data) u1),
          total-certifications: (if (is-eq cert-status status-certified)
                                   (+ (get total-certifications inspector-data) u1)
                                   (get total-certifications inspector-data))
        })
      )
      (if (is-eq cert-status status-certified)
        (begin
          (map-set producers
            { producer-id: producer-id }
            (merge producer-data {
              certified-batches: (+ (get certified-batches producer-data) u1),
              reputation-score: (+ (get reputation-score producer-data) u10)
            })
          )
          (var-set total-certified-batches (+ (var-get total-certified-batches) u1))
        )
        (var-set total-rejected-batches (+ (var-get total-rejected-batches) u1))
      )
      (var-set certificate-counter certificate-id)
      (ok certificate-id)
    )
  )
)

;; Update batch status
(define-public (update-batch-status
  (batch-id uint)
  (new-status uint))
  (let
    (
      (batch-data (unwrap! (map-get? batches { batch-id: batch-id }) err-batch-not-found))
      (inspector-data (map-get? inspectors { inspector: tx-sender }))
      (producer-lookup (map-get? producer-by-principal { owner: tx-sender }))
    )
    (asserts! (or (is-some inspector-data) (is-some producer-lookup)) err-not-authorized)
    (asserts! (or (is-eq new-status status-in-transit)
                  (is-eq new-status status-delivered)
                  (is-eq new-status status-expired)) err-invalid-status)
    (map-set batches
      { batch-id: batch-id }
      (merge batch-data { current-status: new-status })
    )
    (ok true)
  )
)

;; Revoke a certificate
(define-public (revoke-certificate (certificate-id uint))
  (let
    (
      (cert-data (unwrap! (map-get? certificates { certificate-id: certificate-id }) err-certificate-not-found))
      (inspector-data (map-get? inspectors { inspector: tx-sender }))
    )
    (asserts! (or (is-eq tx-sender contract-owner)
                  (and (is-some inspector-data) (is-eq tx-sender (get inspector cert-data)))) err-not-authorized)
    (map-set certificates
      { certificate-id: certificate-id }
      (merge cert-data { is-revoked: true, status: status-rejected })
    )
    (ok true)
  )
)

;; Update producer status
(define-public (update-producer-status
  (producer-id uint)
  (is-active bool))
  (let
    (
      (producer-data (unwrap! (map-get? producers { producer-id: producer-id }) err-producer-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set producers
      { producer-id: producer-id }
      (merge producer-data { is-active: is-active })
    )
    (ok true)
  )
)

;; Update inspector status
(define-public (update-inspector-status
  (inspector principal)
  (is-active bool))
  (let
    (
      (inspector-data (unwrap! (map-get? inspectors { inspector: inspector }) err-inspector-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set inspectors
      { inspector: inspector }
      (merge inspector-data { is-active: is-active })
    )
    (ok true)
  )
)

;; Read-Only Functions

;; Get producer details
(define-read-only (get-producer (producer-id uint))
  (ok (map-get? producers { producer-id: producer-id }))
)

;; Get producer by principal
(define-read-only (get-producer-by-principal (owner principal))
  (match (map-get? producer-by-principal { owner: owner })
    producer-lookup (ok (map-get? producers { producer-id: (get producer-id producer-lookup) }))
    (ok none)
  )
)

;; Get inspector details
(define-read-only (get-inspector (inspector principal))
  (ok (map-get? inspectors { inspector: inspector }))
)

;; Get batch details
(define-read-only (get-batch (batch-id uint))
  (ok (map-get? batches { batch-id: batch-id }))
)

;; Get certificate details
(define-read-only (get-certificate (certificate-id uint))
  (ok (map-get? certificates { certificate-id: certificate-id }))
)

;; Get certificate by batch
(define-read-only (get-certificate-by-batch (batch-id uint))
  (match (map-get? batch-certificate { batch-id: batch-id })
    cert-lookup (ok (map-get? certificates { certificate-id: (get certificate-id cert-lookup) }))
    (ok none)
  )
)

;; Check if producer is active
(define-read-only (is-producer-active (producer-id uint))
  (match (map-get? producers { producer-id: producer-id })
    producer (ok (get is-active producer))
    (ok false)
  )
)

;; Check if inspector is authorized
(define-read-only (is-inspector-authorized (inspector principal))
  (match (map-get? inspectors { inspector: inspector })
    inspector-data (ok (get is-active inspector-data))
    (ok false)
  )
)

;; Get system statistics
(define-read-only (get-system-stats)
  (ok {
    total-producers: (var-get producer-counter),
    total-batches: (var-get batch-counter),
    total-certificates: (var-get certificate-counter),
    total-inspectors: (var-get total-inspectors),
    total-certified-batches: (var-get total-certified-batches),
    total-rejected-batches: (var-get total-rejected-batches)
  })
)

;; Verify certificate validity
(define-read-only (verify-certificate (certificate-id uint))
  (match (map-get? certificates { certificate-id: certificate-id })
    cert-data (ok {
      is-valid: (and (not (get is-revoked cert-data))
                    (is-eq (get status cert-data) status-certified)),
      certificate: cert-data
    })
    (err err-certificate-not-found)
  )
)

;; Get producer reputation
(define-read-only (get-producer-reputation (producer-id uint))
  (match (map-get? producers { producer-id: producer-id })
    producer (ok {
      reputation-score: (get reputation-score producer),
      total-batches: (get total-batches producer),
      certified-batches: (get certified-batches producer),
      success-rate: (if (> (get total-batches producer) u0)
                       (/ (* (get certified-batches producer) u100) (get total-batches producer))
                       u0)
    })
    (err err-producer-not-found)
  )
)

;; Check batch expiry
(define-read-only (is-batch-expired (batch-id uint))
  (match (map-get? batches { batch-id: batch-id })
    batch-data (ok (>= stacks-block-height (get expiry-block batch-data)))
    (err err-batch-not-found)
  )
)
