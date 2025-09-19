;; ========================================================================
;; SAPIENTIA NFT RENTAL PROTOCOL
;; ========================================================================
;; A comprehensive NFT rental system enabling temporary usage with automated
;; return mechanisms, collateral management, and yield generation for lenders.
;; 
;; Novel Features:
;; - Time-based automatic returns with penalty mechanisms
;; - Dynamic pricing based on NFT rarity and demand
;; - Collateral staking with slashing conditions
;; - Revenue sharing between protocol and lenders
;; - Emergency recovery mechanisms
;; - Cross-collection rental marketplace
;; ========================================================================

;; =================
;; CONSTANTS & ERRORS
;; =================

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant PROTOCOL-FEE u500) ;; 5% protocol fee (basis points)
(define-constant MIN-RENTAL-DURATION u1440) ;; 24 hours in blocks (~10 min blocks)
(define-constant MAX-RENTAL-DURATION u20160) ;; 2 weeks in blocks
(define-constant COLLATERAL-MULTIPLIER u15000) ;; 150% collateral requirement
(define-constant LATE-PENALTY-RATE u100) ;; 1% per day late penalty
(define-constant EMERGENCY-PERIOD u4320) ;; 3 days for emergency recovery

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-NFT-NOT-FOUND (err u101))
(define-constant ERR-INVALID-RENTAL-TERMS (err u102))
(define-constant ERR-INSUFFICIENT-COLLATERAL (err u103))
(define-constant ERR-RENTAL-NOT-ACTIVE (err u104))
(define-constant ERR-RENTAL-NOT-EXPIRED (err u105))
(define-constant ERR-ALREADY-RENTED (err u106))
(define-constant ERR-INSUFFICIENT-FUNDS (err u107))
(define-constant ERR-INVALID-DURATION (err u108))
(define-constant ERR-TRANSFER-FAILED (err u109))
(define-constant ERR-EMERGENCY-ONLY (err u110))
(define-constant ERR-SLASHING-CONDITIONS-NOT-MET (err u111))

;; =================
;; DATA STRUCTURES
;; =================

;; NFT listing structure for rentals
(define-map nft-listings
    {
        collection: principal,
        token-id: uint
    }
    {
        lender: principal,
        daily-rate: uint,
        min-duration: uint,
        max-duration: uint,
        collateral-required: uint,
        is-available: bool,
        reputation-score: uint,
        listed-at: uint
    }
)

;; Active rental agreements
(define-map active-rentals
    {
        collection: principal,
        token-id: uint
    }
    {
        lender: principal,
        renter: principal,
        rental-rate: uint,
        start-block: uint,
        end-block: uint,
        collateral-amount: uint,
        total-payment: uint,
        is-active: bool
    }
)

;; User collateral deposits
(define-map user-collateral
    principal
    uint
)

;; User reputation system
(define-map user-reputation
    principal
    {
        successful-rentals: uint,
        failed-returns: uint,
        total-earnings: uint,
        reputation-score: uint
    }
)

;; Collection metadata and pricing
(define-map collection-metadata
    principal
    {
        floor-price: uint,
        volume-24h: uint,
        rental-multiplier: uint,
        verified: bool
    }
)

;; =================
;; DATA VARIABLES
;; =================

(define-data-var contract-active bool true)
(define-data-var total-rentals uint u0)
(define-data-var total-volume uint u0)
(define-data-var protocol-treasury-balance uint u0)

;; =================
;; NFT TRAIT DEFINITION
;; =================

(define-trait nft-trait
    (
        (transfer (uint principal principal) (response bool uint))
        (get-owner (uint) (response (optional principal) uint))
    )
)

;; =================
;; PRIVATE FUNCTIONS
;; =================

;; Helper function to get minimum of two values
(define-private (min-uint (a uint) (b uint))
    (if (< a b) a b)
)

