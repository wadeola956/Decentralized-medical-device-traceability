;; Medical Device Tracking Verifier Smart Contract
;; Records manufacturing info, tracks distribution, verifies authenticity at hospitals,
;; manages recalls, and generates compliance reports

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-status (err u104))
(define-constant err-device-recalled (err u105))
(define-constant err-invalid-transfer (err u106))
(define-constant err-not-manufacturer (err u107))
(define-constant err-not-hospital (err u108))

;; Data Variables
(define-data-var manufacturer-count uint u0)
(define-data-var hospital-count uint u0)
(define-data-var device-count uint u0)
(define-data-var recall-count uint u0)
(define-data-var total-devices-verified uint u0)

;; Data Maps
(define-map manufacturers
  principal
  {
    name: (string-ascii 100),
    registration-number: (string-ascii 50),
    registered-at: uint,
    total-devices: uint,
    active: bool,
    compliance-score: uint
  }
)

(define-map hospitals
  principal
  {
    name: (string-ascii 100),
    facility-id: (string-ascii 50),
    registered-at: uint,
    devices-verified: uint,
    active: bool
  }
)

(define-map devices
  (string-ascii 100) ;; UDI (Unique Device Identifier)
  {
    manufacturer: principal,
    device-name: (string-ascii 100),
    batch-number: (string-ascii 50),
    manufacturing-date: uint,
    expiration-date: uint,
    current-holder: principal,
    status: (string-ascii 20),
    recall-status: bool,
    implanted: bool,
    patient-id: (optional (string-ascii 50))
  }
)

(define-map device-transfers
  { udi: (string-ascii 100), transfer-id: uint }
  {
    from: principal,
    to: principal,
    transfer-date: uint,
    location: (string-ascii 100),
    verified: bool
  }
)

(define-map device-transfer-count
  (string-ascii 100)
  uint
)

(define-map recalls
  uint
  {
    recall-id: uint,
    manufacturer: principal,
    reason: (string-ascii 200),
    severity: (string-ascii 20),
    initiated-at: uint,
    affected-batch: (string-ascii 50),
    devices-affected: uint,
    devices-recovered: uint,
    status: (string-ascii 20)
  }
)

(define-map device-recall-status
  (string-ascii 100)
  uint ;; recall-id if recalled
)

(define-map compliance-records
  { entity: principal, record-id: uint }
  {
    record-type: (string-ascii 50),
    description: (string-ascii 200),
    timestamp: uint,
    verified-by: principal
  }
)

(define-map compliance-record-count
  principal
  uint
)

(define-map hospital-recall-acknowledgments
  { hospital: principal, recall-id: uint }
  {
    acknowledged: bool,
    acknowledged-at: uint,
    devices-identified: uint
  }
)

;; Read-only functions
(define-read-only (get-manufacturer (mfg-addr principal))
  (map-get? manufacturers mfg-addr)
)

(define-read-only (get-hospital (hospital-addr principal))
  (map-get? hospitals hospital-addr)
)

(define-read-only (get-device (udi (string-ascii 100)))
  (map-get? devices udi)
)

(define-read-only (get-device-transfer (udi (string-ascii 100)) (transfer-id uint))
  (map-get? device-transfers { udi: udi, transfer-id: transfer-id })
)

(define-read-only (get-device-transfer-count (udi (string-ascii 100)))
  (default-to u0 (map-get? device-transfer-count udi))
)

(define-read-only (get-recall (recall-id uint))
  (map-get? recalls recall-id)
)

(define-read-only (is-device-recalled (udi (string-ascii 100)))
  (is-some (map-get? device-recall-status udi))
)

(define-read-only (get-device-recall-id (udi (string-ascii 100)))
  (map-get? device-recall-status udi)
)

(define-read-only (get-compliance-record (entity principal) (record-id uint))
  (map-get? compliance-records { entity: entity, record-id: record-id })
)

(define-read-only (get-compliance-record-count (entity principal))
  (default-to u0 (map-get? compliance-record-count entity))
)

(define-read-only (get-recall-acknowledgment (hospital-addr principal) (recall-id uint))
  (map-get? hospital-recall-acknowledgments { hospital: hospital-addr, recall-id: recall-id })
)

(define-read-only (get-statistics)
  (ok {
    manufacturers: (var-get manufacturer-count),
    hospitals: (var-get hospital-count),
    devices: (var-get device-count),
    recalls: (var-get recall-count),
    verifications: (var-get total-devices-verified)
  })
)

