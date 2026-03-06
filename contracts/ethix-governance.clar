;; AI Ethics Governance DAO (Ethix)
;; A decentralized autonomous organization for tokenized ethical AI oversight
;; Enables stakeholders to propose, vote on, and implement AI ethics guidelines

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u1))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u2))
(define-constant ERR-ALREADY-VOTED (err u3))
(define-constant ERR-PROPOSAL-EXPIRED (err u4))
(define-constant ERR-PROPOSAL-NOT-ACTIVE (err u5))
(define-constant ERR-INSUFFICIENT-TOKENS (err u6))
(define-constant ERR-INVALID-PARAMETERS (err u7))
(define-constant ERR-PROPOSAL-ALREADY-EXECUTED (err u8))
(define-constant ERR-QUORUM-NOT-REACHED (err u9))
(define-constant ERR-MEMBER-NOT-FOUND (err u10))
(define-constant ERR-ALREADY-MEMBER (err u11))
(define-constant ERR-INSUFFICIENT-REPUTATION (err u12))

;; Configuration constants
(define-constant VOTING-PERIOD u1440) ;; ~24 hours in blocks
(define-constant MINIMUM-QUORUM u1000) ;; Minimum tokens required for quorum
(define-constant PROPOSAL-COST u100) ;; Cost to create a proposal
(define-constant MIN-REPUTATION u50) ;; Minimum reputation to vote
(define-constant MAX-PROPOSAL-LENGTH u500) ;; Maximum proposal description length

;; Contract deployer
(define-constant CONTRACT-OWNER tx-sender)

;; Data variables
(define-data-var proposal-counter uint u0)
(define-data-var total-governance-tokens uint u10000)
(define-data-var dao-treasury uint u0)
(define-data-var member-counter uint u0)

;; Proposal status enumeration
(define-constant PROPOSAL-PENDING u0)
(define-constant PROPOSAL-ACTIVE u1)
(define-constant PROPOSAL-EXECUTED u2)
(define-constant PROPOSAL-REJECTED u3)

;; AI Ethics Category enumeration
(define-constant CATEGORY-TRANSPARENCY u1)
(define-constant CATEGORY-FAIRNESS u2)
(define-constant CATEGORY-PRIVACY u3)
(define-constant CATEGORY-ACCOUNTABILITY u4)
(define-constant CATEGORY-SAFETY u5)
(define-constant CATEGORY-HUMAN-RIGHTS u6)

;; Member data structure
(define-map members
  principal
  {
    governance-tokens: uint,
    reputation-score: uint,
    join-block: uint,
    proposals-created: uint,
    votes-cast: uint
  }
)

;; Proposal data structure
(define-map proposals
  uint ;; proposal-id
  {
    proposer: principal,
    title: (string-ascii 100),
    description: (string-ascii 500),
    category: uint,
    votes-for: uint,
    votes-against: uint,
    total-votes: uint,
    created-at: uint,
    expires-at: uint,
    status: uint,
    execution-data: (optional (string-ascii 200))
  }
)

;; Vote tracking
(define-map votes
  { proposal-id: uint, voter: principal }
  {
    vote-choice: bool, ;; true for yes, false for no
    vote-weight: uint,
    voted-at: uint
  }
)

;; Ethics guidelines registry
(define-map ethics-guidelines
  uint ;; guideline-id
  {
    title: (string-ascii 100),
    content: (string-ascii 500),
    category: uint,
    status: uint, ;; 0=draft, 1=active, 2=deprecated
    created-at: uint,
    created-by: principal
  }
)

(define-data-var guideline-counter uint u0)

;; AI System registry for compliance tracking
(define-map ai-systems
  uint ;; system-id
  {
    owner: principal,
    name: (string-ascii 50),
    description: (string-ascii 200),
    compliance-score: uint,
    last-audit: uint,
    status: uint ;; 0=pending, 1=compliant, 2=non-compliant
  }
)

(define-data-var system-counter uint u0)

;; Audit results
(define-map audit-results
  { system-id: uint, audit-id: uint }
  {
    auditor: principal,
    score: uint,
    findings: (string-ascii 300),
    timestamp: uint
  }
)

(define-data-var audit-counter uint u0)

;; Private functions

;; Calculate voting power based on tokens and reputation
(define-private (calculate-voting-power (tokens uint) (reputation uint))
  (+ tokens (/ (* reputation u2) u3))
)

;; Check if member has sufficient reputation to vote
(define-private (has-voting-rights (member principal))
  (match (map-get? members member)
    member-data (>= (get reputation-score member-data) MIN-REPUTATION)
    false
  )
)

