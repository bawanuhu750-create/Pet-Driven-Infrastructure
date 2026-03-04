;; Hamster Wheel Metrics Contract
;; Correlates pet exercise activity with CPU utilization patterns

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-metrics (err u102))
(define-constant err-invalid-speed (err u103))
(define-constant err-invalid-duration (err u104))
(define-constant err-invalid-correlation (err u105))
(define-constant err-insufficient-data (err u106))

;; Performance thresholds
(define-constant speed-threshold-low u10)
(define-constant speed-threshold-medium u25)
(define-constant speed-threshold-high u50)
(define-constant speed-threshold-critical u75)
(define-constant cpu-threshold-normal u50)
(define-constant cpu-threshold-high u75)
(define-constant cpu-threshold-critical u90)

;; Data Variables
(define-data-var total-rotations uint u0)
(define-data-var total-sessions uint u0)
(define-data-var total-correlations uint u0)
(define-data-var session-counter uint u0)
(define-data-var correlation-counter uint u0)

;; Data Maps

;; Store wheel rotation sessions
(define-map rotation-sessions
  { session-id: uint }
  {
    rotation-speed: uint,
    duration: uint,
    total-rotations: uint,
    timestamp: uint,
    block-height: uint,
    observer: principal,
    hamster-id: (string-ascii 32)
  }
)

;; Store CPU utilization metrics
(define-map cpu-metrics
  { metric-id: uint }
  {
    cpu-utilization: uint,
    timestamp: uint,
    linked-session-id: (optional uint),
    metric-type: (string-ascii 16)
  }
)

;; Store correlation data between wheel activity and CPU
(define-map performance-correlations
  { correlation-id: uint }
  {
    session-id: uint,
    cpu-metric-id: uint,
    correlation-strength: uint,
    performance-score: uint,
    timestamp: uint,
    analyzer: principal,
    recommendation: (string-ascii 128)
  }
)

;; Track sessions by hamster
(define-map hamster-sessions
  { hamster-id: (string-ascii 32) }
  { session-ids: (list 100 uint), total: uint }
)

;; Track correlations by session
(define-map session-correlations
  { session-id: uint }
  { correlation-ids: (list 10 uint) }
)

;; Aggregated metrics by time period
(define-map period-aggregates
  { period: uint }
  {
    avg-speed: uint,
    avg-cpu: uint,
    total-sessions: uint,
    correlation-average: uint
  }
)

;; Private Functions

;; Calculate performance score based on speed and CPU
(define-private (calculate-performance-score (speed uint) (cpu-util uint))
  (let
    (
      (speed-factor (if (>= speed speed-threshold-critical)
                       u50
                       (if (>= speed speed-threshold-high)
                           u40
                           (if (>= speed speed-threshold-medium)
                               u25
                               u10))))
      (cpu-factor (if (<= cpu-util cpu-threshold-normal)
                     u50
                     (if (<= cpu-util cpu-threshold-high)
                         u35
                         (if (<= cpu-util cpu-threshold-critical)
                             u20
                             u10))))
    )
    (+ speed-factor cpu-factor)
  )
)

;; Calculate correlation strength (simplified correlation coefficient)
(define-private (calculate-correlation-strength (speed uint) (cpu-util uint))
  (let
    (
      (normalized-speed (/ (* speed u100) u100))
      (normalized-cpu cpu-util)
      (difference (if (> normalized-speed normalized-cpu)
                     (- normalized-speed normalized-cpu)
                     (- normalized-cpu normalized-speed)))
      (correlation (if (<= difference u20)
                      u90
                      (if (<= difference u40)
                          u70
                          (if (<= difference u60)
                              u50
                              u30))))
    )
    correlation
  )
)

;; Generate recommendation based on metrics
(define-private (generate-recommendation (speed uint) (cpu-util uint))
  (if (and (>= speed speed-threshold-high) (<= cpu-util cpu-threshold-normal))
      "Optimal performance - maintain current workload"
      (if (and (< speed speed-threshold-medium) (> cpu-util cpu-threshold-high))
          "High CPU with low activity - investigate bottlenecks"
          (if (and (>= speed speed-threshold-high) (> cpu-util cpu-threshold-critical))
              "Critical load detected - scale resources"
              "Normal operation - monitor trends")))
)

;; Validate rotation metrics
(define-private (validate-rotation-metrics (speed uint) (duration uint) (rotations uint))
  (and
    (> speed u0)
    (<= speed u100)
    (> duration u0)
    (<= duration u86400)
    (> rotations u0)
  )
)

;; Validate CPU metrics
(define-private (validate-cpu-metrics (cpu-util uint))
  (and
    (> cpu-util u0)
    (<= cpu-util u100)
  )
)

;; Public Functions

