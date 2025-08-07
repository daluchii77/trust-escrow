;; Trust Escrow - Decentralized Escrow Smart Contract
;; A secure peer-to-peer transaction system with dispute resolution

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-escrow (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-insufficient-funds (err u104))
(define-constant err-already-exists (err u105))
(define-constant err-deadline-passed (err u106))
(define-constant err-deadline-not-passed (err u107))
(define-constant err-invalid-amount (err u108))
(define-constant err-self-escrow (err u109))

;; Data Variables
(define-data-var escrow-counter uint u0)
(define-data-var platform-fee uint u25) ;; 0.25% = 25 basis points
(define-data-var total-fees-collected uint u0)
(define-data-var arbiter-pool (list 10 principal) (list))

;; Data Maps
(define-map escrows
    uint
    {
        buyer: principal,
        seller: principal,
        arbiter: (optional principal),
        amount: uint,
        fee: uint,
        status: (string-ascii 20),
        deadline: uint,
        description: (string-utf8 256),
        dispute-reason: (optional (string-utf8 256))
    }
)

(define-map user-escrows principal (list 100 uint))
(define-map arbiter-reputation principal { resolved: uint, disputed: uint, rating: uint })

;; Private Functions
(define-private (calculate-fee (amount uint))
    (/ (* amount (var-get platform-fee)) u10000)
)

(define-private (is-participant (escrow-id uint) (user principal))
    (match (map-get? escrows escrow-id)
        escrow (or 
            (is-eq (get buyer escrow) user)
            (is-eq (get seller escrow) user)
            (match (get arbiter escrow)
                arbiter-addr (is-eq arbiter-addr user)
                false
            )
        )
        false
    )
)

(define-private (add-escrow-to-user (user principal) (escrow-id uint))
    (let ((current-escrows (default-to (list) (map-get? user-escrows user))))
        (map-set user-escrows user (unwrap! (as-max-len? (append current-escrows escrow-id) u100) err-invalid-escrow))
        (ok true)
    )
)

(define-private (update-arbiter-stats (arbiter principal) (resolved bool))
    (let ((current-stats (default-to { resolved: u0, disputed: u0, rating: u0 } 
                         (map-get? arbiter-reputation arbiter))))
        (if resolved
            (map-set arbiter-reputation arbiter 
                (merge current-stats { resolved: (+ (get resolved current-stats) u1) }))
            (map-set arbiter-reputation arbiter 
                (merge current-stats { disputed: (+ (get disputed current-stats) u1) }))
        )
    )
)

;; Public Functions
(define-public (create-escrow (seller principal) (amount uint) (deadline uint) 
                             (description (string-utf8 256)) (arbiter (optional principal)))
    (let (
        (escrow-id (+ (var-get escrow-counter) u1))
        (fee (calculate-fee amount))
        (total-amount (+ amount fee))
    )
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (not (is-eq tx-sender seller)) err-self-escrow)
        (asserts! (> deadline stacks-block-height) err-deadline-passed)
        (asserts! (>= (stx-get-balance tx-sender) total-amount) err-insufficient-funds)
        
        (try! (stx-transfer? total-amount tx-sender (as-contract tx-sender)))
        
        (map-set escrows escrow-id {
            buyer: tx-sender,
            seller: seller,
            arbiter: arbiter,
            amount: amount,
            fee: fee,
            status: "pending",
            deadline: deadline,
            description: description,
            dispute-reason: none
        })
        
        (var-set escrow-counter escrow-id)
        (try! (add-escrow-to-user tx-sender escrow-id))
        (try! (add-escrow-to-user seller escrow-id))
        
        (match arbiter
            arbiter-addr (try! (add-escrow-to-user arbiter-addr escrow-id))
            true
        )
        
        (ok escrow-id)
    )
)

