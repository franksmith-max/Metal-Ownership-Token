;; Physical Metal Token Smart Contract
;; A blockchain-based system for tokenizing physical precious metals stored in certified vaults.
;; Enables secure ownership tracking, market valuation, auditing, and transfer management of 
;; gold, silver, platinum, and palladium backed by real physical assets.

(define-constant contract-owner tx-sender)

;; Error codes for transaction failures
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-INSUFFICIENT-BALANCE (err u104))
(define-constant ERR-INVALID-METAL-TYPE (err u105))
(define-constant ERR-VAULT-UNAUTHORIZED (err u106))
(define-constant ERR-CERTIFICATE-INVALID (err u107))
(define-constant ERR-PURITY-OUT-OF-RANGE (err u108))
(define-constant ERR-TRANSFER-BLOCKED (err u109))
(define-constant ERR-INVALID-PRICE (err u110))
(define-constant ERR-INVALID-INPUT (err u111))

;; Metal type identifiers for supported precious metals
(define-constant metal-type-gold u1)
(define-constant metal-type-silver u2)
(define-constant metal-type-platinum u3)
(define-constant metal-type-palladium u4)

;; Contract state tracking
(define-data-var token-id-counter uint u1)
(define-data-var contract-paused bool false)
(define-data-var total-metal-weight uint u0)

;; Primary registry storing all token metadata and ownership information
(define-map token-registry
  { token-id: uint }
  {
    owner: principal,
    metal-type: uint,
    weight-grams: uint,
    purity-bps: uint,
    certificate-hash: (buff 32),
    vault-location: (string-ascii 50),
    minted-at-height: uint,
    last-audit-height: uint,
    market-value-cents: uint
  }
)

;; Efficient ownership lookup for balance queries
(define-map owner-balances
  { owner: principal, token-id: uint }
  { balance: uint }
)

;; Current market prices per gram for each metal type
(define-map metal-prices
  { metal-type: uint }
  {
    price-per-gram-cents: uint,
    updated-at-height: uint
  }
)

;; Registry of authorized vault facilities
(define-map vault-registry
  { vault-address: principal }
  {
    name: (string-ascii 50),
    location: (string-ascii 100),
    is-authorized: bool,
    capacity-grams: uint,
    holdings-grams: uint
  }
)

;; Registry of certified auditors
(define-map auditor-registry
  { auditor-address: principal }
  {
    organization: (string-ascii 50),
    credentials: (string-ascii 100),
    is-active: bool
  }
)

;; Transfer restrictions for specific tokens
(define-map transfer-restrictions
  { token-id: uint }
  {
    is-restricted: bool,
    reason: (string-ascii 100)
  }
)

