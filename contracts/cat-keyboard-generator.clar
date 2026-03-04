;; Cat Keyboard Generator Contract
;; Generates variable names from feline walking patterns across keyboards

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-pattern (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-length (err u104))
(define-constant err-name-too-short (err u105))
(define-constant err-name-too-long (err u106))

;; Maximum pattern length (representing keyboard walk duration)
(define-constant max-pattern-length u50)
(define-constant min-pattern-length u3)
(define-constant max-name-length u32)
(define-constant min-name-length u2)

;; Data Variables
(define-data-var total-patterns uint u0)
(define-data-var total-generated-names uint u0)
(define-data-var pattern-counter uint u0)

;; Data Maps
;; Store keyboard walk patterns with metadata
(define-map keyboard-patterns
  { pattern-id: uint }
  {
    pattern-sequence: (list 50 uint),
    timestamp: uint,
    block-height: uint,
    walker: principal,
    pattern-length: uint
  }
)

;; Store generated variable names
(define-map generated-names
  { name-id: uint }
  {
    name: (string-ascii 32),
    source-pattern-id: uint,
    timestamp: uint,
    is-valid: bool,
    validation-score: uint,
    generator: principal
  }
)

;; Map pattern IDs to generated name IDs
(define-map pattern-to-names
  { pattern-id: uint }
  { name-ids: (list 10 uint) }
)

;; Map names to their IDs for quick lookup
(define-map name-registry
  { name: (string-ascii 32) }
  { name-id: uint, exists: bool }
)

;; Track patterns by walker
(define-map walker-patterns
  { walker: principal }
  { pattern-ids: (list 100 uint), total: uint }
)

;; Private Functions

;; Convert a number to a character index (0-35 for alphanumeric)
(define-private (number-to-char-index (num uint))
  (mod num u36)
)

;; Calculate validation score based on pattern characteristics
(define-private (calculate-validation-score (pattern-length uint) (name-length uint))
  (let
    (
      (length-score (if (and (>= name-length min-name-length) (<= name-length max-name-length)) u30 u0))
      (diversity-score (if (> pattern-length u5) u40 u20))
      (complexity-score (if (> name-length u5) u30 u10))
    )
    (+ length-score (+ diversity-score complexity-score))
  )
)

;; Validate pattern sequence
(define-private (validate-pattern-sequence (pattern (list 50 uint)))
  (let
    (
      (pattern-length (len pattern))
    )
    (and
      (>= pattern-length min-pattern-length)
      (<= pattern-length max-pattern-length)
    )
  )
)

;; Validate generated name
(define-private (validate-name (name (string-ascii 32)))
  (let
    (
      (name-length (len name))
    )
    (and
      (>= name-length min-name-length)
      (<= name-length max-name-length)
      (> name-length u0)
    )
  )
)

;; Public Functions

;; Record a keyboard walk pattern
(define-public (record-pattern (pattern-sequence (list 50 uint)))
  (let
    (
      (pattern-id (+ (var-get pattern-counter) u1))
      (pattern-length (len pattern-sequence))
      (caller tx-sender)
    )
    (asserts! (validate-pattern-sequence pattern-sequence) err-invalid-pattern)
    (asserts! (>= pattern-length min-pattern-length) err-invalid-length)
    (asserts! (<= pattern-length max-pattern-length) err-invalid-length)
    
    ;; Store the pattern
    (map-set keyboard-patterns
      { pattern-id: pattern-id }
      {
        pattern-sequence: pattern-sequence,
        timestamp: stacks-block-height,
        block-height: stacks-block-height,
        walker: caller,
        pattern-length: pattern-length
      }
    )
    
    ;; Update walker's pattern list
    (match (map-get? walker-patterns { walker: caller })
      walker-data
        (map-set walker-patterns
          { walker: caller }
          {
            pattern-ids: (unwrap-panic (as-max-len? (append (get pattern-ids walker-data) pattern-id) u100)),
            total: (+ (get total walker-data) u1)
          }
        )
      (map-set walker-patterns
        { walker: caller }
        { pattern-ids: (list pattern-id), total: u1 }
      )
    )
    
    ;; Update counters
    (var-set pattern-counter pattern-id)
    (var-set total-patterns (+ (var-get total-patterns) u1))
    
    (ok pattern-id)
  )
)

;; Generate a variable name from a pattern
(define-public (generate-name-from-pattern (pattern-id uint) (name (string-ascii 32)))
  (let
    (
      (name-id (+ (var-get total-generated-names) u1))
      (caller tx-sender)
      (pattern-data (unwrap! (map-get? keyboard-patterns { pattern-id: pattern-id }) err-not-found))
      (pattern-length (get pattern-length pattern-data))
      (name-length (len name))
      (validation-score (calculate-validation-score pattern-length name-length))
      (is-valid (validate-name name))
    )
    (asserts! is-valid err-invalid-length)
    (asserts! (>= name-length min-name-length) err-name-too-short)
    (asserts! (<= name-length max-name-length) err-name-too-long)
    
    ;; Check if name already exists
    (asserts! (is-none (map-get? name-registry { name: name })) err-already-exists)
    
    ;; Store the generated name
    (map-set generated-names
      { name-id: name-id }
      {
        name: name,
        source-pattern-id: pattern-id,
        timestamp: stacks-block-height,
        is-valid: is-valid,
        validation-score: validation-score,
        generator: caller
      }
    )
    
    ;; Register the name
    (map-set name-registry
      { name: name }
      { name-id: name-id, exists: true }
    )
    
    ;; Link pattern to name
    (match (map-get? pattern-to-names { pattern-id: pattern-id })
      existing-names
        (map-set pattern-to-names
          { pattern-id: pattern-id }
          { name-ids: (unwrap-panic (as-max-len? (append (get name-ids existing-names) name-id) u10)) }
        )
      (map-set pattern-to-names
        { pattern-id: pattern-id }
        { name-ids: (list name-id) }
      )
    )
    
    ;; Update counter
    (var-set total-generated-names name-id)
    
    (ok name-id)
  )
)

;; Read-only Functions

;; Get pattern details
(define-read-only (get-pattern (pattern-id uint))
  (map-get? keyboard-patterns { pattern-id: pattern-id })
)

;; Get generated name details
(define-read-only (get-generated-name (name-id uint))
  (map-get? generated-names { name-id: name-id })
)

;; Get name ID by name string
(define-read-only (get-name-id (name (string-ascii 32)))
  (map-get? name-registry { name: name })
)

;; Get all names generated from a pattern
(define-read-only (get-pattern-names (pattern-id uint))
  (map-get? pattern-to-names { pattern-id: pattern-id })
)

;; Get walker's patterns
(define-read-only (get-walker-patterns (walker principal))
  (map-get? walker-patterns { walker: walker })
)

;; Get total patterns recorded
(define-read-only (get-total-patterns)
  (ok (var-get total-patterns))
)

;; Get total names generated
(define-read-only (get-total-names)
  (ok (var-get total-generated-names))
)

;; Check if a name exists
(define-read-only (name-exists (name (string-ascii 32)))
  (is-some (map-get? name-registry { name: name }))
)

;; Get contract statistics
(define-read-only (get-statistics)
  (ok {
    total-patterns: (var-get total-patterns),
    total-names: (var-get total-generated-names),
    pattern-counter: (var-get pattern-counter)
  })
)

;; title: cat-keyboard-generator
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