;; Record a wheel rotation session
(define-public (record-rotation-session (speed uint) (duration uint) (rotations uint) (hamster-id (string-ascii 32)))
  (let
    (
      (session-id (+ (var-get session-counter) u1))
      (caller tx-sender)
    )
    (asserts! (validate-rotation-metrics speed duration rotations) err-invalid-metrics)
    (asserts! (> speed u0) err-invalid-speed)
    (asserts! (> duration u0) err-invalid-duration)
    
    ;; Store the rotation session
    (map-set rotation-sessions
      { session-id: session-id }
      {
        rotation-speed: speed,
        duration: duration,
        total-rotations: rotations,
        timestamp: stacks-block-height,
        block-height: stacks-block-height,
        observer: caller,
        hamster-id: hamster-id
      }
    )
    
    ;; Track by hamster
    (match (map-get? hamster-sessions { hamster-id: hamster-id })
      hamster-data
        (map-set hamster-sessions
          { hamster-id: hamster-id }
          {
            session-ids: (unwrap-panic (as-max-len? (append (get session-ids hamster-data) session-id) u100)),
            total: (+ (get total hamster-data) u1)
          }
        )
      (map-set hamster-sessions
        { hamster-id: hamster-id }
        { session-ids: (list session-id), total: u1 }
      )
    )
    
    ;; Update counters
    (var-set session-counter session-id)
    (var-set total-sessions (+ (var-get total-sessions) u1))
    (var-set total-rotations (+ (var-get total-rotations) rotations))
    
    (ok session-id)
  )
)

;; Record CPU utilization metric
(define-public (record-cpu-metric (cpu-utilization uint) (linked-session (optional uint)) (metric-type (string-ascii 16)))
  (let
    (
      (metric-id (+ (var-get total-sessions) u1))
    )
    (asserts! (validate-cpu-metrics cpu-utilization) err-invalid-metrics)
    
    ;; Store the CPU metric
    (map-set cpu-metrics
      { metric-id: metric-id }
      {
        cpu-utilization: cpu-utilization,
        timestamp: stacks-block-height,
        linked-session-id: linked-session,
        metric-type: metric-type
      }
    )
    
    (ok metric-id)
  )
)

;; Create performance correlation
(define-public (create-correlation (session-id uint) (cpu-metric-id uint))
  (let
    (
      (correlation-id (+ (var-get correlation-counter) u1))
      (caller tx-sender)
      (session-data (unwrap! (map-get? rotation-sessions { session-id: session-id }) err-not-found))
      (cpu-data (unwrap! (map-get? cpu-metrics { metric-id: cpu-metric-id }) err-not-found))
      (speed (get rotation-speed session-data))
      (cpu-util (get cpu-utilization cpu-data))
      (correlation-strength (calculate-correlation-strength speed cpu-util))
      (performance-score (calculate-performance-score speed cpu-util))
      (recommendation (generate-recommendation speed cpu-util))
    )
    ;; Store the correlation
    (map-set performance-correlations
      { correlation-id: correlation-id }
      {
        session-id: session-id,
        cpu-metric-id: cpu-metric-id,
        correlation-strength: correlation-strength,
        performance-score: performance-score,
        timestamp: stacks-block-height,
        analyzer: caller,
        recommendation: recommendation
      }
    )
    
    ;; Link correlation to session
    (match (map-get? session-correlations { session-id: session-id })
      existing-correlations
        (map-set session-correlations
          { session-id: session-id }
          { correlation-ids: (unwrap-panic (as-max-len? (append (get correlation-ids existing-correlations) correlation-id) u10)) }
        )
      (map-set session-correlations
        { session-id: session-id }
        { correlation-ids: (list correlation-id) }
      )
    )
    
    ;; Update counter
    (var-set correlation-counter correlation-id)
    (var-set total-correlations (+ (var-get total-correlations) u1))
    
    (ok correlation-id)
  )
)

;; Update period aggregates
(define-public (update-period-aggregate (period uint) (avg-speed uint) (avg-cpu uint) (session-count uint) (corr-avg uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set period-aggregates
      { period: period }
      {
        avg-speed: avg-speed,
        avg-cpu: avg-cpu,
        total-sessions: session-count,
        correlation-average: corr-avg
      }
    )
    
    (ok true)
  )
)

;; Read-only Functions

;; Get rotation session details
(define-read-only (get-rotation-session (session-id uint))
  (map-get? rotation-sessions { session-id: session-id })
)

;; Get CPU metric details
(define-read-only (get-cpu-metric (metric-id uint))
  (map-get? cpu-metrics { metric-id: metric-id })
)

;; Get correlation details
(define-read-only (get-correlation (correlation-id uint))
  (map-get? performance-correlations { correlation-id: correlation-id })
)

;; Get hamster's sessions
(define-read-only (get-hamster-sessions (hamster-id (string-ascii 32)))
  (map-get? hamster-sessions { hamster-id: hamster-id })
)

;; Get session correlations
(define-read-only (get-session-correlations (session-id uint))
  (map-get? session-correlations { session-id: session-id })
)

;; Get period aggregate
(define-read-only (get-period-aggregate (period uint))
  (map-get? period-aggregates { period: period })
)

;; Get total rotation sessions
(define-read-only (get-total-sessions)
  (ok (var-get total-sessions))
)

;; Get total rotations
(define-read-only (get-total-rotations)
  (ok (var-get total-rotations))
)

;; Get total correlations
(define-read-only (get-total-correlations)
  (ok (var-get total-correlations))
)

;; Get system statistics
(define-read-only (get-statistics)
  (ok {
    total-sessions: (var-get total-sessions),
    total-rotations: (var-get total-rotations),
    total-correlations: (var-get total-correlations),
    session-counter: (var-get session-counter)
  })
)

;; Preview performance score
(define-read-only (preview-performance-score (speed uint) (cpu-util uint))
  (ok (calculate-performance-score speed cpu-util))
)

;; Preview correlation strength
(define-read-only (preview-correlation-strength (speed uint) (cpu-util uint))
  (ok (calculate-correlation-strength speed cpu-util))
)

;; title: hamster-wheel-metrics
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

