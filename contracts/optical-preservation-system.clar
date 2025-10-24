;; optical-preservation-system

;; ========================================
;; ERROR DEFINITIONS
;; ========================================

(define-constant ERR_ARTIFACT_NOT_LOCATED (err u301))
(define-constant ERR_ARTIFACT_ALREADY_EXISTS (err u302))
(define-constant ERR_DESIGNATION_INVALID (err u303))
(define-constant ERR_PARAM_OUT_OF_RANGE (err u304))
(define-constant ERR_UNAUTHORIZED_ACTION (err u305))
(define-constant ERR_LOCATION_INVALID (err u306))
(define-constant ERR_OPERATION_FORBIDDEN (err u307))
(define-constant ERR_VIEW_DENIED (err u308))
(define-constant ERR_TOKEN_VERIFICATION_FAILED (err u309))
(define-constant ERR_PRINCIPAL_FORMAT_ERROR (err u310))
(define-constant ERR_PREFERENCE_ALREADY_SET (err u311))
(define-constant ERR_PREFERENCE_ABSENT (err u312))

;; ========================================
;; SYSTEM CONFIGURATION
;; ========================================

(define-constant PROTOCOL_ADMINISTRATOR tx-sender)

;; ========================================
;; GLOBAL STATE TRACKING
;; ========================================

(define-data-var total-artifact-entries uint u0)

;; ========================================
;; PRIMARY STORAGE STRUCTURES
;; ========================================

(define-map quantum-artifact-records
  { artifact-id: uint }
  {
    artifact-designation: (string-ascii 64),
    current-custodian: principal,
    mass-value: uint,
    genesis-block: uint,
    source-location: (string-ascii 32),
    metadata-details: (string-ascii 128),
    classification-markers: (list 10 (string-ascii 32))
  }
)

(define-map custodian-desire-tracking
  { desire-owner: principal, desired-artifact: uint }
  {
    desire-timestamp: uint,
    last-update-timestamp: uint
  }
)

(define-map observation-permission-table
  { artifact-id: uint, observer-identity: principal }
  { 
    permission-status: bool,
    permission-provider: principal,
    provision-block: uint
  }
)

;; ========================================
;; PRIVATE VALIDATION UTILITIES
;; ========================================

(define-private (is-marker-valid (marker (string-ascii 32)))
  (and 
    (> (len marker) u0)
    (< (len marker) u33)
  )
)

(define-private (are-all-markers-valid (marker-set (list 10 (string-ascii 32))))
  (and
    (> (len marker-set) u0)
    (<= (len marker-set) u10)
    (is-eq (len (filter is-marker-valid marker-set)) (len marker-set))
  )
)

(define-private (does-artifact-exist (artifact-id uint))
  (is-some (map-get? quantum-artifact-records { artifact-id: artifact-id }))
)

(define-private (is-principal-custodian (artifact-id uint) (principal-to-check principal))
  (match (map-get? quantum-artifact-records { artifact-id: artifact-id })
    artifact-data (is-eq (get current-custodian artifact-data) principal-to-check)
    false
  )
)

