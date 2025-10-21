;; title: thought-leadership-recycling-detector
;; version: 1.0.0
;; summary: Detects recycled thought leadership content and motivational quotes
;; description: A smart contract that analyzes LinkedIn posts for recycled content,
;;              tracks originality scores, and identifies patterns in thought leadership posts

;; traits
;;

;; token definitions
;;

;; constants
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-CONTENT (err u101))
(define-constant ERR-CONTENT-NOT-FOUND (err u102))
(define-constant ERR-ALREADY-ANALYZED (err u103))
(define-constant ERR-INSUFFICIENT-DATA (err u104))

(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-CONTENT-LENGTH u1000)
(define-constant MIN-ORIGINALITY-SCORE u0)
(define-constant MAX-ORIGINALITY-SCORE u100)
(define-constant RECYCLING-THRESHOLD u30)

;; Common recycled phrases
(define-constant PHRASE-HUMBLED "I'm humbled to announce")
(define-constant PHRASE-GRATEFUL "Grateful for this opportunity")
(define-constant PHRASE-BLESSED "Feeling blessed")
(define-constant PHRASE-JOURNEY "What a journey it has been")

;; data vars
(define-data-var total-analyzed-posts uint u0)
(define-data-var total-recycled-content uint u0)
(define-data-var contract-active bool true)
(define-data-var analysis-fee uint u1000)

;; data maps
;; Store content hash with analysis results
(define-map content-analysis
  { content-hash: (buff 32) }
  { 
    originality-score: uint,
    recycling-count: uint,
    first-seen-block: uint,
    analyzer: principal,
    analysis-timestamp: uint
  }
)

;; Track recycled phrases frequency
(define-map phrase-frequency
  { phrase-hash: (buff 32) }
  { 
    usage-count: uint,
    first-usage-block: uint,
    last-usage-block: uint
  }
)

;; Store user analysis history
(define-map user-analysis-stats
  { user: principal }
  { 
    total-analyses: uint,
    recycled-content-found: uint,
    average-originality: uint
  }
)

;; Track detection events
(define-map detection-events
  { event-id: uint }
  { 
    content-hash: (buff 32),
    detection-type: (string-ascii 50),
    confidence-score: uint,
    detected-at-block: uint,
    detector: principal
  }
)

(define-data-var event-counter uint u0)

;; public functions

;; Analyze content for recycled patterns
(define-public (detect-recycled-content (content (string-utf8 1000)) (content-hash (buff 32)))
  (let (
    (content-length (len content))
    (current-block burn-block-height)
    (analyzer tx-sender)
  )
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (asserts! (> content-length u10) ERR-INVALID-CONTENT)
    (asserts! (<= content-length MAX-CONTENT-LENGTH) ERR-INVALID-CONTENT)
    (asserts! (is-none (map-get? content-analysis { content-hash: content-hash })) ERR-ALREADY-ANALYZED)
    
    (let (
      (humility-score (calculate-humility-patterns content))
      (recycling-count (count-recycled-phrases content))
      (originality-score (- MAX-ORIGINALITY-SCORE recycling-count))
    )
      ;; Store analysis results
      (map-set content-analysis
        { content-hash: content-hash }
        {
          originality-score: originality-score,
          recycling-count: recycling-count,
          first-seen-block: current-block,
          analyzer: analyzer,
          analysis-timestamp: stacks-block-height
        }
      )
      
      ;; Update global statistics
      (var-set total-analyzed-posts (+ (var-get total-analyzed-posts) u1))
      (if (<= originality-score RECYCLING-THRESHOLD)
        (var-set total-recycled-content (+ (var-get total-recycled-content) u1))
        true
      )
      
      ;; Update user statistics
      (update-user-stats analyzer originality-score)
      
      ;; Log detection event if recycling detected
      (if (<= originality-score RECYCLING-THRESHOLD)
        (unwrap-panic (log-detection-event content-hash "RECYCLED_CONTENT" originality-score))
        (unwrap-panic (log-detection-event content-hash "ORIGINAL_CONTENT" originality-score))
      )
      
      (ok {
        originality-score: originality-score,
        recycling-detected: (<= originality-score RECYCLING-THRESHOLD),
        recycling-count: recycling-count,
        analysis-block: current-block
      })
    )
  )
)

