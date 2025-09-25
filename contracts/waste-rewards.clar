;; Waste Rewards Smart Contract
;; Track recycling activities and distribute token rewards for environmental participation
;; Incentivize proper waste segregation and recycling through blockchain-based rewards

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ACTIVITY-NOT-FOUND (err u101))
(define-constant ERR-USER-NOT-FOUND (err u102))
(define-constant ERR-INSUFFICIENT-BALANCE (err u103))
(define-constant ERR-INVALID-AMOUNT (err u104))
(define-constant ERR-ALREADY-VERIFIED (err u105))
(define-constant ERR-INVALID-ACTIVITY-TYPE (err u106))
(define-constant ERR-CHALLENGE-NOT-FOUND (err u107))
(define-constant ERR-CHALLENGE-ENDED (err u108))
(define-constant ERR-ALREADY-PARTICIPATING (err u109))
(define-constant ERR-VERIFICATION-FAILED (err u110))

;; Activity Types
(define-constant ACTIVITY-RECYCLING u1)
(define-constant ACTIVITY-COMPOSTING u2)
(define-constant ACTIVITY-WASTE-REDUCTION u3)
(define-constant ACTIVITY-COMMUNITY-SERVICE u4)
(define-constant ACTIVITY-EDUCATION u5)

;; Verification Status
(define-constant STATUS-PENDING u1)
(define-constant STATUS-VERIFIED u2)
(define-constant STATUS-REJECTED u3)

;; Reward Multipliers (per 10000)
(define-constant RECYCLING-MULTIPLIER u100)     ;; 1.0x base rate
(define-constant COMPOSTING-MULTIPLIER u120)    ;; 1.2x base rate
(define-constant REDUCTION-MULTIPLIER u150)     ;; 1.5x base rate
(define-constant COMMUNITY-MULTIPLIER u200)     ;; 2.0x base rate
(define-constant EDUCATION-MULTIPLIER u300)     ;; 3.0x base rate

;; Platform Configuration
(define-constant BASE-REWARD-RATE u1000000)     ;; 1 token per kg
(define-constant MIN-ACTIVITY-WEIGHT u1)        ;; 0.001 kg minimum
(define-constant MAX-DAILY-REWARDS u50000000)   ;; 50 tokens max per day
(define-constant STREAK-BONUS-RATE u1000)       ;; 10% bonus per 10-day streak

;; Data Variables
(define-data-var activity-counter uint u0)
(define-data-var challenge-counter uint u0)
(define-data-var total-rewards-distributed uint u0)
(define-data-var total-waste-processed uint u0)
(define-data-var platform-token-pool uint u0)

;; User Profiles
(define-map user-profiles
    principal
    {
        name: (string-ascii 64),
        registration-date: uint,
        total-activities: uint,
        total-rewards-earned: uint,
        current-streak: uint,
        longest-streak: uint,
        last-activity-date: uint,
        reputation-score: uint,
        preferred-activities: (list 5 uint),
        is-validator: bool
    }
)

;; Activities
(define-map activities
    uint ;; activity-id
    {
        user: principal,
        activity-type: uint,
        weight-kg: uint,        ;; weight in grams (kg * 1000)
        location-lat: int,      ;; latitude * 1000000
        location-lng: int,      ;; longitude * 1000000
        description: (string-ascii 256),
        photo-hash: (optional (string-ascii 64)),
        timestamp: uint,
        verification-status: uint,
        verified-by: (optional principal),
        verification-date: (optional uint),
        reward-amount: uint,
        environmental-impact: uint  ;; CO2 saved in grams
    }
)

;; Community Challenges
(define-map challenges
    uint ;; challenge-id
    {
        title: (string-ascii 128),
        description: (string-ascii 512),
        creator: principal,
        start-date: uint,
        end-date: uint,
        target-amount: uint,     ;; target waste amount in kg
        current-amount: uint,
        participant-count: uint,
        reward-pool: uint,
        activity-types: (list 5 uint),
        is-active: bool
    }
)

;; Challenge Participants
(define-map challenge-participants
    {challenge-id: uint, user: principal}
    {
        join-date: uint,
        contribution: uint,      ;; waste amount contributed in kg
        activities-count: uint,
        rank: (optional uint),
        reward-earned: uint
    }
)

;; Validators
(define-map validators
    principal
    {
        name: (string-ascii 64),
        approval-date: uint,
        verifications-count: uint,
        accuracy-score: uint,    ;; 0-100 percentage
        is-active: bool,
        specialization: (list 3 uint) ;; activity types they can verify
    }
)