(define-private (is-principal-valid (target-principal principal))
  (not (is-eq target-principal 'ST000000000000000000002AMW42H))
)

(define-private (has-observation-rights (artifact-id uint) (observer principal))
  (match (map-get? observation-permission-table { artifact-id: artifact-id, observer-identity: observer })
    permission-data (get permission-status permission-data)
    false
  )
)

(define-private (is-in-desire-list (artifact-id uint) (desire-owner principal))
  (is-some (map-get? custodian-desire-tracking { desire-owner: desire-owner, desired-artifact: artifact-id }))
)

;; ========================================
;; ADVANCED SECURITY OPERATIONS
;; ========================================

(define-public (execute-multifactor-verification (artifact-id uint) (verification-code uint) (operation-identifier (string-ascii 32)))
  (let
    (
      (artifact-data (unwrap! (map-get? quantum-artifact-records { artifact-id: artifact-id }) ERR_ARTIFACT_NOT_LOCATED))
      (permission-data (unwrap! (map-get? observation-permission-table { artifact-id: artifact-id, observer-identity: tx-sender }) ERR_VIEW_DENIED))
      (computed-hash (+ artifact-id block-height (get mass-value artifact-data)))
    )
    (asserts! (does-artifact-exist artifact-id) ERR_ARTIFACT_NOT_LOCATED)
    (asserts! (has-observation-rights artifact-id tx-sender) ERR_VIEW_DENIED)
    (asserts! (> (len operation-identifier) u0) ERR_DESIGNATION_INVALID)
    (asserts! (< (len operation-identifier) u33) ERR_DESIGNATION_INVALID)
    (asserts! (> verification-code u0) ERR_TOKEN_VERIFICATION_FAILED)

    (asserts! (is-eq (mod computed-hash u1000) (mod verification-code u1000)) ERR_TOKEN_VERIFICATION_FAILED)

    (map-set observation-permission-table
      { artifact-id: artifact-id, observer-identity: tx-sender }
      (merge permission-data { provision-block: block-height })
    )

    (ok computed-hash)
  )
)

(define-public (record-interaction-log (artifact-id uint) (interaction-category (string-ascii 32)) (log-description (string-ascii 96)))
  (let
    (
      (artifact-data (unwrap! (map-get? quantum-artifact-records { artifact-id: artifact-id }) ERR_ARTIFACT_NOT_LOCATED))
    )
    (asserts! (does-artifact-exist artifact-id) ERR_ARTIFACT_NOT_LOCATED)
    (asserts! (has-observation-rights artifact-id tx-sender) ERR_VIEW_DENIED)
    (asserts! (> (len interaction-category) u0) ERR_DESIGNATION_INVALID)
    (asserts! (< (len interaction-category) u33) ERR_DESIGNATION_INVALID)
    (asserts! (> (len log-description) u0) ERR_DESIGNATION_INVALID)
    (asserts! (< (len log-description) u97) ERR_DESIGNATION_INVALID)

    (map-set observation-permission-table
      { artifact-id: artifact-id, observer-identity: tx-sender }
      { 
        permission-status: true,
        permission-provider: tx-sender,
        provision-block: block-height
      }
    )

    (ok block-height)
  )
)

(define-public (perform-integrity-verification (artifact-id uint))
  (let
    (
      (artifact-data (unwrap! (map-get? quantum-artifact-records { artifact-id: artifact-id }) ERR_ARTIFACT_NOT_LOCATED))
      (custodian-permission (map-get? observation-permission-table { artifact-id: artifact-id, observer-identity: (get current-custodian artifact-data) }))
    )
    (asserts! (does-artifact-exist artifact-id) ERR_ARTIFACT_NOT_LOCATED)
    (asserts! (is-principal-custodian artifact-id tx-sender) ERR_UNAUTHORIZED_ACTION)

    (asserts! (is-some custodian-permission) ERR_VIEW_DENIED)
    (asserts! (and (> (len (get artifact-designation artifact-data)) u0) (< (len (get artifact-designation artifact-data)) u65)) ERR_DESIGNATION_INVALID)
    (asserts! (and (> (get mass-value artifact-data) u0) (< (get mass-value artifact-data) u1000000000)) ERR_PARAM_OUT_OF_RANGE)
    (asserts! (and (> (len (get source-location artifact-data)) u0) (< (len (get source-location artifact-data)) u33)) ERR_LOCATION_INVALID)
    (asserts! (and (> (len (get metadata-details artifact-data)) u0) (< (len (get metadata-details artifact-data)) u129)) ERR_DESIGNATION_INVALID)
    (asserts! (are-all-markers-valid (get classification-markers artifact-data)) ERR_DESIGNATION_INVALID)

    (ok true)
  )
)

(define-public (execute-emergency-transfer (artifact-id uint) (emergency-custodian principal) (justification-text (string-ascii 64)))
  (let
    (
      (artifact-data (unwrap! (map-get? quantum-artifact-records { artifact-id: artifact-id }) ERR_ARTIFACT_NOT_LOCATED))
    )
    (asserts! (is-eq tx-sender PROTOCOL_ADMINISTRATOR) ERR_UNAUTHORIZED_ACTION)
    (asserts! (does-artifact-exist artifact-id) ERR_ARTIFACT_NOT_LOCATED)
    (asserts! (is-principal-valid emergency-custodian) ERR_PRINCIPAL_FORMAT_ERROR)
    (asserts! (> (len justification-text) u0) ERR_DESIGNATION_INVALID)
    (asserts! (< (len justification-text) u65) ERR_DESIGNATION_INVALID)
    (asserts! (not (is-eq emergency-custodian (get current-custodian artifact-data))) ERR_TOKEN_VERIFICATION_FAILED)

    (map-set quantum-artifact-records
      { artifact-id: artifact-id }
      (merge artifact-data { current-custodian: emergency-custodian })
    )

    (map-set observation-permission-table
      { artifact-id: artifact-id, observer-identity: emergency-custodian }
      {
        permission-status: true,
        permission-provider: PROTOCOL_ADMINISTRATOR,
        provision-block: block-height
      }
    )
    (ok true)
  )
)


;; ========================================
;; PUBLIC WRITE OPERATIONS
;; ========================================

(define-public (catalog-new-artifact (designation (string-ascii 64)) (mass uint) (location (string-ascii 32)) 
                                     (metadata (string-ascii 128)) (markers (list 10 (string-ascii 32))))
  (let
    (
      (new-artifact-id (+ (var-get total-artifact-entries) u1))
    )
    (asserts! (> (len designation) u0) ERR_DESIGNATION_INVALID)
    (asserts! (< (len designation) u65) ERR_DESIGNATION_INVALID)
    (asserts! (> mass u0) ERR_PARAM_OUT_OF_RANGE)
    (asserts! (< mass u1000000000) ERR_PARAM_OUT_OF_RANGE)
    (asserts! (> (len location) u0) ERR_LOCATION_INVALID)
    (asserts! (< (len location) u33) ERR_LOCATION_INVALID)
    (asserts! (> (len metadata) u0) ERR_DESIGNATION_INVALID)
    (asserts! (< (len metadata) u129) ERR_DESIGNATION_INVALID)
    (asserts! (are-all-markers-valid markers) ERR_DESIGNATION_INVALID)

    (map-insert quantum-artifact-records
      { artifact-id: new-artifact-id }
      {
        artifact-designation: designation,
        current-custodian: tx-sender,
        mass-value: mass,
        genesis-block: block-height,
        source-location: location,
        metadata-details: metadata,
        classification-markers: markers
      }
    )

    (map-insert observation-permission-table
      { artifact-id: new-artifact-id, observer-identity: tx-sender }
      { 
        permission-status: true,
        permission-provider: tx-sender,
        provision-block: block-height
      }
    )
    (var-set total-artifact-entries new-artifact-id)
    (ok new-artifact-id)
  )
)

(define-public (authorize-observer (artifact-id uint) (observer principal))
  (let
    (
      (artifact-data (unwrap! (map-get? quantum-artifact-records { artifact-id: artifact-id }) ERR_ARTIFACT_NOT_LOCATED))
    )
    (asserts! (does-artifact-exist artifact-id) ERR_ARTIFACT_NOT_LOCATED)
    (asserts! (is-principal-custodian artifact-id tx-sender) ERR_UNAUTHORIZED_ACTION)
    (asserts! (not (is-eq observer tx-sender)) ERR_TOKEN_VERIFICATION_FAILED)

    (map-set observation-permission-table
      { artifact-id: artifact-id, observer-identity: observer }
      { 
        permission-status: true,
        permission-provider: tx-sender,
        provision-block: block-height
      }
    )
    (ok true)
  )
)

(define-public (remove-observer-authorization (artifact-id uint) (observer principal))
  (let
    (
      (artifact-data (unwrap! (map-get? quantum-artifact-records { artifact-id: artifact-id }) ERR_ARTIFACT_NOT_LOCATED))
      (permission-data (unwrap! (map-get? observation-permission-table { artifact-id: artifact-id, observer-identity: observer }) ERR_UNAUTHORIZED_ACTION))
    )
    (asserts! (does-artifact-exist artifact-id) ERR_ARTIFACT_NOT_LOCATED)
    (asserts! (is-principal-custodian artifact-id tx-sender) ERR_UNAUTHORIZED_ACTION)
    (asserts! (not (is-eq observer tx-sender)) ERR_TOKEN_VERIFICATION_FAILED)

    (map-delete observation-permission-table { artifact-id: artifact-id, observer-identity: observer })
    (if (is-in-desire-list artifact-id observer)
      (map-delete custodian-desire-tracking { desire-owner: observer, desired-artifact: artifact-id })
      true
    )
    (ok true)
  )
)

(define-public (reassign-custodian (artifact-id uint) (next-custodian principal))
  (let
    (
      (artifact-data (unwrap! (map-get? quantum-artifact-records { artifact-id: artifact-id }) ERR_ARTIFACT_NOT_LOCATED))
    )
    (asserts! (does-artifact-exist artifact-id) ERR_ARTIFACT_NOT_LOCATED)
    (asserts! (is-principal-custodian artifact-id tx-sender) ERR_UNAUTHORIZED_ACTION)
    (asserts! (not (is-eq next-custodian tx-sender)) ERR_TOKEN_VERIFICATION_FAILED)
    (asserts! (is-principal-valid next-custodian) ERR_PRINCIPAL_FORMAT_ERROR)

    (map-set quantum-artifact-records
      { artifact-id: artifact-id }
      (merge artifact-data { current-custodian: next-custodian })
    )

    (map-set observation-permission-table
      { artifact-id: artifact-id, observer-identity: next-custodian }
      {
        permission-status: true,
        permission-provider: tx-sender,
        provision-block: block-height
      }
    )
    (ok true)
  )
)

(define-public (update-artifact-parameters (artifact-id uint) (updated-designation (string-ascii 64)) (updated-mass uint) 
                                          (updated-location (string-ascii 32)) (updated-metadata (string-ascii 128)) 
                                          (updated-markers (list 10 (string-ascii 32))))
  (let
    (
      (artifact-data (unwrap! (map-get? quantum-artifact-records { artifact-id: artifact-id }) ERR_ARTIFACT_NOT_LOCATED))
    )
    (asserts! (does-artifact-exist artifact-id) ERR_ARTIFACT_NOT_LOCATED)
    (asserts! (is-eq (get current-custodian artifact-data) tx-sender) ERR_UNAUTHORIZED_ACTION)
    (asserts! (> (len updated-designation) u0) ERR_DESIGNATION_INVALID)
    (asserts! (< (len updated-designation) u65) ERR_DESIGNATION_INVALID)
    (asserts! (> updated-mass u0) ERR_PARAM_OUT_OF_RANGE)
    (asserts! (< updated-mass u1000000000) ERR_PARAM_OUT_OF_RANGE)
    (asserts! (> (len updated-location) u0) ERR_LOCATION_INVALID)
    (asserts! (< (len updated-location) u33) ERR_LOCATION_INVALID)
    (asserts! (> (len updated-metadata) u0) ERR_DESIGNATION_INVALID)
    (asserts! (< (len updated-metadata) u129) ERR_DESIGNATION_INVALID)
    (asserts! (are-all-markers-valid updated-markers) ERR_DESIGNATION_INVALID)

    (map-set quantum-artifact-records
      { artifact-id: artifact-id }
      (merge artifact-data { 
        artifact-designation: updated-designation, 
        mass-value: updated-mass, 
        source-location: updated-location, 
        metadata-details: updated-metadata, 
        classification-markers: updated-markers 
      })
    )
    (ok true)
  )
)