;; Update member stats
(define-private (update-member-stats (member principal) (stat-type uint))
  (match (map-get? members member)
    member-data
      (begin
        (if (is-eq stat-type u1) ;; proposal created
          (map-set members member
            (merge member-data { proposals-created: (+ (get proposals-created member-data) u1) })
          )
          (if (is-eq stat-type u2) ;; vote cast
            (map-set members member
              (merge member-data { votes-cast: (+ (get votes-cast member-data) u1) })
            )
            true
          )
        )
        (ok true)
      )
    (err ERR-MEMBER-NOT-FOUND)
  )
)

;; Public functions

;; Initialize DAO with founding members
(define-public (initialize-dao)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    ;; Add contract owner as founding member
    (map-set members CONTRACT-OWNER
      {
        governance-tokens: u1000,
        reputation-score: u100,
        join-block: stacks-block-height,
        proposals-created: u0,
        votes-cast: u0
      }
    )
    (var-set member-counter u1)
    (ok true)
  )
)

;; Join DAO as a member
(define-public (join-dao)
  (let
    (
      (existing-member (map-get? members tx-sender))
    )
    (asserts! (is-none existing-member) ERR-ALREADY-MEMBER)
    (map-set members tx-sender
      {
        governance-tokens: u100, ;; Starting tokens
        reputation-score: u10,   ;; Starting reputation
        join-block: stacks-block-height,
        proposals-created: u0,
        votes-cast: u0
      }
    )
    (var-set member-counter (+ (var-get member-counter) u1))
    (ok (var-get member-counter))
  )
)

;; Create new proposal
(define-public (create-proposal 
  (title (string-ascii 100))
  (description (string-ascii 500))
  (category uint)
  (execution-data (optional (string-ascii 200)))
)
  (let
    (
      (proposal-id (+ (var-get proposal-counter) u1))
      (member-data (unwrap! (map-get? members tx-sender) ERR-MEMBER-NOT-FOUND))
    )
    ;; Validate inputs
    (asserts! (and (>= category u1) (<= category u6)) ERR-INVALID-PARAMETERS)
    (asserts! (>= (get governance-tokens member-data) PROPOSAL-COST) ERR-INSUFFICIENT-TOKENS)
    
    ;; Create proposal
    (map-set proposals proposal-id
      {
        proposer: tx-sender,
        title: title,
        description: description,
        category: category,
        votes-for: u0,
        votes-against: u0,
        total-votes: u0,
        created-at: stacks-block-height,
        expires-at: (+ stacks-block-height VOTING-PERIOD),
        status: PROPOSAL-ACTIVE,
        execution-data: execution-data
      }
    )
    
    ;; Deduct proposal cost from member tokens
    (map-set members tx-sender
      (merge member-data 
        { governance-tokens: (- (get governance-tokens member-data) PROPOSAL-COST) }
      )
    )
    
    ;; Update stats
    (unwrap! (update-member-stats tx-sender u1) ERR-INVALID-PARAMETERS)
    
    (var-set proposal-counter proposal-id)
    (ok proposal-id)
  )
)

;; Vote on proposal
(define-public (vote-on-proposal (proposal-id uint) (vote-choice bool))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
      (member-data (unwrap! (map-get? members tx-sender) ERR-MEMBER-NOT-FOUND))
      (existing-vote (map-get? votes { proposal-id: proposal-id, voter: tx-sender }))
      (voting-power (calculate-voting-power 
        (get governance-tokens member-data) 
        (get reputation-score member-data)
      ))
    )
    ;; Validate voting conditions
    (asserts! (is-none existing-vote) ERR-ALREADY-VOTED)
    (asserts! (< stacks-block-height (get expires-at proposal)) ERR-PROPOSAL-EXPIRED)
    (asserts! (is-eq (get status proposal) PROPOSAL-ACTIVE) ERR-PROPOSAL-NOT-ACTIVE)
    (asserts! (has-voting-rights tx-sender) ERR-INSUFFICIENT-REPUTATION)
    
    ;; Record vote
    (map-set votes { proposal-id: proposal-id, voter: tx-sender }
      {
        vote-choice: vote-choice,
        vote-weight: voting-power,
        voted-at: stacks-block-height
      }
    )
    
    ;; Update proposal vote counts
    (if vote-choice
      (map-set proposals proposal-id
        (merge proposal {
          votes-for: (+ (get votes-for proposal) voting-power),
          total-votes: (+ (get total-votes proposal) voting-power)
        })
      )
      (map-set proposals proposal-id
        (merge proposal {
          votes-against: (+ (get votes-against proposal) voting-power),
          total-votes: (+ (get total-votes proposal) voting-power)
        })
      )
    )
    
    ;; Update member reputation for participation
    (map-set members tx-sender
      (merge member-data 
        { reputation-score: (+ (get reputation-score member-data) u1) }
      )
    )
    
    ;; Update member stats
    (unwrap! (update-member-stats tx-sender u2) ERR-INVALID-PARAMETERS)
    
    (ok true)
  )
)

