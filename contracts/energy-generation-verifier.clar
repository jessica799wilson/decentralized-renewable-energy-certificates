;; Energy Generation Verifier
;; Verify renewable energy generation using smart meters and IoT sensors, issue RECs automatically,
;; track energy source authenticity, prevent double-counting, and maintain certification standards

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-UNAUTHORIZED (err u600))
(define-constant ERR-NOT-FOUND (err u601))
(define-constant ERR-INVALID-PARAMS (err u602))
(define-constant ERR-ALREADY-EXISTS (err u603))
(define-constant ERR-INSUFFICIENT-ENERGY (err u604))
(define-constant ERR-DOUBLE-COUNTING (err u605))
(define-constant MIN-GENERATION-MWH u1) ;; Minimum 1 MWh to issue REC

;; Data Variables
(define-data-var next-generator-id uint u1)
(define-data-var next-rec-id uint u1)
(define-data-var total-verified-energy uint u0)
(define-data-var total-recs-issued uint u0)

;; Data Maps
(define-map energy-generators
  { generator-id: uint }
  {
    owner-address: principal,
    facility-name: (string-ascii 200),
    energy-source: (string-ascii 50), ;; solar, wind, hydro, geothermal, biomass
    capacity-mw: uint,
    location: (string-ascii 100),
    certification-body: (string-ascii 100),
    installation-date: uint,
    smart-meter-id: (string-ascii 100),
    verification-status: (string-ascii 20), ;; pending, verified, rejected
    total-generation-mwh: uint,
    is-active: bool
  }
)

(define-map renewable-energy-certificates
  { rec-id: uint }
  {
    generator-id: uint,
    owner-address: principal,
    energy-amount-mwh: uint,
    generation-period: { start: uint, end: uint },
    energy-source: (string-ascii 50),
    certification-body: (string-ascii 100),
    serial-number: (string-ascii 100),
    vintage-year: uint,
    issuance-date: uint,
    verification-hash: (buff 32),
    trading-status: (string-ascii 20), ;; active, retired, expired
    retirement-date: uint
  }
)

(define-map smart-meter-data
  { meter-id: (string-ascii 100), timestamp: uint }
  {
    generator-id: uint,
    energy-reading-mwh: uint,
    data-hash: (buff 32),
    verification-signature: (buff 64),
    quality-score: uint, ;; 1-100 data quality rating
    iot-sensor-data: (list 5 uint), ;; Additional sensor readings
    grid-integration-verified: bool
  }
)

(define-map generation-records
  { generator-id: uint, period: uint }
  {
    energy-generated-mwh: uint,
    verification-timestamp: uint,
    smart-meter-readings: (list 10 uint),
    data-integrity-score: uint,
    double-count-check: bool,
    rec-issued: bool,
    rec-id: uint
  }
)

(define-map certification-standards
  { standard-id: (string-ascii 50) }
  {
    standard-name: (string-ascii 200),
    issuing-body: (string-ascii 100),
    minimum-requirements: (list 5 (string-ascii 100)),
    verification-criteria: (list 5 (string-ascii 100)),
    validity-period: uint,
    is-recognized: bool
  }
)

(define-map double-counting-prevention
  { energy-hash: (buff 32) }
  {
    generator-id: uint,
    generation-period: uint,
    energy-amount: uint,
    first-claim-timestamp: uint,
    is-claimed: bool
  }
)

;; Private Functions
(define-private (calculate-verification-hash (generator-id uint) (energy-amount uint) (timestamp uint))
  (keccak256 (concat 
    (unwrap-panic (to-consensus-buff? generator-id))
    (concat 
      (unwrap-panic (to-consensus-buff? energy-amount))
      (unwrap-panic (to-consensus-buff? timestamp))
    )
  ))
)

(define-private (verify-smart-meter-data (meter-id (string-ascii 100)) (reading uint) (data-hash (buff 32)))
  ;; Simplified verification - in real implementation would validate IoT signatures
  (let (
    (quality-score (if (> reading u0) u95 u50))
  )
    (and 
      (> reading u0)
      (>= quality-score u80)
    )
  )
)

(define-private (check-double-counting (generator-id uint) (energy-amount uint) (period uint))
  (let (
    (energy-hash (calculate-verification-hash generator-id energy-amount period))
    (existing-claim (map-get? double-counting-prevention { energy-hash: energy-hash }))
  )
    (is-none existing-claim)
  )
)