;; Public functions
(define-public (register-manufacturer (name (string-ascii 100)) (reg-number (string-ascii 50)))
  (let
    (
      (mfg-addr tx-sender)
    )
    (asserts! (is-none (map-get? manufacturers mfg-addr)) err-already-exists)
    (map-set manufacturers mfg-addr
      {
        name: name,
        registration-number: reg-number,
        registered-at: block-height,
        total-devices: u0,
        active: true,
        compliance-score: u100
      }
    )
    (var-set manufacturer-count (+ (var-get manufacturer-count) u1))
    (ok true)
  )
)

(define-public (register-hospital (name (string-ascii 100)) (facility-id (string-ascii 50)))
  (let
    (
      (hospital-addr tx-sender)
    )
    (asserts! (is-none (map-get? hospitals hospital-addr)) err-already-exists)
    (map-set hospitals hospital-addr
      {
        name: name,
        facility-id: facility-id,
        registered-at: block-height,
        devices-verified: u0,
        active: true
      }
    )
    (var-set hospital-count (+ (var-get hospital-count) u1))
    (ok true)
  )
)

(define-public (register-device
  (udi (string-ascii 100))
  (device-name (string-ascii 100))
  (batch-number (string-ascii 50))
  (manufacturing-date uint)
  (expiration-date uint)
  )
  (let
    (
      (mfg-addr tx-sender)
      (mfg-data (unwrap! (map-get? manufacturers mfg-addr) err-not-manufacturer))
    )
    (asserts! (get active mfg-data) err-unauthorized)
    (asserts! (is-none (map-get? devices udi)) err-already-exists)
    
    (map-set devices udi
      {
        manufacturer: mfg-addr,
        device-name: device-name,
        batch-number: batch-number,
        manufacturing-date: manufacturing-date,
        expiration-date: expiration-date,
        current-holder: mfg-addr,
        status: "manufactured",
        recall-status: false,
        implanted: false,
        patient-id: none
      }
    )
    
    (map-set manufacturers mfg-addr
      (merge mfg-data
        { total-devices: (+ (get total-devices mfg-data) u1) }
      )
    )
    
    (var-set device-count (+ (var-get device-count) u1))
    (ok true)
  )
)

(define-public (transfer-device
  (udi (string-ascii 100))
  (to principal)
  (location (string-ascii 100))
  )
  (let
    (
      (device-data (unwrap! (map-get? devices udi) err-not-found))
      (transfer-count (get-device-transfer-count udi))
      (new-transfer-id (+ transfer-count u1))
    )
    (asserts! (is-eq (get current-holder device-data) tx-sender) err-unauthorized)
    (asserts! (not (get recall-status device-data)) err-device-recalled)
    (asserts! (not (get implanted device-data)) err-invalid-transfer)
    
    (map-set device-transfers
      { udi: udi, transfer-id: new-transfer-id }
      {
        from: tx-sender,
        to: to,
        transfer-date: block-height,
        location: location,
        verified: false
      }
    )
    
    (map-set device-transfer-count udi new-transfer-id)
    
    (map-set devices udi
      (merge device-data
        {
          current-holder: to,
          status: "in-transit"
        }
      )
    )
    
    (ok new-transfer-id)
  )
)

(define-public (verify-device (udi (string-ascii 100)))
  (let
    (
      (device-data (unwrap! (map-get? devices udi) err-not-found))
      (hospital-addr tx-sender)
      (hospital-data (unwrap! (map-get? hospitals hospital-addr) err-not-hospital))
    )
    (asserts! (get active hospital-data) err-unauthorized)
    (asserts! (is-eq (get current-holder device-data) hospital-addr) err-unauthorized)
    
    (map-set devices udi
      (merge device-data
        { status: "verified" }
      )
    )
    
    (map-set hospitals hospital-addr
      (merge hospital-data
        { devices-verified: (+ (get devices-verified hospital-data) u1) }
      )
    )
    
    (var-set total-devices-verified (+ (var-get total-devices-verified) u1))
    (ok true)
  )
)

(define-public (implant-device
  (udi (string-ascii 100))
  (patient-id (string-ascii 50))
  )
  (let
    (
      (device-data (unwrap! (map-get? devices udi) err-not-found))
      (hospital-addr tx-sender)
    )
    (asserts! (is-some (map-get? hospitals hospital-addr)) err-not-hospital)
    (asserts! (is-eq (get current-holder device-data) hospital-addr) err-unauthorized)
    (asserts! (not (get recall-status device-data)) err-device-recalled)
    (asserts! (is-eq (get status device-data) "verified") err-invalid-status)
    
    (map-set devices udi
      (merge device-data
        {
          status: "implanted",
          implanted: true,
          patient-id: (some patient-id)
        }
      )
    )
    
    (ok true)
  )
)