;; Execute proposal if it passes
(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR-PROPOSAL-NOT-FOUND))
    )
    ;; Validate execution conditions
    (asserts! (>= stacks-block-height (get expires-at proposal)) ERR-PROPOSAL-NOT-ACTIVE)
    (asserts! (is-eq (get status proposal) PROPOSAL-ACTIVE) ERR-PROPOSAL-ALREADY-EXECUTED)
    (asserts! (>= (get total-votes proposal) MINIMUM-QUORUM) ERR-QUORUM-NOT-REACHED)
    
    ;; Check if proposal passed
    (if (> (get votes-for proposal) (get votes-against proposal))
      (begin
        ;; Mark as executed
        (map-set proposals proposal-id
          (merge proposal { status: PROPOSAL-EXECUTED })
        )
        ;; Reward proposer with reputation
        (match (map-get? members (get proposer proposal))
          proposer-data
            (map-set members (get proposer proposal)
              (merge proposer-data 
                { reputation-score: (+ (get reputation-score proposer-data) u10) }
              )
            )
          false
        )
        (ok true)
      )
      (begin
        ;; Mark as rejected
        (map-set proposals proposal-id
          (merge proposal { status: PROPOSAL-REJECTED })
        )
        (ok false)
      )
    )
  )
)

;; Register AI system for compliance tracking
(define-public (register-ai-system 
  (name (string-ascii 50))
  (description (string-ascii 200))
)
  (let
    (
      (system-id (+ (var-get system-counter) u1))
      (member-data (map-get? members tx-sender))
    )
    (asserts! (is-some member-data) ERR-MEMBER-NOT-FOUND)
    
    (map-set ai-systems system-id
      {
        owner: tx-sender,
        name: name,
        description: description,
        compliance-score: u0,
        last-audit: u0,
        status: u0 ;; pending
      }
    )
    
    (var-set system-counter system-id)
    (ok system-id)
  )
)

;; Submit audit result
(define-public (submit-audit 
  (system-id uint)
  (score uint)
  (findings (string-ascii 300))
)
  (let
    (
      (audit-id (+ (var-get audit-counter) u1))
      (member-data (unwrap! (map-get? members tx-sender) ERR-MEMBER-NOT-FOUND))
      (system-data (unwrap! (map-get? ai-systems system-id) ERR-INVALID-PARAMETERS))
    )
    ;; Only members with high reputation can audit
    (asserts! (>= (get reputation-score member-data) u75) ERR-INSUFFICIENT-REPUTATION)
    (asserts! (and (>= score u0) (<= score u100)) ERR-INVALID-PARAMETERS)
    
    ;; Record audit
    (map-set audit-results { system-id: system-id, audit-id: audit-id }
      {
        auditor: tx-sender,
        score: score,
        findings: findings,
        timestamp: stacks-block-height
      }
    )
    
    ;; Update system compliance
    (map-set ai-systems system-id
      (merge system-data {
        compliance-score: score,
        last-audit: stacks-block-height,
        status: (if (>= score u70) u1 u2) ;; compliant if score >= 70
      })
    )
    
    (var-set audit-counter audit-id)
    (ok audit-id)
  )
)

;; Add ethics guideline
(define-public (add-ethics-guideline
  (title (string-ascii 100))
  (content (string-ascii 500))
  (category uint)
)
  (let
    (
      (guideline-id (+ (var-get guideline-counter) u1))
      (member-data (unwrap! (map-get? members tx-sender) ERR-MEMBER-NOT-FOUND))
    )
    (asserts! (and (>= category u1) (<= category u6)) ERR-INVALID-PARAMETERS)
    (asserts! (>= (get reputation-score member-data) u75) ERR-INSUFFICIENT-REPUTATION)
    
    (map-set ethics-guidelines guideline-id
      {
        title: title,
        content: content,
        category: category,
        status: u0, ;; draft
        created-at: stacks-block-height,
        created-by: tx-sender
      }
    )
    
    (var-set guideline-counter guideline-id)
    (ok guideline-id)
  )
)

;; Read-only functions

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

;; Get member details
(define-read-only (get-member (member principal))
  (map-get? members member)
)

;; Get vote details
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Get AI system details
(define-read-only (get-ai-system (system-id uint))
  (map-get? ai-systems system-id)
)

;; Get audit result
(define-read-only (get-audit (system-id uint) (audit-id uint))
  (map-get? audit-results { system-id: system-id, audit-id: audit-id })
)

;; Get ethics guideline
(define-read-only (get-ethics-guideline (guideline-id uint))
  (map-get? ethics-guidelines guideline-id)
)

;; Get DAO statistics
(define-read-only (get-dao-stats)
  {
    total-proposals: (var-get proposal-counter),
    total-members: (var-get member-counter),
    total-systems: (var-get system-counter),
    total-audits: (var-get audit-counter),
    total-guidelines: (var-get guideline-counter),
    treasury: (var-get dao-treasury)
  }
)