;; Validates that a principal address is not the burn address
(define-private (is-valid-principal (address principal))
  (not (is-eq address 'SP000000000000000000002Q6VF78))
)

;; Validates that a short string field contains data
(define-private (is-valid-short-string (text (string-ascii 50)))
  (> (len text) u0)
)

;; Validates that a long string field contains data
(define-private (is-valid-long-string (text (string-ascii 100)))
  (> (len text) u0)
)

;; Validates certificate hash is exactly 32 bytes
(define-private (is-valid-certificate (cert-hash (buff 32)))
  (is-eq (len cert-hash) u32)
)

;; Validates token ID exists in the registry
(define-private (token-exists (token-id uint))
  (and (> token-id u0) (< token-id (var-get token-id-counter)))
)

;; Retrieves complete metadata for a specific token
(define-read-only (get-token-info (token-id uint))
  (map-get? token-registry { token-id: token-id })
)

;; Gets the balance of a specific token for an owner
(define-read-only (get-balance (owner principal) (token-id uint))
  (default-to u0 (get balance (map-get? owner-balances { owner: owner, token-id: token-id })))
)

;; Retrieves current market price data for a metal type
(define-read-only (get-metal-price (metal-type uint))
  (map-get? metal-prices { metal-type: metal-type })
)

;; Gets vault facility information
(define-read-only (get-vault-info (vault-address principal))
  (map-get? vault-registry { vault-address: vault-address })
)

;; Retrieves auditor credentials and status
(define-read-only (get-auditor-info (auditor-address principal))
  (map-get? auditor-registry { auditor-address: auditor-address })
)

;; Checks if a token has transfer restrictions
(define-read-only (is-transfer-restricted (token-id uint))
  (default-to false (get is-restricted (map-get? transfer-restrictions { token-id: token-id })))
)

;; Returns overall platform statistics
(define-read-only (get-platform-stats)
  {
    total-tokens-minted: (- (var-get token-id-counter) u1),
    total-weight-grams: (var-get total-metal-weight),
    is-paused: (var-get contract-paused)
  }
)

;; Calculates current market value of a token based on weight, purity, and price
(define-read-only (calculate-token-value (token-id uint))
  (match (get-token-info token-id)
    token-data
    (match (get-metal-price (get metal-type token-data))
      price-data
      (let (
        (weight (get weight-grams token-data))
        (purity (get purity-bps token-data))
        (price (get price-per-gram-cents price-data))
      )
        (ok (/ (* (* weight price) purity) u10000))
      )
      ERR-NOT-FOUND
    )
    ERR-NOT-FOUND
  )
)

;; Validates if a metal type is supported by the platform
(define-read-only (is-valid-metal-type (metal-type uint))
  (or 
    (is-eq metal-type metal-type-gold)
    (or
      (is-eq metal-type metal-type-silver)
      (or
        (is-eq metal-type metal-type-platinum)
        (is-eq metal-type metal-type-palladium)
      )
    )
  )
)

;; Verifies caller is the contract owner
(define-private (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

;; Verifies vault is authorized to mint tokens
(define-private (is-authorized-vault (vault-address principal))
  (default-to false (get is-authorized (map-get? vault-registry { vault-address: vault-address })))
)

;; Verifies auditor is certified and active
(define-private (is-certified-auditor (auditor-address principal))
  (default-to false (get is-active (map-get? auditor-registry { auditor-address: auditor-address })))
)

;; Updates vault holdings when metal is deposited or withdrawn
(define-private (update-vault-holdings (vault-address principal) (weight-change int))
  (match (map-get? vault-registry { vault-address: vault-address })
    vault-data
    (let (
      (current-holdings (get holdings-grams vault-data))
      (new-holdings (if (> weight-change 0)
                     (+ current-holdings (to-uint weight-change))
                     (- current-holdings (to-uint (- weight-change)))))
    )
      (map-set vault-registry
        { vault-address: vault-address }
        (merge vault-data { holdings-grams: new-holdings })
      )
      (ok true)
    )
    ERR-NOT-FOUND
  )
)

;; Pauses all platform operations for emergency situations
(define-public (pause-contract)
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (var-set contract-paused true)
    (ok true)
  )
)

;; Resumes platform operations after pause
(define-public (unpause-contract)
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (var-set contract-paused false)
    (ok true)
  )
)

;; Registers a new authorized vault facility
(define-public (register-vault (vault-address principal) (name (string-ascii 50)) (location (string-ascii 100)) (capacity uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-principal vault-address) ERR-INVALID-INPUT)
    (asserts! (is-valid-short-string name) ERR-INVALID-INPUT)
    (asserts! (is-valid-long-string location) ERR-INVALID-INPUT)
    (asserts! (> capacity u0) ERR-INVALID-AMOUNT)
    (map-set vault-registry
      { vault-address: vault-address }
      {
        name: name,
        location: location,
        is-authorized: true,
        capacity-grams: capacity,
        holdings-grams: u0
      }
    )
    (ok true)
  )
)

;; Revokes authorization for a vault facility
(define-public (revoke-vault (vault-address principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-principal vault-address) ERR-INVALID-INPUT)
    (match (map-get? vault-registry { vault-address: vault-address })
      vault-data
      (begin
        (map-set vault-registry
          { vault-address: vault-address }
          (merge vault-data { is-authorized: false })
        )
        (ok true)
      )
      ERR-NOT-FOUND
    )
  )
)

;; Registers a certified auditor for token verification
(define-public (register-auditor (auditor-address principal) (organization (string-ascii 50)) (credentials (string-ascii 100)))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-principal auditor-address) ERR-INVALID-INPUT)
    (asserts! (is-valid-short-string organization) ERR-INVALID-INPUT)
    (asserts! (is-valid-long-string credentials) ERR-INVALID-INPUT)
    (map-set auditor-registry
      { auditor-address: auditor-address }
      {
        organization: organization,
        credentials: credentials,
        is-active: true
      }
    )
    (ok true)
  )
)