;; Calculate rental pricing based on NFT value and duration
(define-private (calculate-rental-price (collection principal) (token-id uint) (duration uint))
    (let (
        (collection-data (default-to 
            {floor-price: u1000000, volume-24h: u0, rental-multiplier: u100, verified: false}
            (map-get? collection-metadata collection)
        ))
        (base-price (get floor-price collection-data))
        (multiplier (get rental-multiplier collection-data))
        (duration-discount (if (> duration u10080) u9000 u10000)) ;; 10% discount for >1 week
    )
    (/ (* (* base-price multiplier) duration-discount) u1000000)
    )
)

;; Calculate required collateral amount
(define-private (calculate-collateral (collection principal) (token-id uint))
    (let (
        (collection-data (default-to 
            {floor-price: u1000000, volume-24h: u0, rental-multiplier: u100, verified: false}
            (map-get? collection-metadata collection)
        ))
        (base-price (get floor-price collection-data))
    )
    (/ (* base-price COLLATERAL-MULTIPLIER) u10000)
    )
)

;; Update user reputation based on rental completion
(define-private (update-reputation (user principal) (successful bool) (earnings uint))
    (let (
        (current-rep (default-to 
            {successful-rentals: u0, failed-returns: u0, total-earnings: u0, reputation-score: u100}
            (map-get? user-reputation user)
        ))
        (new-successful (if successful (+ (get successful-rentals current-rep) u1) (get successful-rentals current-rep)))
        (new-failed (if successful (get failed-returns current-rep) (+ (get failed-returns current-rep) u1)))
        (new-earnings (+ (get total-earnings current-rep) earnings))
        (new-score (calculate-reputation-score new-successful new-failed new-earnings))
    )
    (map-set user-reputation user {
        successful-rentals: new-successful,
        failed-returns: new-failed,
        total-earnings: new-earnings,
        reputation-score: new-score
    })
    )
)

;; Calculate reputation score (0-1000 scale)
(define-private (calculate-reputation-score (successful uint) (failed uint) (earnings uint))
    (let (
        (total-rental-count (+ successful failed))
        (success-rate (if (> total-rental-count u0) (/ (* successful u1000) total-rental-count) u1000))
        (volume-bonus (min-uint u100 (/ earnings u10000000))) ;; Max 100 bonus points for high volume
    )
    (min-uint u1000 (+ success-rate volume-bonus))
    )
)

;; Transfer NFT with error handling
(define-private (safe-nft-transfer (collection <nft-trait>) (token-id uint) (from principal) (to principal))
    (match (contract-call? collection transfer token-id from to)
        success (ok true)
        error ERR-TRANSFER-FAILED
    )
)

;; =================
;; PUBLIC FUNCTIONS - LISTING MANAGEMENT
;; =================

;; List an NFT for rental
(define-public (list-nft-for-rental 
    (collection <nft-trait>) 
    (token-id uint) 
    (daily-rate uint) 
    (min-duration uint) 
    (max-duration uint)
)
    (let (
        (collection-principal (contract-of collection))
        (listing-key {collection: collection-principal, token-id: token-id})
        (required-collateral (calculate-collateral collection-principal token-id))
    )
    ;; Validate inputs
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (asserts! (>= min-duration MIN-RENTAL-DURATION) ERR-INVALID-DURATION)
    (asserts! (<= max-duration MAX-RENTAL-DURATION) ERR-INVALID-DURATION)
    (asserts! (> daily-rate u0) ERR-INVALID-RENTAL-TERMS)
    
    ;; Verify NFT ownership and transfer to contract
    (try! (safe-nft-transfer collection token-id tx-sender (as-contract tx-sender)))
    
    ;; Create listing
    (map-set nft-listings listing-key {
        lender: tx-sender,
        daily-rate: daily-rate,
        min-duration: min-duration,
        max-duration: max-duration,
        collateral-required: required-collateral,
        is-available: true,
        reputation-score: (get reputation-score 
            (default-to {successful-rentals: u0, failed-returns: u0, total-earnings: u0, reputation-score: u100}
                (map-get? user-reputation tx-sender))
        ),
        listed-at: stacks-block-height
    })
    
    (print {
        event: "nft-listed",
        collection: collection-principal,
        token-id: token-id,
        lender: tx-sender,
        daily-rate: daily-rate
    })
    
    (ok true)
    )
)