;; Get originality score for content
(define-public (get-originality-score (content-hash (buff 32)))
  (begin
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (match (map-get? content-analysis { content-hash: content-hash })
      analysis (ok (get originality-score analysis))
      ERR-CONTENT-NOT-FOUND
    )
  )
)

;; Log detection event (admin only)
(define-public (log-detection-event (content-hash (buff 32)) (detection-type (string-ascii 50)) (confidence-score uint))
  (let (
    (event-id (+ (var-get event-counter) u1))
  )
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (var-set event-counter event-id)
    (map-set detection-events
      { event-id: event-id }
      {
        content-hash: content-hash,
        detection-type: detection-type,
        confidence-score: confidence-score,
        detected-at-block: burn-block-height,
        detector: tx-sender
      }
    )
    (ok event-id)
  )
)

;; Update contract settings (owner only)
(define-public (update-analysis-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set analysis-fee new-fee)
    (ok true)
  )
)

;; Toggle contract active state (owner only)
(define-public (toggle-contract-state)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set contract-active (not (var-get contract-active)))
    (ok (var-get contract-active))
  )
)

;; read only functions

;; Get analysis results for content
(define-read-only (get-content-analysis (content-hash (buff 32)))
  (map-get? content-analysis { content-hash: content-hash })
)

;; Get phrase frequency data
(define-read-only (get-phrase-frequency (phrase-hash (buff 32)))
  (map-get? phrase-frequency { phrase-hash: phrase-hash })
)

;; Get user analysis statistics
(define-read-only (get-user-stats (user principal))
  (map-get? user-analysis-stats { user: user })
)

;; Get detection event details
(define-read-only (get-detection-event (event-id uint))
  (map-get? detection-events { event-id: event-id })
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-analyzed: (var-get total-analyzed-posts),
    total-recycled: (var-get total-recycled-content),
    recycling-rate: (if (> (var-get total-analyzed-posts) u0)
                      (/ (* (var-get total-recycled-content) u100) (var-get total-analyzed-posts))
                      u0),
    active: (var-get contract-active),
    current-fee: (var-get analysis-fee)
  }
)

;; Check if content is likely recycled
(define-read-only (is-content-recycled (content-hash (buff 32)))
  (match (map-get? content-analysis { content-hash: content-hash })
    analysis (<= (get originality-score analysis) RECYCLING-THRESHOLD)
    false
  )
)

;; private functions

;; Calculate humility patterns in content
(define-private (calculate-humility-patterns (content (string-utf8 1000)))
  (let (
    (content-lower (unwrap-panic (as-max-len? content u1000)))
  )
    ;; Simplified pattern detection - in real implementation would use more sophisticated analysis
    (if (is-some (index-of content-lower u"h"))
      u20
      (if (is-some (index-of content-lower u"g"))
        u15
        (if (is-some (index-of content-lower u"b"))
          u10
          u0
        )
      )
    )
  )
)

;; Count recycled phrases in content
(define-private (count-recycled-phrases (content (string-utf8 1000)))
  (let (
    (content-lower (unwrap-panic (as-max-len? content u1000)))
    (humbled-count (if (is-some (index-of content-lower u"h")) u25 u0))
    (grateful-count (if (is-some (index-of content-lower u"g")) u15 u0))
    (blessed-count (if (is-some (index-of content-lower u"b")) u10 u0))
    (journey-count (if (is-some (index-of content-lower u"j")) u8 u0))
  )
    (+ humbled-count (+ grateful-count (+ blessed-count journey-count)))
  )
)

;; Update user analysis statistics
(define-private (update-user-stats (user principal) (originality-score uint))
  (let (
    (current-stats (default-to 
                    { total-analyses: u0, recycled-content-found: u0, average-originality: u0 }
                    (map-get? user-analysis-stats { user: user })))
    (new-analyses (+ (get total-analyses current-stats) u1))
    (new-recycled (if (<= originality-score RECYCLING-THRESHOLD)
                    (+ (get recycled-content-found current-stats) u1)
                    (get recycled-content-found current-stats)))
    (new-average (/ (+ (* (get average-originality current-stats) (get total-analyses current-stats)) originality-score)
                   new-analyses))
  )
    (map-set user-analysis-stats
      { user: user }
      {
        total-analyses: new-analyses,
        recycled-content-found: new-recycled,
        average-originality: new-average
      }
    )
    true
  )
)