;; Updates market price for a specific metal type
(define-public (update-metal-price (metal-type uint) (price-per-gram uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-metal-type metal-type) ERR-INVALID-METAL-TYPE)
    (asserts! (> price-per-gram u0) ERR-INVALID-PRICE)
    (map-set metal-prices
      { metal-type: metal-type }
      {
        price-per-gram-cents: price-per-gram,
        updated-at-height: block-height
      }
    )
    (ok true)
  )
)

;; Mints a new token representing physical metal in vault storage
(define-public (mint-token 
  (recipient principal)
  (metal-type uint)
  (weight-grams uint)
  (purity-bps uint)
  (certificate-hash (buff 32))
  (vault-location (string-ascii 50))
)
  (let (
    (new-token-id (var-get token-id-counter))
  )
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (is-authorized-vault tx-sender) ERR-VAULT-UNAUTHORIZED)
    (asserts! (is-valid-principal recipient) ERR-INVALID-INPUT)
    (asserts! (is-valid-metal-type metal-type) ERR-INVALID-METAL-TYPE)
    (asserts! (> weight-grams u0) ERR-INVALID-AMOUNT)
    (asserts! (and (> purity-bps u0) (<= purity-bps u10000)) ERR-PURITY-OUT-OF-RANGE)
    (asserts! (is-valid-certificate certificate-hash) ERR-INVALID-INPUT)
    (asserts! (is-valid-short-string vault-location) ERR-INVALID-INPUT)
    
    (match (get-metal-price metal-type)
      price-info
      (let (
        (market-value (/ (* (* weight-grams (get price-per-gram-cents price-info)) purity-bps) u10000))
      )
        (map-set token-registry
          { token-id: new-token-id }
          {
            owner: recipient,
            metal-type: metal-type,
            weight-grams: weight-grams,
            purity-bps: purity-bps,
            certificate-hash: certificate-hash,
            vault-location: vault-location,
            minted-at-height: block-height,
            last-audit-height: block-height,
            market-value-cents: market-value
          }
        )
        
        (map-set owner-balances
          { owner: recipient, token-id: new-token-id }
          { balance: u1 }
        )
        
        (try! (update-vault-holdings tx-sender (to-int weight-grams)))
        
        (var-set token-id-counter (+ new-token-id u1))
        (var-set total-metal-weight (+ (var-get total-metal-weight) weight-grams))
        
        (print {
          event: "token-minted",
          token-id: new-token-id,
          recipient: recipient,
          metal-type: metal-type,
          weight: weight-grams,
          vault: tx-sender
        })
        
        (ok new-token-id)
      )
      ERR-NOT-FOUND
    )
  )
)

;; Transfers token ownership from current owner to new recipient
(define-public (transfer-token (token-id uint) (sender principal) (recipient principal))
  (let (
    (sender-balance (get-balance sender token-id))
  )
    (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq tx-sender sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-valid-principal recipient) ERR-INVALID-INPUT)
    (asserts! (token-exists token-id) ERR-INVALID-INPUT)
    (asserts! (> sender-balance u0) ERR-INSUFFICIENT-BALANCE)
    (asserts! (not (is-transfer-restricted token-id)) ERR-TRANSFER-BLOCKED)
    
    (match (get-token-info token-id)
      token-data
      (begin
        (map-delete owner-balances { owner: sender, token-id: token-id })
        
        (map-set owner-balances
          { owner: recipient, token-id: token-id }
          { balance: u1 }
        )
        
        (map-set token-registry
          { token-id: token-id }
          (merge token-data { owner: recipient })
        )
        
        (print {
          event: "token-transferred",
          token-id: token-id,
          from: sender,
          to: recipient
        })
        
        (ok true)
      )
      ERR-NOT-FOUND
    )
  )
)