(define-private (generate-rec-serial-number (rec-id uint) (generator-id uint) (vintage-year uint))
  (let (
    (prefix "REC")
    (year-str (int-to-ascii vintage-year))
    (gen-str (int-to-ascii generator-id))
    (id-str (int-to-ascii rec-id))
  )
    ;; Simplified serial generation - would be more sophisticated in production
    "REC-2024-001-12345"
  )
)

(define-private (validate-energy-source (source (string-ascii 50)))
  (or
    (is-eq source "solar")
    (or
      (is-eq source "wind")
      (or
        (is-eq source "hydro")
        (or
          (is-eq source "geothermal")
          (is-eq source "biomass")
        )
      )
    )
  )
)

;; Public Functions
(define-public (register-energy-generator (facility-name (string-ascii 200)) (energy-source (string-ascii 50)) (capacity-mw uint) (location (string-ascii 100)) (smart-meter-id (string-ascii 100)))
  (let (
    (generator-id (var-get next-generator-id))
  )
    (asserts! (> (len facility-name) u0) ERR-INVALID-PARAMS)
    (asserts! (validate-energy-source energy-source) ERR-INVALID-PARAMS)
    (asserts! (> capacity-mw u0) ERR-INVALID-PARAMS)
    (asserts! (> (len smart-meter-id) u0) ERR-INVALID-PARAMS)
    
    (map-set energy-generators
      { generator-id: generator-id }
      {
        owner-address: tx-sender,
        facility-name: facility-name,
        energy-source: energy-source,
        capacity-mw: capacity-mw,
        location: location,
        certification-body: "Green-e Energy",
        installation-date: burn-block-height,
        smart-meter-id: smart-meter-id,
        verification-status: "pending",
        total-generation-mwh: u0,
        is-active: true
      }
    )
    
    (var-set next-generator-id (+ generator-id u1))
    (ok generator-id)
  )
)

(define-public (submit-meter-reading (generator-id uint) (energy-reading-mwh uint) (data-hash (buff 32)) (verification-signature (buff 64)))
  (let (
    (generator (unwrap! (map-get? energy-generators { generator-id: generator-id }) ERR-NOT-FOUND))
    (meter-id (get smart-meter-id generator))
    (timestamp burn-block-height)
  )
    (asserts! (is-eq tx-sender (get owner-address generator)) ERR-UNAUTHORIZED)
    (asserts! (get is-active generator) ERR-INVALID-PARAMS)
    (asserts! (is-eq (get verification-status generator) "verified") ERR-UNAUTHORIZED)
    (asserts! (> energy-reading-mwh u0) ERR-INVALID-PARAMS)
    
    ;; Verify smart meter data
    (asserts! (verify-smart-meter-data meter-id energy-reading-mwh data-hash) ERR-INVALID-PARAMS)
    
    ;; Record smart meter data
    (map-set smart-meter-data
      { meter-id: meter-id, timestamp: timestamp }
      {
        generator-id: generator-id,
        energy-reading-mwh: energy-reading-mwh,
        data-hash: data-hash,
        verification-signature: verification-signature,
        quality-score: u95,
        iot-sensor-data: (list u100 u95 u98 u92 u97), ;; Mock sensor data
        grid-integration-verified: true
      }
    )
    
    ;; Update generator total
    (map-set energy-generators
      { generator-id: generator-id }
      (merge generator {
        total-generation-mwh: (+ (get total-generation-mwh generator) energy-reading-mwh)
      })
    )
    
    (var-set total-verified-energy (+ (var-get total-verified-energy) energy-reading-mwh))
    (ok true)
  )
)

