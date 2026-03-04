;; Dog Bark Alert System Contract
;; Escalates infrastructure incidents based on bark frequency and pitch analysis

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-bark-data (err u102))
(define-constant err-already-resolved (err u103))
(define-constant err-invalid-severity (err u104))
(define-constant err-unauthorized (err u105))
(define-constant err-invalid-frequency (err u106))
(define-constant err-invalid-pitch (err u107))

;; Severity levels
(define-constant severity-low u1)
(define-constant severity-medium u2)
(define-constant severity-high u3)
(define-constant severity-critical u4)
(define-constant severity-emergency u5)

;; Thresholds for bark analysis
(define-constant frequency-threshold-medium u5)
(define-constant frequency-threshold-high u10)
(define-constant frequency-threshold-critical u15)
(define-constant pitch-threshold-medium u50)
(define-constant pitch-threshold-high u75)
(define-constant pitch-threshold-critical u90)

;; Data Variables
(define-data-var total-bark-events uint u0)
(define-data-var total-alerts uint u0)
(define-data-var total-resolved-alerts uint u0)
(define-data-var alert-counter uint u0)

;; Data Maps

;; Store bark events
(define-map bark-events
  { event-id: uint }
  {
    frequency: uint,
    pitch: uint,
    timestamp: uint,
    block-height: uint,
    observer: principal,
    duration: uint
  }
)

;; Store alert incidents
(define-map alerts
  { alert-id: uint }
  {
    bark-event-id: uint,
    severity-level: uint,
    title: (string-ascii 64),
    description: (string-ascii 256),
    timestamp: uint,
    reporter: principal,
    is-resolved: bool,
    resolved-by: (optional principal),
    resolution-timestamp: (optional uint),
    escalation-count: uint
  }
)

;; Map bark events to generated alerts
(define-map event-to-alerts
  { event-id: uint }
  { alert-ids: (list 10 uint) }
)

;; Track alerts by severity
(define-map alerts-by-severity
  { severity: uint }
  { alert-ids: (list 100 uint), count: uint }
)

;; Track reporter's alerts
(define-map reporter-alerts
  { reporter: principal }
  { alert-ids: (list 100 uint), total: uint }
)

;; Private Functions

;; Calculate severity based on frequency and pitch
(define-private (calculate-severity (frequency uint) (pitch uint))
  (let
    (
      (frequency-score (if (>= frequency frequency-threshold-critical)
                          u40
                          (if (>= frequency frequency-threshold-high)
                              u30
                              (if (>= frequency frequency-threshold-medium)
                                  u20
                                  u10))))
      (pitch-score (if (>= pitch pitch-threshold-critical)
                      u60
                      (if (>= pitch pitch-threshold-high)
                          u45
                          (if (>= pitch pitch-threshold-medium)
                              u30
                              u15))))
      (total-score (+ frequency-score pitch-score))
    )
    (if (>= total-score u90)
        severity-emergency
        (if (>= total-score u70)
            severity-critical
            (if (>= total-score u50)
                severity-high
                (if (>= total-score u30)
                    severity-medium
                    severity-low))))
  )
)

;; Validate bark event data
(define-private (validate-bark-data (frequency uint) (pitch uint) (duration uint))
  (and
    (> frequency u0)
    (<= frequency u100)
    (> pitch u0)
    (<= pitch u100)
    (> duration u0)
    (<= duration u3600)
  )
)

;; Validate severity level
(define-private (validate-severity (severity uint))
  (and
    (>= severity severity-low)
    (<= severity severity-emergency)
  )
)

;; Public Functions

;; Record a bark event
(define-public (record-bark-event (frequency uint) (pitch uint) (duration uint))
  (let
    (
      (event-id (+ (var-get total-bark-events) u1))
      (caller tx-sender)
    )
    (asserts! (validate-bark-data frequency pitch duration) err-invalid-bark-data)
    (asserts! (> frequency u0) err-invalid-frequency)
    (asserts! (> pitch u0) err-invalid-pitch)
    
    ;; Store the bark event
    (map-set bark-events
      { event-id: event-id }
      {
        frequency: frequency,
        pitch: pitch,
        timestamp: stacks-block-height,
        block-height: stacks-block-height,
        observer: caller,
        duration: duration
      }
    )
    
    ;; Update counter
    (var-set total-bark-events event-id)
    
    (ok event-id)
  )
)