;; Burns a token when metal is withdrawn from vault
(define-public (burn-token (token-id uint))
  (begin
    (asserts! (token-exists token-id) ERR-INVALID-INPUT)
    (match (get-token-info token-id)
      token-data
      (let (
        (token-owner (get owner token-data))
        (weight (get weight-grams token-data))
      )
        (asserts! (not (var-get contract-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (or (is-eq tx-sender token-owner) (is-authorized-vault tx-sender)) ERR-NOT-AUTHORIZED)
        
        (map-delete owner-balances { owner: token-owner, token-id: token-id })
        (map-delete token-registry { token-id: token-id })
        
        (var-set total-metal-weight (- (var-get total-metal-weight) weight))
        
        (print {
          event: "token-burned",
          token-id: token-id,
          owner: token-owner,
          weight: weight
        })
        
        (ok true)
      )
      ERR-NOT-FOUND
    )
  )
)

;; Performs audit verification and updates certificate
(define-public (audit-token (token-id uint) (new-certificate (buff 32)))
  (begin
    (asserts! (is-certified-auditor tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (token-exists token-id) ERR-INVALID-INPUT)
    (asserts! (is-valid-certificate new-certificate) ERR-INVALID-INPUT)
    (match (get-token-info token-id)
      token-data
      (begin
        (map-set token-registry
          { token-id: token-id }
          (merge token-data {
            certificate-hash: new-certificate,
            last-audit-height: block-height
          })
        )
        
        (print {
          event: "token-audited",
          token-id: token-id,
          auditor: tx-sender,
          block: block-height
        })
        
        (ok true)
      )
      ERR-NOT-FOUND
    )
  )
)

;; Restricts transfers for a specific token
(define-public (restrict-transfer (token-id uint) (reason (string-ascii 100)))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (token-exists token-id) ERR-INVALID-INPUT)
    (asserts! (is-valid-long-string reason) ERR-INVALID-INPUT)
    (asserts! (is-some (get-token-info token-id)) ERR-NOT-FOUND)
    
    (map-set transfer-restrictions
      { token-id: token-id }
      {
        is-restricted: true,
        reason: reason
      }
    )
    
    (print {
      event: "transfer-restricted",
      token-id: token-id,
      reason: reason
    })
    
    (ok true)
  )
)

;; Removes transfer restriction from a token
(define-public (unrestrict-transfer (token-id uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (token-exists token-id) ERR-INVALID-INPUT)
    (asserts! (is-some (get-token-info token-id)) ERR-NOT-FOUND)
    
    (map-delete transfer-restrictions { token-id: token-id })
    
    (print {
      event: "transfer-unrestricted",
      token-id: token-id
    })
    
    (ok true)
  )
)

;; Processes multiple token minting operations in a single transaction
(define-public (batch-mint-tokens 
  (recipients (list 10 principal))
  (metal-types (list 10 uint))
  (weights (list 10 uint))
  (purities (list 10 uint))
  (certificates (list 10 (buff 32)))
  (locations (list 10 (string-ascii 50)))
)
  (let (
    (results (map mint-single-token
                 recipients
                 metal-types
                 weights
                 purities
                 certificates
                 locations))
  )
    (ok results)
  )
)

;; Helper function for batch minting individual tokens
(define-private (mint-single-token
  (recipient principal)
  (metal-type uint)
  (weight uint)
  (purity uint)
  (certificate (buff 32))
  (location (string-ascii 50))
)
  (mint-token recipient metal-type weight purity certificate location)
)

;; Emergency pause function for critical situations
(define-public (emergency-pause)
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (var-set contract-paused true)
    (print { event: "emergency-pause", block: block-height })
    (ok true)
  )
)

;; Updates token market value based on current metal prices
(define-public (refresh-token-value (token-id uint))
  (begin
    (asserts! (token-exists token-id) ERR-INVALID-INPUT)
    (match (get-token-info token-id)
      token-data
      (match (get-metal-price (get metal-type token-data))
        price-data
        (let (
          (weight (get weight-grams token-data))
          (purity (get purity-bps token-data))
          (price (get price-per-gram-cents price-data))
          (new-value (/ (* (* weight price) purity) u10000))
        )
          (map-set token-registry
            { token-id: token-id }
            (merge token-data { market-value-cents: new-value })
          )
          (ok new-value)
        )
        ERR-NOT-FOUND
      )
      ERR-NOT-FOUND
    )
  )
)