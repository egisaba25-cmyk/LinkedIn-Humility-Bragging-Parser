;; title: networking-event-small-talk-generator
;; version: 1.0.0
;; summary: Generates context-appropriate professional networking conversation starters
;; description: A smart contract that creates and manages networking conversation topics,
;;              tracks usage patterns, and provides trending professional discussion starters

;; traits
;;

;; token definitions
;;

;; constants
(define-constant ERR-NOT-AUTHORIZED (err u200))
(define-constant ERR-INVALID-INPUT (err u201))
(define-constant ERR-TOPIC-NOT-FOUND (err u202))
(define-constant ERR-INSUFFICIENT-TOPICS (err u203))
(define-constant ERR-GENERATION-LIMIT-REACHED (err u204))

(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-CONVERSATION-LENGTH u500)
(define-constant MAX-TOPIC-LENGTH u100)
(define-constant DAILY-GENERATION-LIMIT u50)
(define-constant TRENDING_THRESHOLD u10)

;; Trending topic categories
(define-constant CATEGORY-AI "AI")
(define-constant CATEGORY-BLOCKCHAIN "BLOCKCHAIN")
(define-constant CATEGORY-STARTUP "STARTUP")
(define-constant CATEGORY-REMOTE-WORK "REMOTE_WORK")
(define-constant CATEGORY-SUSTAINABILITY "SUSTAINABILITY")
(define-constant CATEGORY-DIVERSITY "DIVERSITY")
(define-constant CATEGORY-LEADERSHIP "LEADERSHIP")
(define-constant CATEGORY-INNOVATION "INNOVATION")

;; data vars
(define-data-var total-conversations-generated uint u0)
(define-data-var active-topics-count uint u0)
(define-data-var contract-active bool true)
(define-data-var generation-fee uint u500)
(define-data-var topic-counter uint u0)

;; data maps
;; Store conversation starter templates
(define-map conversation-starters
  { starter-id: uint }
  { 
    template: (string-ascii 500),
    category: (string-ascii 20),
    usage-count: uint,
    created-at-block: uint,
    creator: principal,
    active: bool
  }
)

;; Track trending topics
(define-map trending-topics
  { topic-hash: (buff 32) }
  { 
    topic: (string-ascii 100),
    category: (string-ascii 20),
    mention-count: uint,
    last-mentioned-block: uint,
    trending-score: uint
  }
)

;; Store user generation history
(define-map user-generation-stats
  { user: principal }
  { 
    total-generations: uint,
    favorite-category: (string-ascii 20),
    last-generation-block: uint,
    daily-generations: uint,
    premium-user: bool
  }
)

;; Track conversation effectiveness
(define-map conversation-feedback
  { conversation-id: uint }
  { 
    starter-id: uint,
    effectiveness-score: uint,
    user-feedback: (string-ascii 200),
    feedback-timestamp: uint,
    reviewer: principal
  }
)

;; Daily usage tracking
(define-map daily-usage
  { date-key: uint }
  { 
    generations-count: uint,
    unique-users: uint,
    most-popular-category: (string-ascii 20)
  }
)

(define-data-var conversation-counter uint u0)

;; public functions

;; Generate conversation starter based on category and context
(define-public (generate-conversation-starter (category (string-ascii 20)) (context (string-ascii 200)))
  (let (
    (user tx-sender)
    (current-block burn-block-height)
    (conversation-id (+ (var-get conversation-counter) u1))
  )
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (asserts! (<= (len category) u20) ERR-INVALID-INPUT)
    (asserts! (<= (len context) u200) ERR-INVALID-INPUT)
    (asserts! (< (get-daily-generations user) DAILY-GENERATION-LIMIT) ERR-GENERATION-LIMIT-REACHED)
    
    (let (
      (starter-template (select-best-starter category))
      (personalized-starter (customize-starter starter-template context))
    )
      ;; Update conversation counter
      (var-set conversation-counter conversation-id)
      
      ;; Update global statistics
      (var-set total-conversations-generated (+ (var-get total-conversations-generated) u1))
      
      ;; Update user statistics
      (update-user-generation-stats user category)
      
      ;; Update daily usage
      (update-daily-usage category)
      
      ;; Update trending topics
      (update-trending-topic category)
      
      (ok {
        conversation-id: conversation-id,
        starter: personalized-starter,
        category: category,
        generated-at-block: current-block,
        effectiveness-prediction: (calculate-effectiveness-score category context)
      })
    )
  )
)