(define-public (release-funds (escrow-id uint))
    (let ((escrow (unwrap! (map-get? escrows escrow-id) err-invalid-escrow)))
        (asserts! (is-eq (get buyer escrow) tx-sender) err-unauthorized)
        (asserts! (is-eq (get status escrow) "pending") err-invalid-status)
        
        (try! (as-contract (stx-transfer? (get amount escrow) tx-sender (get seller escrow))))
        (try! (as-contract (stx-transfer? (get fee escrow) tx-sender contract-owner)))
        
        (var-set total-fees-collected (+ (var-get total-fees-collected) (get fee escrow)))
        
        (map-set escrows escrow-id 
            (merge escrow { status: "completed" }))
        
        (match (get arbiter escrow)
            arbiter-addr (update-arbiter-stats arbiter-addr true)
            true
        )
        
        (ok true)
    )
)

(define-public (refund-buyer (escrow-id uint))
    (let ((escrow (unwrap! (map-get? escrows escrow-id) err-invalid-escrow)))
        (asserts! (or 
            (is-eq (get seller escrow) tx-sender)
            (and (is-eq (get buyer escrow) tx-sender) 
                 (> stacks-block-height (get deadline escrow)))
        ) err-unauthorized)
        (asserts! (is-eq (get status escrow) "pending") err-invalid-status)
        
        (try! (as-contract (stx-transfer? (+ (get amount escrow) (get fee escrow)) 
                                         tx-sender (get buyer escrow))))
        
        (map-set escrows escrow-id 
            (merge escrow { status: "refunded" }))
        
        (ok true)
    )
)

(define-public (raise-dispute (escrow-id uint) (reason (string-utf8 256)))
    (let ((escrow (unwrap! (map-get? escrows escrow-id) err-invalid-escrow)))
        (asserts! (is-participant escrow-id tx-sender) err-unauthorized)
        (asserts! (is-eq (get status escrow) "pending") err-invalid-status)
        (asserts! (is-some (get arbiter escrow)) err-invalid-escrow)
        
        (map-set escrows escrow-id 
            (merge escrow { 
                status: "disputed",
                dispute-reason: (some reason)
            }))
        
        (match (get arbiter escrow)
            arbiter-addr (update-arbiter-stats arbiter-addr false)
            true
        )
        
        (ok true)
    )
)

(define-public (resolve-dispute (escrow-id uint) (release-to-seller bool))
    (let ((escrow (unwrap! (map-get? escrows escrow-id) err-invalid-escrow)))
        (asserts! (is-eq (some tx-sender) (get arbiter escrow)) err-unauthorized)
        (asserts! (is-eq (get status escrow) "disputed") err-invalid-status)
        
        (if release-to-seller
            (begin
                (try! (as-contract (stx-transfer? (get amount escrow) tx-sender (get seller escrow))))
                (map-set escrows escrow-id (merge escrow { status: "resolved-seller" }))
            )
            (begin
                (try! (as-contract (stx-transfer? (get amount escrow) tx-sender (get buyer escrow))))
                (map-set escrows escrow-id (merge escrow { status: "resolved-buyer" }))
            )
        )
        
        (try! (as-contract (stx-transfer? (get fee escrow) tx-sender contract-owner)))
        (var-set total-fees-collected (+ (var-get total-fees-collected) (get fee escrow)))
        
        (update-arbiter-stats tx-sender true)
        
        (ok true)
    )
)

(define-public (add-arbiter (arbiter principal))
    (let ((current-arbiters (var-get arbiter-pool)))
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (< (len current-arbiters) u10) err-invalid-escrow)
        
        (var-set arbiter-pool (unwrap! (as-max-len? (append current-arbiters arbiter) u10) err-invalid-escrow))
        (ok true)
    )
)

(define-public (update-platform-fee (new-fee uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= new-fee u1000) err-invalid-amount) ;; Max 10%
        (var-set platform-fee new-fee)
        (ok true)
    )
)

;; Read-only Functions
(define-read-only (get-escrow (escrow-id uint))
    (map-get? escrows escrow-id)
)

(define-read-only (get-user-escrows (user principal))
    (default-to (list) (map-get? user-escrows user))
)

(define-read-only (get-arbiter-stats (arbiter principal))
    (map-get? arbiter-reputation arbiter)
)

(define-read-only (get-platform-fee)
    (var-get platform-fee)
)

(define-read-only (get-total-fees)
    (var-get total-fees-collected)
)

(define-read-only (get-arbiter-pool)
    (var-get arbiter-pool)
)

(define-read-only (get-escrow-counter)
    (var-get escrow-counter)
)