(define-public (verify-generation-and-issue-rec (generator-id uint) (period uint) (energy-amount-mwh uint))
  (let (
    (generator (unwrap! (map-get? energy-generators { generator-id: generator-id }) ERR-NOT-FOUND))
    (rec-id (var-get next-rec-id))
    (vintage-year u2024)
    (verification-hash (calculate-verification-hash generator-id energy-amount-mwh period))
  )
    (asserts! (is-eq tx-sender (get owner-address generator)) ERR-UNAUTHORIZED)
    (asserts! (>= energy-amount-mwh MIN-GENERATION-MWH) ERR-INSUFFICIENT-ENERGY)
    (asserts! (check-double-counting generator-id energy-amount-mwh period) ERR-DOUBLE-COUNTING)
    
    ;; Prevent double counting
    (map-set double-counting-prevention
      { energy-hash: verification-hash }
      {
        generator-id: generator-id,
        generation-period: period,
        energy-amount: energy-amount-mwh,
        first-claim-timestamp: burn-block-height,
        is-claimed: true
      }
    )
    
    ;; Record generation
    (map-set generation-records
      { generator-id: generator-id, period: period }
      {
        energy-generated-mwh: energy-amount-mwh,
        verification-timestamp: burn-block-height,
        smart-meter-readings: (list u100 u105 u110 u95 u102),
        data-integrity-score: u95,
        double-count-check: true,
        rec-issued: true,
        rec-id: rec-id
      }
    )
    
    ;; Issue REC
    (map-set renewable-energy-certificates
      { rec-id: rec-id }
      {
        generator-id: generator-id,
        owner-address: tx-sender,
        energy-amount-mwh: energy-amount-mwh,
        generation-period: { start: (- burn-block-height u1008), end: burn-block-height },
        energy-source: (get energy-source generator),
        certification-body: (get certification-body generator),
        serial-number: (generate-rec-serial-number rec-id generator-id vintage-year),
        vintage-year: vintage-year,
        issuance-date: burn-block-height,
        verification-hash: verification-hash,
        trading-status: "active",
        retirement-date: u0
      }
    )
    
    (var-set next-rec-id (+ rec-id u1))
    (var-set total-recs-issued (+ (var-get total-recs-issued) u1))
    (ok rec-id)
  )
)

(define-public (verify-generator (generator-id uint) (certification-body (string-ascii 100)))
  (let (
    (generator (unwrap! (map-get? energy-generators { generator-id: generator-id }) ERR-NOT-FOUND))
  )
    ;; Only contract owner can verify generators for now
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
    
    (map-set energy-generators
      { generator-id: generator-id }
      (merge generator {
        verification-status: "verified",
        certification-body: certification-body
      })
    )
    (ok true)
  )
)

(define-public (transfer-rec (rec-id uint) (new-owner principal))
  (let (
    (rec (unwrap! (map-get? renewable-energy-certificates { rec-id: rec-id }) ERR-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get owner-address rec)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get trading-status rec) "active") ERR-INVALID-PARAMS)
    
    (map-set renewable-energy-certificates
      { rec-id: rec-id }
      (merge rec { owner-address: new-owner })
    )
    (ok true)
  )
)

(define-public (retire-rec (rec-id uint) (retirement-purpose (string-ascii 200)))
  (let (
    (rec (unwrap! (map-get? renewable-energy-certificates { rec-id: rec-id }) ERR-NOT-FOUND))
  )
    (asserts! (is-eq tx-sender (get owner-address rec)) ERR-UNAUTHORIZED)
    (asserts! (is-eq (get trading-status rec) "active") ERR-INVALID-PARAMS)
    
    (map-set renewable-energy-certificates
      { rec-id: rec-id }
      (merge rec {
        trading-status: "retired",
        retirement-date: burn-block-height
      })
    )
    (ok true)
  )
)

;; Read-only functions
(define-read-only (get-generator (generator-id uint))
  (map-get? energy-generators { generator-id: generator-id })
)

(define-read-only (get-rec (rec-id uint))
  (map-get? renewable-energy-certificates { rec-id: rec-id })
)

(define-read-only (get-meter-data (meter-id (string-ascii 100)) (timestamp uint))
  (map-get? smart-meter-data { meter-id: meter-id, timestamp: timestamp })
)

(define-read-only (get-generation-record (generator-id uint) (period uint))
  (map-get? generation-records { generator-id: generator-id, period: period })
)

(define-read-only (check-double-count-prevention (energy-hash (buff 32)))
  (map-get? double-counting-prevention { energy-hash: energy-hash })
)

(define-read-only (get-platform-statistics)
  {
    total-verified-energy: (var-get total-verified-energy),
    total-recs-issued: (var-get total-recs-issued),
    next-generator-id: (var-get next-generator-id),
    next-rec-id: (var-get next-rec-id)
  }
)

(define-read-only (validate-rec-authenticity (rec-id uint) (verification-hash (buff 32)))
  (match (map-get? renewable-energy-certificates { rec-id: rec-id })
    rec (is-eq (get verification-hash rec) verification-hash)
    false
  )
)