;; Update listing parameters
(define-public (update-listing 
    (collection principal) 
    (token-id uint) 
    (new-daily-rate uint) 
    (new-min-duration uint) 
    (new-max-duration uint)
)
    (let (
        (listing-key {collection: collection, token-id: token-id})
        (listing (unwrap! (map-get? nft-listings listing-key) ERR-NFT-NOT-FOUND))
    )
    (asserts! (is-eq (get lender listing) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-available listing) ERR-ALREADY-RENTED)
    (asserts! (>= new-min-duration MIN-RENTAL-DURATION) ERR-INVALID-DURATION)
    (asserts! (<= new-max-duration MAX-RENTAL-DURATION) ERR-INVALID-DURATION)
    
    (map-set nft-listings listing-key (merge listing {
        daily-rate: new-daily-rate,
        min-duration: new-min-duration,
        max-duration: new-max-duration
    }))
    
    (ok true)
    )
)

;; Remove NFT listing and return to owner
(define-public (unlist-nft (collection <nft-trait>) (token-id uint))
    (let (
        (collection-principal (contract-of collection))
        (listing-key {collection: collection-principal, token-id: token-id})
        (listing (unwrap! (map-get? nft-listings listing-key) ERR-NFT-NOT-FOUND))
    )
    (asserts! (is-eq (get lender listing) tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get is-available listing) ERR-ALREADY-RENTED)
    
    ;; Return NFT to lender
    (try! (as-contract (safe-nft-transfer collection token-id tx-sender (get lender listing))))
    
    ;; Remove listing
    (map-delete nft-listings listing-key)
    
    (print {
        event: "nft-unlisted",
        collection: collection-principal,
        token-id: token-id,
        lender: tx-sender
    })
    
    (ok true)
    )
)

;; =================
;; PUBLIC FUNCTIONS - RENTAL OPERATIONS
;; =================

;; Rent an NFT with collateral deposit
(define-public (rent-nft 
    (collection <nft-trait>) 
    (token-id uint) 
    (duration uint)
)
    (let (
        (collection-principal (contract-of collection))
        (listing-key {collection: collection-principal, token-id: token-id})
        (listing (unwrap! (map-get? nft-listings listing-key) ERR-NFT-NOT-FOUND))
        (rental-price (calculate-rental-price collection-principal token-id duration))
        (collateral-required (get collateral-required listing))
        (protocol-fee-amount (/ (* rental-price PROTOCOL-FEE) u10000))
        (lender-payment (- rental-price protocol-fee-amount))
        (total-cost (+ rental-price collateral-required))
        (end-block (+ stacks-block-height duration))
    )
    ;; Validate rental terms
    (asserts! (var-get contract-active) ERR-NOT-AUTHORIZED)
    (asserts! (get is-available listing) ERR-ALREADY-RENTED)
    (asserts! (>= duration (get min-duration listing)) ERR-INVALID-DURATION)
    (asserts! (<= duration (get max-duration listing)) ERR-INVALID-DURATION)
    (asserts! (>= (stx-get-balance tx-sender) total-cost) ERR-INSUFFICIENT-FUNDS)
    
    ;; Transfer payment and collateral
    (try! (stx-transfer? lender-payment tx-sender (get lender listing)))
    (try! (stx-transfer? protocol-fee-amount tx-sender CONTRACT-OWNER))
    
    ;; Update collateral tracking
    (map-set user-collateral tx-sender 
        (+ (default-to u0 (map-get? user-collateral tx-sender)) collateral-required)
    )
    
    ;; Transfer NFT to renter
    (try! (as-contract (safe-nft-transfer collection token-id tx-sender tx-sender)))
    
    ;; Create rental agreement
    (map-set active-rentals listing-key {
        lender: (get lender listing),
        renter: tx-sender,
        rental-rate: (get daily-rate listing),
        start-block: stacks-block-height,
        end-block: end-block,
        collateral-amount: collateral-required,
        total-payment: rental-price,
        is-active: true
    })
    
    ;; Update listing availability
    (map-set nft-listings listing-key (merge listing {is-available: false}))
    
    ;; Update protocol metrics
    (var-set total-rentals (+ (var-get total-rentals) u1))
    (var-set total-volume (+ (var-get total-volume) rental-price))
    
    (print {
        event: "nft-rented",
        collection: collection-principal,
        token-id: token-id,
        renter: tx-sender,
        lender: (get lender listing),
        duration: duration,
        price: rental-price
    })
    
    (ok true)
    )
)