;; Create alert from bark event
(define-public (create-alert (bark-event-id uint) (title (string-ascii 64)) (description (string-ascii 256)))
  (let
    (
      (alert-id (+ (var-get alert-counter) u1))
      (caller tx-sender)
      (bark-data (unwrap! (map-get? bark-events { event-id: bark-event-id }) err-not-found))
      (calculated-severity (calculate-severity (get frequency bark-data) (get pitch bark-data)))
    )
    ;; Store the alert
    (map-set alerts
      { alert-id: alert-id }
      {
        bark-event-id: bark-event-id,
        severity-level: calculated-severity,
        title: title,
        description: description,
        timestamp: stacks-block-height,
        reporter: caller,
        is-resolved: false,
        resolved-by: none,
        resolution-timestamp: none,
        escalation-count: u0
      }
    )
    
    ;; Link event to alert
    (match (map-get? event-to-alerts { event-id: bark-event-id })
      existing-alerts
        (map-set event-to-alerts
          { event-id: bark-event-id }
          { alert-ids: (unwrap-panic (as-max-len? (append (get alert-ids existing-alerts) alert-id) u10)) }
        )
      (map-set event-to-alerts
        { event-id: bark-event-id }
        { alert-ids: (list alert-id) }
      )
    )
    
    ;; Track by severity
    (match (map-get? alerts-by-severity { severity: calculated-severity })
      severity-data
        (map-set alerts-by-severity
          { severity: calculated-severity }
          {
            alert-ids: (unwrap-panic (as-max-len? (append (get alert-ids severity-data) alert-id) u100)),
            count: (+ (get count severity-data) u1)
          }
        )
      (map-set alerts-by-severity
        { severity: calculated-severity }
        { alert-ids: (list alert-id), count: u1 }
      )
    )
    
    ;; Track by reporter
    (match (map-get? reporter-alerts { reporter: caller })
      reporter-data
        (map-set reporter-alerts
          { reporter: caller }
          {
            alert-ids: (unwrap-panic (as-max-len? (append (get alert-ids reporter-data) alert-id) u100)),
            total: (+ (get total reporter-data) u1)
          }
        )
      (map-set reporter-alerts
        { reporter: caller }
        { alert-ids: (list alert-id), total: u1 }
      )
    )
    
    ;; Update counters
    (var-set alert-counter alert-id)
    (var-set total-alerts (+ (var-get total-alerts) u1))
    
    (ok alert-id)
  )
)

;; Resolve an alert
(define-public (resolve-alert (alert-id uint))
  (let
    (
      (caller tx-sender)
      (alert-data (unwrap! (map-get? alerts { alert-id: alert-id }) err-not-found))
    )
    (asserts! (not (get is-resolved alert-data)) err-already-resolved)
    
    ;; Update alert status
    (map-set alerts
      { alert-id: alert-id }
      (merge alert-data {
        is-resolved: true,
        resolved-by: (some caller),
        resolution-timestamp: (some stacks-block-height)
      })
    )
    
    ;; Update resolved counter
    (var-set total-resolved-alerts (+ (var-get total-resolved-alerts) u1))
    
    (ok true)
  )
)

;; Escalate an alert
(define-public (escalate-alert (alert-id uint))
  (let
    (
      (alert-data (unwrap! (map-get? alerts { alert-id: alert-id }) err-not-found))
      (current-escalations (get escalation-count alert-data))
    )
    (asserts! (not (get is-resolved alert-data)) err-already-resolved)
    
    ;; Update escalation count
    (map-set alerts
      { alert-id: alert-id }
      (merge alert-data {
        escalation-count: (+ current-escalations u1)
      })
    )
    
    (ok (+ current-escalations u1))
  )
)

;; Read-only Functions

;; Get bark event details
(define-read-only (get-bark-event (event-id uint))
  (map-get? bark-events { event-id: event-id })
)

;; Get alert details
(define-read-only (get-alert (alert-id uint))
  (map-get? alerts { alert-id: alert-id })
)

;; Get alerts for a bark event
(define-read-only (get-event-alerts (event-id uint))
  (map-get? event-to-alerts { event-id: event-id })
)

;; Get alerts by severity
(define-read-only (get-alerts-by-severity (severity uint))
  (map-get? alerts-by-severity { severity: severity })
)

;; Get reporter's alerts
(define-read-only (get-reporter-alerts (reporter principal))
  (map-get? reporter-alerts { reporter: reporter })
)

;; Get total bark events
(define-read-only (get-total-bark-events)
  (ok (var-get total-bark-events))
)

;; Get total alerts
(define-read-only (get-total-alerts)
  (ok (var-get total-alerts))
)

;; Get total resolved alerts
(define-read-only (get-total-resolved-alerts)
  (ok (var-get total-resolved-alerts))
)

;; Get system statistics
(define-read-only (get-statistics)
  (ok {
    total-bark-events: (var-get total-bark-events),
    total-alerts: (var-get total-alerts),
    total-resolved: (var-get total-resolved-alerts),
    alert-counter: (var-get alert-counter)
  })
)

;; Calculate severity for given bark parameters
(define-read-only (preview-severity (frequency uint) (pitch uint))
  (ok (calculate-severity frequency pitch))
)

;; title: dog-bark-alert-system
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