;; Add new conversation starter template (admin/premium users)
(define-public (add-conversation-template (template (string-ascii 500)) (category (string-ascii 20)))
  (let (
    (starter-id (+ (var-get topic-counter) u1))
    (user tx-sender)
  )
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (asserts! (<= (len template) u500) ERR-INVALID-INPUT)
    (asserts! (<= (len category) u20) ERR-INVALID-INPUT)
    (asserts! (or (is-eq user CONTRACT-OWNER) (is-premium-user user)) ERR-NOT-AUTHORIZED)
    
    (var-set topic-counter starter-id)
    (var-set active-topics-count (+ (var-get active-topics-count) u1))
    
    (map-set conversation-starters
      { starter-id: starter-id }
      {
        template: template,
        category: category,
        usage-count: u0,
        created-at-block: burn-block-height,
        creator: user,
        active: true
      }
    )
    
    (ok starter-id)
  )
)

;; Submit feedback for conversation effectiveness
(define-public (submit-conversation-feedback 
    (conversation-id uint) 
    (starter-id uint) 
    (effectiveness-score uint) 
    (feedback (string-ascii 200))
  )
  (begin
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (asserts! (<= effectiveness-score u100) ERR-INVALID-INPUT)
    (asserts! (<= (len feedback) u200) ERR-INVALID-INPUT)
    
    (map-set conversation-feedback
      { conversation-id: conversation-id }
      {
        starter-id: starter-id,
        effectiveness-score: effectiveness-score,
        user-feedback: feedback,
        feedback-timestamp: stacks-block-height,
        reviewer: tx-sender
      }
    )
    
    (ok true)
  )
)

;; Update trending topic score
(define-public (boost-trending-topic (topic (string-ascii 100)) (category (string-ascii 20)))
  (let (
    (topic-hash (sha256 (unwrap-panic (to-consensus-buff? topic))))
  )
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (asserts! (<= (len topic) u100) ERR-INVALID-INPUT)
    
    (let (
      (current-topic (default-to
                      { topic: topic, category: category, mention-count: u0, 
                        last-mentioned-block: u0, trending-score: u0 }
                      (map-get? trending-topics { topic-hash: topic-hash })))
      (new-count (+ (get mention-count current-topic) u1))
      (new-score (calculate-trending-score new-count))
    )
      (map-set trending-topics
        { topic-hash: topic-hash }
        {
          topic: topic,
          category: category,
          mention-count: new-count,
        last-mentioned-block: burn-block-height,
          trending-score: new-score
        }
      )
      
      (ok new-score)
    )
  )
)

;; Update contract settings (owner only)
(define-public (update-generation-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set generation-fee new-fee)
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

;; Get conversation starter by ID
(define-read-only (get-conversation-starter (starter-id uint))
  (map-get? conversation-starters { starter-id: starter-id })
)

;; Get trending topics
(define-read-only (get-trending-topic (topic-hash (buff 32)))
  (map-get? trending-topics { topic-hash: topic-hash })
)

;; Get user generation statistics
(define-read-only (get-user-generation-stats (user principal))
  (map-get? user-generation-stats { user: user })
)

;; Get conversation feedback
(define-read-only (get-conversation-feedback (conversation-id uint))
  (map-get? conversation-feedback { conversation-id: conversation-id })
)

;; Get daily usage statistics
(define-read-only (get-daily-usage (date-key uint))
  (map-get? daily-usage { date-key: date-key })
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-generated: (var-get total-conversations-generated),
    active-topics: (var-get active-topics-count),
    active: (var-get contract-active),
    current-fee: (var-get generation-fee),
    total-topics: (var-get topic-counter)
  }
)