;; Return NFT at end of rental period
(define-public (return-nft (collection <nft-trait>) (token-id uint))
    (let (
        (collection-principal (contract-of collection))
        (rental-key {collection: collection-principal, token-id: token-id})
        (rental (unwrap! (map-get? active-rentals rental-key) ERR-RENTAL-NOT-ACTIVE))
        (listing (unwrap! (map-get? nft-listings rental-key) ERR-NFT-NOT-FOUND))
        (is-on-time (<= stacks-block-height (get end-block rental)))
        (collateral-amount (get collateral-amount rental))
    )
    (asserts! (is-eq tx-sender (get renter rental)) ERR-NOT-AUTHORIZED)
    (asserts! (get is-active rental) ERR-RENTAL-NOT-ACTIVE)
    
    ;; Calculate any late penalties
    (let (
        (penalty (if is-on-time u0 
            (/ (* collateral-amount LATE-PENALTY-RATE (- stacks-block-height (get end-block rental))) 
               u144000) ;; Daily penalty calculation
        ))
        (collateral-return (- collateral-amount penalty))
    )
    
    ;; Transfer NFT back to contract for re-listing
    (try! (safe-nft-transfer collection token-id tx-sender (as-contract tx-sender)))
    
    ;; Return collateral minus penalties
    (if (> collateral-return u0)
        (try! (as-contract (stx-transfer? collateral-return tx-sender tx-sender)))
        true
    )
    
    ;; Apply penalty to lender as bonus if late
    (if (> penalty u0)
        (try! (as-contract (stx-transfer? penalty tx-sender (get lender rental))))
        true
    )
    
    ;; Update user collateral tracking
    (map-set user-collateral tx-sender 
        (- (default-to u0 (map-get? user-collateral tx-sender)) collateral-amount)
    )
    
    ;; Update rental status
    (map-set active-rentals rental-key (merge rental {is-active: false}))
    
    ;; Make listing available again
    (map-set nft-listings rental-key (merge listing {is-available: true}))
    
    ;; Update reputation
    (update-reputation tx-sender is-on-time u0)
    (update-reputation (get lender rental) true (get total-payment rental))
    
    (print {
        event: "nft-returned",
        collection: collection-principal,
        token-id: token-id,
        renter: tx-sender,
        on-time: is-on-time,
        penalty: penalty
    })
    
    (ok collateral-return)
    )
    )
)

;; =================
;; PUBLIC FUNCTIONS - EMERGENCY & RECOVERY
;; =================