;; Reward Balances
(define-map reward-balances
    principal
    uint ;; available balance
)

;; Daily Activity Tracking
(define-map daily-activity-stats
    {user: principal, date: uint}
    {
        activities-count: uint,
        total-weight: uint,
        rewards-earned: uint
    }
)

;; Environmental Impact Tracking
(define-map environmental-impact
    principal
    {
        total-waste-diverted: uint,     ;; kg * 1000
        co2-saved: uint,               ;; grams of CO2
        trees-saved: uint,             ;; equivalent trees * 100
        energy-saved: uint,            ;; kWh * 1000
        water-saved: uint              ;; liters * 1000
    }
)

;; Activity Categories
(define-map activity-categories
    uint ;; activity-type
    {
        name: (string-ascii 32),
        base-reward-rate: uint,
        multiplier: uint,
        min-weight: uint,
        max-weight: uint,
        verification-required: bool
    }
)

;; Public Functions

;; Register user profile
(define-public (register-user (name (string-ascii 64)))
    (let
        (
            (existing-profile (map-get? user-profiles tx-sender))
        )
        ;; Check if user already registered
        (asserts! (is-none existing-profile) ERR-USER-NOT-FOUND)
        
        ;; Create user profile
        (map-set user-profiles tx-sender {
            name: name,
            registration-date: stacks-block-height,
            total-activities: u0,
            total-rewards-earned: u0,
            current-streak: u0,
            longest-streak: u0,
            last-activity-date: u0,
            reputation-score: u50,
            preferred-activities: (list),
            is-validator: false
        })
        
        ;; Initialize reward balance
        (map-set reward-balances tx-sender u0)
        
        ;; Initialize environmental impact
        (map-set environmental-impact tx-sender {
            total-waste-diverted: u0,
            co2-saved: u0,
            trees-saved: u0,
            energy-saved: u0,
            water-saved: u0
        })
        
        (ok true)
    )
)

;; Register waste activity
(define-public (register-activity
    (activity-type uint)
    (weight-kg uint)
    (location-lat int)
    (location-lng int)
    (description (string-ascii 256))
    (photo-hash (optional (string-ascii 64)))
    )
    (let
        (
            (activity-id (+ (var-get activity-counter) u1))
            (user-profile (unwrap! (map-get? user-profiles tx-sender) ERR-USER-NOT-FOUND))
            (today (/ stacks-block-height u144))  ;; Approximate day
        )
        ;; Validate activity type
        (asserts! (and (>= activity-type u1) (<= activity-type u5)) ERR-INVALID-ACTIVITY-TYPE)
        (asserts! (>= weight-kg MIN-ACTIVITY-WEIGHT) ERR-INVALID-AMOUNT)
        
        ;; Calculate preliminary reward
        (let
            (
                (base-reward (/ (* weight-kg BASE-REWARD-RATE) u1000))
                (multiplier (get-activity-multiplier activity-type))
                (reward-amount (/ (* base-reward multiplier) u10000))
                (env-impact (calculate-environmental-impact activity-type weight-kg))
            )
            
            ;; Create activity record
            (map-set activities activity-id {
                user: tx-sender,
                activity-type: activity-type,
                weight-kg: weight-kg,
                location-lat: location-lat,
                location-lng: location-lng,
                description: description,
                photo-hash: photo-hash,
                timestamp: stacks-block-height,
                verification-status: (if (> activity-type u3) STATUS-PENDING STATUS-VERIFIED),
                verified-by: (if (> activity-type u3) none (some tx-sender)),
                verification-date: (if (> activity-type u3) none (some stacks-block-height)),
                reward-amount: reward-amount,
                environmental-impact: env-impact
            })
            
            ;; Update daily stats
            (let
                (
                    (current-daily-stats (default-to
                        {activities-count: u0, total-weight: u0, rewards-earned: u0}
                        (map-get? daily-activity-stats {user: tx-sender, date: today})
                    ))
                )
                (map-set daily-activity-stats {user: tx-sender, date: today}
                    {
                        activities-count: (+ (get activities-count current-daily-stats) u1),
                        total-weight: (+ (get total-weight current-daily-stats) weight-kg),
                        rewards-earned: (+ (get rewards-earned current-daily-stats) reward-amount)
                    }
                )
            )
            
            ;; Update user profile
            (map-set user-profiles tx-sender
                (merge user-profile {
                    total-activities: (+ (get total-activities user-profile) u1),
                    last-activity-date: stacks-block-height
                })
            )
            
            ;; Auto-approve simple activities and add rewards
            (if (<= activity-type u3)
                (begin
                    (try! (add-rewards tx-sender reward-amount))
                    (update-environmental-impact tx-sender activity-type weight-kg env-impact)
                )
                true
            )
            
            ;; Update counters
            (var-set activity-counter activity-id)
            (var-set total-waste-processed (+ (var-get total-waste-processed) weight-kg))
            
            (ok activity-id)
        )
    )
)