(define-public (initiate-recall
  (reason (string-ascii 200))
  (severity (string-ascii 20))
  (affected-batch (string-ascii 50))
  (estimated-devices uint)
  )
  (let
    (
      (mfg-addr tx-sender)
      (recall-id (+ (var-get recall-count) u1))
    )
    (asserts! (is-some (map-get? manufacturers mfg-addr)) err-not-manufacturer)
    
    (map-set recalls recall-id
      {
        recall-id: recall-id,
        manufacturer: mfg-addr,
        reason: reason,
        severity: severity,
        initiated-at: block-height,
        affected-batch: affected-batch,
        devices-affected: estimated-devices,
        devices-recovered: u0,
        status: "active"
      }
    )
    
    (var-set recall-count recall-id)
    (ok recall-id)
  )
)

(define-public (mark-device-recalled (udi (string-ascii 100)) (recall-id uint))
  (let
    (
      (device-data (unwrap! (map-get? devices udi) err-not-found))
      (recall-data (unwrap! (map-get? recalls recall-id) err-not-found))
    )
    (asserts! (is-eq (get manufacturer device-data) tx-sender) err-unauthorized)
    (asserts! (is-eq (get manufacturer recall-data) tx-sender) err-unauthorized)
    
    (map-set devices udi
      (merge device-data
        {
          recall-status: true,
          status: "recalled"
        }
      )
    )
    
    (map-set device-recall-status udi recall-id)
    
    (ok true)
  )
)

(define-public (acknowledge-recall
  (recall-id uint)
  (devices-identified uint)
  )
  (let
    (
      (hospital-addr tx-sender)
    )
    (asserts! (is-some (map-get? hospitals hospital-addr)) err-not-hospital)
    (asserts! (is-some (map-get? recalls recall-id)) err-not-found)
    
    (map-set hospital-recall-acknowledgments
      { hospital: hospital-addr, recall-id: recall-id }
      {
        acknowledged: true,
        acknowledged-at: block-height,
        devices-identified: devices-identified
      }
    )
    
    (ok true)
  )
)

(define-public (update-device-status
  (udi (string-ascii 100))
  (new-status (string-ascii 20))
  )
  (let
    (
      (device-data (unwrap! (map-get? devices udi) err-not-found))
    )
    (asserts! (is-eq (get current-holder device-data) tx-sender) err-unauthorized)
    
    (map-set devices udi
      (merge device-data { status: new-status })
    )
    (ok true)
  )
)

(define-public (add-compliance-record
  (entity principal)
  (record-type (string-ascii 50))
  (description (string-ascii 200))
  )
  (let
    (
      (record-count (get-compliance-record-count entity))
      (new-record-id (+ record-count u1))
    )
    (asserts! (is-eq contract-owner tx-sender) err-owner-only)
    
    (map-set compliance-records
      { entity: entity, record-id: new-record-id }
      {
        record-type: record-type,
        description: description,
        timestamp: block-height,
        verified-by: tx-sender
      }
    )
    
    (map-set compliance-record-count entity new-record-id)
    (ok new-record-id)
  )
)

(define-public (update-manufacturer-compliance (mfg-addr principal) (new-score uint))
  (let
    (
      (mfg-data (unwrap! (map-get? manufacturers mfg-addr) err-not-found))
    )
    (asserts! (is-eq contract-owner tx-sender) err-owner-only)
    (asserts! (<= new-score u100) err-invalid-status)
    
    (map-set manufacturers mfg-addr
      (merge mfg-data { compliance-score: new-score })
    )
    (ok true)
  )
)

(define-public (revoke-manufacturer (mfg-addr principal))
  (let
    (
      (mfg-data (unwrap! (map-get? manufacturers mfg-addr) err-not-found))
    )
    (asserts! (is-eq contract-owner tx-sender) err-owner-only)
    
    (map-set manufacturers mfg-addr
      (merge mfg-data { active: false })
    )
    (ok true)
  )
)

(define-public (close-recall (recall-id uint))
  (let
    (
      (recall-data (unwrap! (map-get? recalls recall-id) err-not-found))
    )
    (asserts! (is-eq (get manufacturer recall-data) tx-sender) err-unauthorized)
    
    (map-set recalls recall-id
      (merge recall-data { status: "closed" })
    )
    (ok true)
  )
)


;; title: device-tracking-verifier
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