;; Get most popular conversation starters
(define-read-only (get-popular-starters-by-category (category (string-ascii 20)))
  ;; Simplified implementation - would iterate through starters in real implementation
  (ok category)
)

;; Check if user is premium
(define-read-only (is-premium-user (user principal))
  (match (map-get? user-generation-stats { user: user })
    stats (get premium-user stats)
    false
  )
)

;; private functions

;; Select best conversation starter for category
(define-private (select-best-starter (category (string-ascii 20)))
  ;; Simplified selection based on category
  (if (is-eq category CATEGORY-AI)
    "Have you been experimenting with any AI tools lately? I've been amazed by how {context} has changed our workflow."
    (if (is-eq category CATEGORY-BLOCKCHAIN)
      "What's your take on how blockchain might impact {context}? I'm curious about the practical applications."
      (if (is-eq category CATEGORY-STARTUP)
        "I heard you're working on something exciting in {context}. What's been the most surprising challenge so far?"
        (if (is-eq category CATEGORY-REMOTE-WORK)
          "How has remote work affected your approach to {context}? I'm always looking for new productivity insights."
          "What trends are you seeing in {context} right now? I'd love to hear your perspective."
        )
      )
    )
  )
)

;; Customize starter with context
(define-private (customize-starter (template (string-ascii 500)) (context (string-ascii 200)))
  ;; Simplified customization - in real implementation would do string replacement
  template
)

;; Calculate effectiveness score
(define-private (calculate-effectiveness-score (category (string-ascii 20)) (context (string-ascii 200)))
  ;; Simplified scoring based on category popularity and context length
  (let (
    (base-score u60)
    (category-bonus (if (is-eq category CATEGORY-AI) u20 u10))
    (context-bonus (if (> (len context) u50) u15 u5))
  )
    (+ base-score (+ category-bonus context-bonus))
  )
)

;; Calculate trending score
(define-private (calculate-trending-score (mention-count uint))
  ;; Simple trending algorithm based on mention frequency
  (if (>= mention-count u20)
    u100
    (* mention-count u5)
  )
)

;; Update user generation statistics
(define-private (update-user-generation-stats (user principal) (category (string-ascii 20)))
  (let (
    (current-stats (default-to
                    { total-generations: u0, favorite-category: category,
                      last-generation-block: u0, daily-generations: u0, premium-user: false }
                    (map-get? user-generation-stats { user: user })))
    (new-total (+ (get total-generations current-stats) u1))
    (new-daily (+ (get daily-generations current-stats) u1))
  )
    (map-set user-generation-stats
      { user: user }
      {
        total-generations: new-total,
        favorite-category: category,
        last-generation-block: burn-block-height,
        daily-generations: new-daily,
        premium-user: (get premium-user current-stats)
      }
    )
    true
  )
)

;; Update daily usage statistics
(define-private (update-daily-usage (category (string-ascii 20)))
  (let (
    (date-key (/ burn-block-height u144)) ;; Approximate daily blocks
    (current-usage (default-to
                    { generations-count: u0, unique-users: u0, most-popular-category: category }
                    (map-get? daily-usage { date-key: date-key })))
  )
    (map-set daily-usage
      { date-key: date-key }
      {
        generations-count: (+ (get generations-count current-usage) u1),
        unique-users: (get unique-users current-usage), ;; Simplified
        most-popular-category: category
      }
    )
    true
  )
)

;; Update trending topic mentions
(define-private (update-trending-topic (category (string-ascii 20)))
  (let (
    (topic-hash (sha256 (unwrap-panic (to-consensus-buff? category))))
  )
    ;; Simple trending update without calling public function
    (map-set trending-topics
      { topic-hash: topic-hash }
      {
        topic: category,
        category: category,
        mention-count: u1,
        last-mentioned-block: burn-block-height,
        trending-score: u5
      }
    )
    true
  )
)

;; Get daily generations for user
(define-private (get-daily-generations (user principal))
  (match (map-get? user-generation-stats { user: user })
    stats (get daily-generations stats)
    u0
  )
)