;; Verify activity (validator only)
(define-public (verify-activity
    (activity-id uint)
    (approve bool)
    (notes (optional (string-ascii 256)))
    )
    (let
        (
            (activity (unwrap! (map-get? activities activity-id) ERR-ACTIVITY-NOT-FOUND))
            (validator (unwrap! (map-get? validators tx-sender) ERR-NOT-AUTHORIZED))
        )
        ;; Validate verifier authorization
        (asserts! (get is-active validator) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get verification-status activity) STATUS-PENDING) ERR-ALREADY-VERIFIED)
        
        ;; Update activity verification
        (map-set activities activity-id
            (merge activity {
                verification-status: (if approve STATUS-VERIFIED STATUS-REJECTED),
                verified-by: (some tx-sender),
                verification-date: (some stacks-block-height)
            })
        )
        
        ;; If approved, add rewards
        (if approve
            (begin
                (try! (add-rewards (get user activity) (get reward-amount activity)))
                (update-environmental-impact
                    (get user activity)
                    (get activity-type activity)
                    (get weight-kg activity)
                    (get environmental-impact activity)
                )
            )
            true
        )
        
        ;; Update validator stats
        (map-set validators tx-sender
            (merge validator {
                verifications-count: (+ (get verifications-count validator) u1)
            })
        )
        
        (ok approve)
    )
)

;; Create community challenge
(define-public (create-challenge
    (title (string-ascii 128))
    (description (string-ascii 512))
    (duration-blocks uint)
    (target-amount uint)
    (reward-pool uint)
    (activity-types (list 5 uint))
    )
    (let
        (
            (challenge-id (+ (var-get challenge-counter) u1))
            (user-profile (unwrap! (map-get? user-profiles tx-sender) ERR-USER-NOT-FOUND))
        )
        ;; Validate inputs
        (asserts! (> duration-blocks u0) ERR-INVALID-AMOUNT)
        (asserts! (> target-amount u0) ERR-INVALID-AMOUNT)
        (asserts! (> reward-pool u0) ERR-INVALID-AMOUNT)
        
        ;; Transfer reward pool to contract
        (try! (stx-transfer? reward-pool tx-sender (as-contract tx-sender)))
        
        ;; Create challenge
        (map-set challenges challenge-id {
            title: title,
            description: description,
            creator: tx-sender,
            start-date: stacks-block-height,
            end-date: (+ stacks-block-height duration-blocks),
            target-amount: target-amount,
            current-amount: u0,
            participant-count: u0,
            reward-pool: reward-pool,
            activity-types: activity-types,
            is-active: true
        })
        
        ;; Update counter
        (var-set challenge-counter challenge-id)
        
        (ok challenge-id)
    )
)

;; Join community challenge
(define-public (join-challenge (challenge-id uint))
    (let
        (
            (challenge (unwrap! (map-get? challenges challenge-id) ERR-CHALLENGE-NOT-FOUND))
            (user-profile (unwrap! (map-get? user-profiles tx-sender) ERR-USER-NOT-FOUND))
            (existing-participation (map-get? challenge-participants {challenge-id: challenge-id, user: tx-sender}))
        )
        ;; Validate challenge and participation
        (asserts! (get is-active challenge) ERR-CHALLENGE-ENDED)
        (asserts! (< stacks-block-height (get end-date challenge)) ERR-CHALLENGE-ENDED)
        (asserts! (is-none existing-participation) ERR-ALREADY-PARTICIPATING)
        
        ;; Add participant
        (map-set challenge-participants {challenge-id: challenge-id, user: tx-sender} {
            join-date: stacks-block-height,
            contribution: u0,
            activities-count: u0,
            rank: none,
            reward-earned: u0
        })
        
        ;; Update challenge participant count
        (map-set challenges challenge-id
            (merge challenge {
                participant-count: (+ (get participant-count challenge) u1)
            })
        )
        
        (ok true)
    )
)