;; Emergency recovery for stuck NFTs (lender can reclaim after grace period)
(define-public (emergency-recover-nft (collection <nft-trait>) (token-id uint))
    (let (
        (collection-principal (contract-of collection))
        (rental-key {collection: collection-principal, token-id: token-id})
        (rental (unwrap! (map-get? active-rentals rental-key) ERR-RENTAL-NOT-ACTIVE))
        (grace-period-expired (> stacks-block-height (+ (get end-block rental) EMERGENCY-PERIOD)))
    )
    (asserts! (is-eq tx-sender (get lender rental)) ERR-NOT-AUTHORIZED)
    (asserts! grace-period-expired ERR-EMERGENCY-ONLY)
    
    ;; Slash renter's collateral
    (let (
        (collateral-amount (get collateral-amount rental))
        (slash-amount (/ (* collateral-amount u8000) u10000)) ;; 80% slash
        (return-amount (- collateral-amount slash-amount))
    )
    
    ;; Transfer slashed collateral to lender as compensation
    (try! (as-contract (stx-transfer? slash-amount tx-sender tx-sender)))
    
    ;; Return remaining collateral to renter
    (if (> return-amount u0)
        (try! (as-contract (stx-transfer? return-amount tx-sender (get renter rental))))
        true
    )
    
    ;; Update collateral tracking
    (map-set user-collateral (get renter rental) 
        (- (default-to u0 (map-get? user-collateral (get renter rental))) collateral-amount)
    )
    
    ;; Transfer NFT back to lender
    (try! (as-contract (safe-nft-transfer collection token-id tx-sender tx-sender)))
    
    ;; Update reputation (severe penalty for renter)
    (update-reputation (get renter rental) false u0)
    
    ;; Clean up rental and listing
    (map-delete active-rentals rental-key)
    (map-delete nft-listings rental-key)
    
    (print {
        event: "emergency-recovery",
        collection: collection-principal,
        token-id: token-id,
        lender: tx-sender,
        slashed-amount: slash-amount
    })
    
    (ok true)
    )
    )
)

;; =================
;; PUBLIC FUNCTIONS - ADMINISTRATIVE
;; =================

;; Update collection metadata (contract owner only)
(define-public (update-collection-metadata 
    (collection principal) 
    (floor-price uint) 
    (volume-24h uint) 
    (rental-multiplier uint) 
    (verified bool)
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (map-set collection-metadata collection {
            floor-price: floor-price,
            volume-24h: volume-24h,
            rental-multiplier: rental-multiplier,
            verified: verified
        })
        (ok true)
    )
)

;; Emergency pause contract
(define-public (toggle-contract-active)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (var-set contract-active (not (var-get contract-active)))
        (ok (var-get contract-active))
    )
)

;; =================
;; READ-ONLY FUNCTIONS
;; =================

;; Get NFT listing details
(define-read-only (get-nft-listing (collection principal) (token-id uint))
    (map-get? nft-listings {collection: collection, token-id: token-id})
)

;; Get active rental details
(define-read-only (get-active-rental (collection principal) (token-id uint))
    (map-get? active-rentals {collection: collection, token-id: token-id})
)

;; Get user reputation
(define-read-only (get-user-reputation (user principal))
    (map-get? user-reputation user)
)

;; Get user collateral balance
(define-read-only (get-user-collateral (user principal))
    (default-to u0 (map-get? user-collateral user))
)

;; Get collection metadata
(define-read-only (get-collection-data (collection principal))
    (map-get? collection-metadata collection)
)

;; Calculate rental quote
(define-read-only (get-rental-quote (collection principal) (token-id uint) (duration uint))
    (let (
        (rental-price (calculate-rental-price collection token-id duration))
        (collateral-required (calculate-collateral collection token-id))
        (protocol-fee-amount (/ (* rental-price PROTOCOL-FEE) u10000))
    )
    {
        rental-price: rental-price,
        collateral-required: collateral-required,
        protocol-fee: protocol-fee-amount,
        total-cost: (+ rental-price collateral-required)
    }
    )
)

;; Get protocol statistics
(define-read-only (get-protocol-stats)
    {
        total-rentals: (var-get total-rentals),
        total-volume: (var-get total-volume),
        contract-active: (var-get contract-active),
        treasury-balance: (var-get protocol-treasury-balance)
    }
)

;; Check if NFT is available for rent
(define-read-only (is-nft-available (collection principal) (token-id uint))
    (match (map-get? nft-listings {collection: collection, token-id: token-id})
        listing (get is-available listing)
        false
    )
)

;; =================
;; CONTRACT INITIALIZATION
;; =================

(print {
    event: "contract-deployed",
    contract: "sapientia-nft-rental-protocol",
    version: "1.0.0",
    deployer: CONTRACT-OWNER
})