;; Claim rewards
(define-public (claim-rewards (amount uint))
    (let
        (
            (current-balance (default-to u0 (map-get? reward-balances tx-sender)))
        )
        ;; Validate claim
        (asserts! (>= current-balance amount) ERR-INSUFFICIENT-BALANCE)
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        
        ;; Transfer tokens (placeholder - in production would mint/transfer actual tokens)
        (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))
        
        ;; Update balance
        (map-set reward-balances tx-sender (- current-balance amount))
        
        (ok amount)
    )
)

;; Private Functions

;; Get activity multiplier
(define-private (get-activity-multiplier (activity-type uint))
    (if (is-eq activity-type ACTIVITY-RECYCLING) RECYCLING-MULTIPLIER
    (if (is-eq activity-type ACTIVITY-COMPOSTING) COMPOSTING-MULTIPLIER
    (if (is-eq activity-type ACTIVITY-WASTE-REDUCTION) REDUCTION-MULTIPLIER
    (if (is-eq activity-type ACTIVITY-COMMUNITY-SERVICE) COMMUNITY-MULTIPLIER
    EDUCATION-MULTIPLIER))))
)

;; Calculate environmental impact
(define-private (calculate-environmental-impact (activity-type uint) (weight-kg uint))
    ;; Simplified calculation - in production would use more sophisticated models
    (if (is-eq activity-type ACTIVITY-RECYCLING)
        (* weight-kg u2000)  ;; 2kg CO2 saved per kg recycled
        (if (is-eq activity-type ACTIVITY-COMPOSTING)
            (* weight-kg u1500)  ;; 1.5kg CO2 saved per kg composted
            (* weight-kg u1000)  ;; 1kg CO2 saved per kg for other activities
        )
    )
)

;; Add rewards to user balance
(define-private (add-rewards (user principal) (amount uint))
    (let
        (
            (current-balance (default-to u0 (map-get? reward-balances user)))
            (user-profile (unwrap! (map-get? user-profiles user) ERR-USER-NOT-FOUND))
        )
        ;; Update reward balance
        (map-set reward-balances user (+ current-balance amount))
        
        ;; Update user profile
        (map-set user-profiles user
            (merge user-profile {
                total-rewards-earned: (+ (get total-rewards-earned user-profile) amount)
            })
        )
        
        ;; Update global stats
        (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) amount))
        
        (ok amount)
    )
)

;; Update environmental impact
(define-private (update-environmental-impact
    (user principal)
    (activity-type uint)
    (weight-kg uint)
    (co2-saved uint)
    )
    (let
        (
            (current-impact (default-to {
                total-waste-diverted: u0,
                co2-saved: u0,
                trees-saved: u0,
                energy-saved: u0,
                water-saved: u0
            } (map-get? environmental-impact user)))
        )
        (map-set environmental-impact user
            (merge current-impact {
                total-waste-diverted: (+ (get total-waste-diverted current-impact) weight-kg),
                co2-saved: (+ (get co2-saved current-impact) co2-saved)
            })
        )
    )
)

;; Read-Only Functions

;; Get user profile
(define-read-only (get-user-profile (user principal))
    (map-get? user-profiles user)
)

;; Get activity details
(define-read-only (get-activity (activity-id uint))
    (map-get? activities activity-id)
)

;; Get reward balance
(define-read-only (get-reward-balance (user principal))
    (default-to u0 (map-get? reward-balances user))
)

;; Get challenge info
(define-read-only (get-challenge (challenge-id uint))
    (map-get? challenges challenge-id)
)

;; Get environmental impact
(define-read-only (get-environmental-impact (user principal))
    (map-get? environmental-impact user)
)

;; Get platform statistics
(define-read-only (get-platform-stats)
    {
        total-activities: (var-get activity-counter),
        total-challenges: (var-get challenge-counter),
        total-rewards-distributed: (var-get total-rewards-distributed),
        total-waste-processed: (var-get total-waste-processed),
        platform-token-pool: (var-get platform-token-pool)
    }
)

;; Get daily stats
(define-read-only (get-daily-stats (user principal) (date uint))
    (map-get? daily-activity-stats {user: user, date: date})
)

;; Check if user is registered
(define-read-only (is-user-registered (user principal))
    (is-some (map-get? user-profiles user))
)

;; Get challenge participation
(define-read-only (get-challenge-participation (challenge-id uint) (user principal))
    (map-get? challenge-participants {challenge-id: challenge-id, user: user})
)

;; Calculate potential reward
(define-read-only (calculate-reward (activity-type uint) (weight-kg uint))
    (let
        (
            (base-reward (/ (* weight-kg BASE-REWARD-RATE) u1000))
            (multiplier (get-activity-multiplier activity-type))
        )
        (/ (* base-reward multiplier) u10000)
    )
)
