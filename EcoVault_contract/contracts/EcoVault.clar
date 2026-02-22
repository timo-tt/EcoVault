;; title: EcoVault
;; version: 1.0.0
;; summary: Conservation funding governance with oracle-fed impact metrics
;; description:
;;   EcoVault is a participatory conservation funding DAO on the Stacks blockchain.
;;   Community members deposit STX to earn proportional voting power, then collectively
;;   govern the allocation of green initiative grants via on-chain proposals and voting.
;;   A trusted oracle feeds real-world environmental impact metrics (CO2 offset, trees
;;   planted, etc.) back on-chain for transparent accountability.  A separately funded
;;   rewards pool lets participants earn yield proportional to their contributions.

;; ============================================================
;; Constants
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)
(define-constant SELF (as-contract tx-sender))

;; --- Error codes ---
(define-constant ERR-NOT-AUTHORIZED        (err u100))
(define-constant ERR-INVALID-AMOUNT        (err u101))
(define-constant ERR-PROPOSAL-NOT-FOUND    (err u102))
(define-constant ERR-ALREADY-VOTED         (err u103))
(define-constant ERR-VOTING-CLOSED         (err u104))
(define-constant ERR-VOTING-ACTIVE         (err u105))
(define-constant ERR-PROPOSAL-EXECUTED     (err u106))
(define-constant ERR-QUORUM-NOT-MET        (err u107))
(define-constant ERR-INSUFFICIENT-BALANCE  (err u108))
(define-constant ERR-NOT-ORACLE            (err u109))
(define-constant ERR-INVALID-PROPOSAL      (err u110))
(define-constant ERR-LOCK-PERIOD-ACTIVE    (err u111))
(define-constant ERR-NOT-PARTICIPANT       (err u112))
(define-constant ERR-PROPOSAL-REJECTED     (err u113))
(define-constant ERR-NO-REWARDS            (err u114))
(define-constant ERR-INVALID-SCORE         (err u115))

;; --- Governance parameters ---
;; Stacks produces ~1 block / 10 min  =>  144 blocks / day
(define-constant VOTING-PERIOD    u1440)   ;; ~10 days of voting
(define-constant LOCK-PERIOD      u2016)   ;; ~14 day withdrawal lock
(define-constant MIN-DEPOSIT      u1000000) ;; 1 STX minimum deposit (in microSTX)
(define-constant QUORUM-THRESHOLD u30)     ;; 30 % of total voting power must participate
(define-constant APPROVAL-THRESHOLD u51)   ;; 51 % of cast votes must be "yes"

;; Proposal status codes returned by get-proposal-status
;; u0 = cancelled | u1 = executed | u2 = active | u3 = approved (pending exec) | u4 = rejected

;; ============================================================
;; Data Variables
;; ============================================================

(define-data-var proposal-counter    uint u0)
(define-data-var oracle-address      principal CONTRACT-OWNER)
(define-data-var total-contributions uint u0)
(define-data-var total-allocated     uint u0)
(define-data-var rewards-pool        uint u0)   ;; cumulative STX added by owner for rewards

;; ============================================================
;; Data Maps
;; ============================================================

;; Green initiative grant proposals
(define-map proposals
  { proposal-id: uint }
  {
    proposer:         principal,
    title:            (string-utf8 100),
    description:      (string-utf8 500),
    beneficiary:      principal,
    requested-amount: uint,
    yes-votes:        uint,
    no-votes:         uint,
    start-block:      uint,
    end-block:        uint,
    executed:         bool,
    approved:         bool,
    cancelled:        bool,
    initiative-type:  (string-utf8 50)   ;; e.g. "reforestation" | "ocean-cleanup" | "wildlife"
  }
)

;; One vote record per (proposal, voter) pair
(define-map votes
  { proposal-id: uint, voter: principal }
  { vote-for: bool, voting-power: uint }
)

;; Vault participants (depositors / voters)
(define-map participants
  { participant: principal }
  {
    contribution:        uint,   ;; total microSTX deposited
    voting-power:        uint,   ;; 1 unit per full STX deposited
    first-deposit-block: uint,
    last-deposit-block:  uint,   ;; lock-period countdown restarts on each deposit
    rewards-claimed:     uint    ;; cumulative microSTX claimed from rewards pool
  }
)

;; Oracle-reported environmental impact per executed initiative (keyed by proposal-id)
(define-map impact-metrics
  { proposal-id: uint }
  {
    co2-offset-kg:      uint,
    trees-planted:      uint,
    acres-conserved:    uint,
    beneficiaries-count: uint,
    water-saved-liters: uint,
    impact-score:       uint,   ;; composite 0-100 score supplied by oracle
    last-updated-block: uint,
    verified:           bool
  }
)

;; Disbursement record for each funded proposal
(define-map allocations
  { proposal-id: uint }
  {
    amount:          uint,
    allocated-block: uint,
    disbursed:       bool
  }
)

;; ============================================================
;; Private Helpers
;; ============================================================

;; 1 voting-power unit per full STX (1 000 000 microSTX)
(define-private (calculate-voting-power (amount uint))
  (/ amount u1000000)
)

;; True while a proposal is within its voting window and not yet resolved
(define-private (is-voting-active (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal
      (and
        (>= stacks-block-height (get start-block proposal))
        (<= stacks-block-height (get end-block proposal))
        (not (get executed  proposal))
        (not (get cancelled proposal))
      )
    false
  )
)

;; Retrieve a participant's current voting power (0 if not registered)
(define-private (get-participant-voting-power (participant principal))
  (match (map-get? participants { participant: participant })
    p (get voting-power p)
    u0
  )
)

;; Aggregate voting power derived from all contributions
(define-private (get-total-voting-power)
  (calculate-voting-power (var-get total-contributions))
)

;; Returns true when enough votes were cast to satisfy the quorum threshold
(define-private (check-quorum (yes-votes uint) (no-votes uint))
  (let (
    (total-power   (get-total-voting-power))
    (votes-cast    (+ yes-votes no-votes))
    (quorum-needed (/ (* total-power QUORUM-THRESHOLD) u100))
  )
    (>= votes-cast quorum-needed)
  )
)

;; Returns true when the yes-vote fraction exceeds the approval threshold
(define-private (check-approval (yes-votes uint) (no-votes uint))
  (let ((total-votes (+ yes-votes no-votes)))
    (if (is-eq total-votes u0)
      false
      (>= (* yes-votes u100) (* total-votes APPROVAL-THRESHOLD))
    )
  )
)

;; ============================================================
;; Public Functions - Vault Management
;; ============================================================

;; Deposit STX into the vault and receive proportional voting power.
;; The lock period (LOCK-PERIOD blocks) restarts with every deposit.
(define-public (deposit (amount uint))
  (let (
    (sender    tx-sender)
    (new-power (calculate-voting-power amount))
    (existing  (default-to
                  { contribution: u0, voting-power: u0,
                    first-deposit-block: stacks-block-height,
                    last-deposit-block:  stacks-block-height,
                    rewards-claimed:     u0 }
                  (map-get? participants { participant: sender })))
    (is-first  (is-eq (get contribution existing) u0))
  )
    (asserts! (>= amount MIN-DEPOSIT) ERR-INVALID-AMOUNT)
    (try! (stx-transfer? amount sender SELF))
    (map-set participants { participant: sender }
      {
        contribution:        (+ (get contribution existing) amount),
        voting-power:        (+ (get voting-power existing) new-power),
        first-deposit-block: (if is-first stacks-block-height (get first-deposit-block existing)),
        last-deposit-block:  stacks-block-height,
        rewards-claimed:     (get rewards-claimed existing)
      }
    )
    (var-set total-contributions (+ (var-get total-contributions) amount))
    (ok new-power)
  )
)

;; Withdraw a portion (or all) of the caller's contribution.
;; Only permitted after LOCK-PERIOD blocks have elapsed since the last deposit.
;; Withdrawing reduces voting power proportionally.
(define-public (withdraw (amount uint))
  (let (
    (sender      tx-sender)
    (participant (unwrap! (map-get? participants { participant: sender }) ERR-NOT-PARTICIPANT))
  )
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (asserts! (>= (get contribution participant) amount) ERR-INSUFFICIENT-BALANCE)
    (asserts!
      (>= stacks-block-height (+ (get last-deposit-block participant) LOCK-PERIOD))
      ERR-LOCK-PERIOD-ACTIVE)
    (let (
      (withdrawn-power (calculate-voting-power amount))
      (new-power       (if (>= (get voting-power participant) withdrawn-power)
                          (- (get voting-power participant) withdrawn-power)
                          u0))
    )
      (try! (as-contract (stx-transfer? amount tx-sender sender)))
      (map-set participants { participant: sender }
        (merge participant
          { contribution: (- (get contribution participant) amount),
            voting-power:  new-power }
        )
      )
      (var-set total-contributions (- (var-get total-contributions) amount))
      (ok true)
    )
  )
)

;; ============================================================
;; Public Functions - Governance
;; ============================================================

;; Any registered participant may submit a green initiative grant proposal.
;; The requested-amount must not exceed the vault's current STX balance.
(define-public (submit-proposal
    (title            (string-utf8 100))
    (description      (string-utf8 500))
    (beneficiary      principal)
    (requested-amount uint)
    (initiative-type  (string-utf8 50)))
  (let (
    (new-id (+ (var-get proposal-counter) u1))
  )
    (asserts! (is-some (map-get? participants { participant: tx-sender })) ERR-NOT-PARTICIPANT)
    (asserts! (> requested-amount u0) ERR-INVALID-AMOUNT)
    (asserts! (<= requested-amount (stx-get-balance SELF)) ERR-INSUFFICIENT-BALANCE)
    (var-set proposal-counter new-id)
    (map-set proposals { proposal-id: new-id }
      {
        proposer:         tx-sender,
        title:            title,
        description:      description,
        beneficiary:      beneficiary,
        requested-amount: requested-amount,
        yes-votes:        u0,
        no-votes:         u0,
        start-block:      stacks-block-height,
        end-block:        (+ stacks-block-height VOTING-PERIOD),
        executed:         false,
        approved:         false,
        cancelled:        false,
        initiative-type:  initiative-type
      }
    )
    (ok new-id)
  )
)

;; Cast a vote on an active proposal.
;; Voting power is snapshotted from the participant's current balance.
;; Each address may only vote once per proposal.
(define-public (vote (proposal-id uint) (vote-for bool))
  (let (
    (proposal    (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
    (voter-power (get-participant-voting-power tx-sender))
  )
    (asserts! (is-voting-active proposal-id) ERR-VOTING-CLOSED)
    (asserts! (> voter-power u0) ERR-NOT-PARTICIPANT)
    (asserts!
      (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender }))
      ERR-ALREADY-VOTED)
    (map-set votes
      { proposal-id: proposal-id, voter: tx-sender }
      { vote-for: vote-for, voting-power: voter-power }
    )
    (if vote-for
      (map-set proposals { proposal-id: proposal-id }
        (merge proposal { yes-votes: (+ (get yes-votes proposal) voter-power) }))
      (map-set proposals { proposal-id: proposal-id }
        (merge proposal { no-votes: (+ (get no-votes proposal) voter-power) }))
    )
    (ok true)
  )
)

;; Execute an approved proposal: disburse the requested amount to the beneficiary.
;; Callable by anyone once the voting window has closed and the proposal has passed.
(define-public (execute-proposal (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
  )
    (asserts! (not (get executed  proposal)) ERR-PROPOSAL-EXECUTED)
    (asserts! (not (get cancelled proposal)) ERR-INVALID-PROPOSAL)
    (asserts! (> stacks-block-height (get end-block proposal)) ERR-VOTING-ACTIVE)
    (asserts! (check-quorum   (get yes-votes proposal) (get no-votes proposal)) ERR-QUORUM-NOT-MET)
    (asserts! (check-approval (get yes-votes proposal) (get no-votes proposal)) ERR-PROPOSAL-REJECTED)
    (asserts! (<= (get requested-amount proposal) (stx-get-balance SELF)) ERR-INSUFFICIENT-BALANCE)
    (let ((beneficiary (get beneficiary proposal)))
      (try! (as-contract (stx-transfer? (get requested-amount proposal) tx-sender beneficiary)))
      (map-set proposals { proposal-id: proposal-id }
        (merge proposal { executed: true, approved: true }))
      (map-set allocations { proposal-id: proposal-id }
        {
          amount:          (get requested-amount proposal),
          allocated-block: stacks-block-height,
          disbursed:       true
        }
      )
      (var-set total-allocated (+ (var-get total-allocated) (get requested-amount proposal)))
      (ok true)
    )
  )
)

;; Cancel a proposal before it has been executed.
;; Only the original proposer or the contract owner may cancel.
(define-public (cancel-proposal (proposal-id uint))
  (let (
    (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR-PROPOSAL-NOT-FOUND))
  )
    (asserts!
      (or (is-eq tx-sender (get proposer proposal))
          (is-eq tx-sender CONTRACT-OWNER))
      ERR-NOT-AUTHORIZED)
    (asserts! (not (get executed  proposal)) ERR-PROPOSAL-EXECUTED)
    (asserts! (not (get cancelled proposal)) ERR-INVALID-PROPOSAL)
    (map-set proposals { proposal-id: proposal-id }
      (merge proposal { cancelled: true }))
    (ok true)
  )
)

;; ============================================================
;; Public Functions - Oracle
;; ============================================================

;; The designated oracle address publishes real-world environmental impact data
;; for a funded initiative.  impact-score must be in the range [0, 100].
(define-public (update-impact-metrics
    (proposal-id        uint)
    (co2-offset-kg      uint)
    (trees-planted      uint)
    (acres-conserved    uint)
    (beneficiaries-count uint)
    (water-saved-liters uint)
    (impact-score       uint)
    (verified           bool))
  (begin
    (asserts! (is-eq tx-sender (var-get oracle-address)) ERR-NOT-ORACLE)
    (asserts! (is-some (map-get? proposals { proposal-id: proposal-id })) ERR-PROPOSAL-NOT-FOUND)
    (asserts! (<= impact-score u100) ERR-INVALID-SCORE)
    (map-set impact-metrics { proposal-id: proposal-id }
      {
        co2-offset-kg:       co2-offset-kg,
        trees-planted:       trees-planted,
        acres-conserved:     acres-conserved,
        beneficiaries-count: beneficiaries-count,
        water-saved-liters:  water-saved-liters,
        impact-score:        impact-score,
        last-updated-block:  stacks-block-height,
        verified:            verified
      }
    )
    (ok true)
  )
)

;; ============================================================
;; Public Functions - Rewards
;; ============================================================

;; Owner deposits STX into the rewards pool to be claimed by participants
;; in proportion to their vault contributions.
(define-public (fund-rewards-pool (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (try! (stx-transfer? amount tx-sender SELF))
    (var-set rewards-pool (+ (var-get rewards-pool) amount))
    (ok true)
  )
)

;; Participants claim their unclaimed share of the rewards pool.
;; Entitlement = (personal contribution / total contributions) * rewards-pool
;; Already-claimed amounts are tracked per participant.
(define-public (claim-rewards)
  (let (
    (sender      tx-sender)
    (participant (unwrap! (map-get? participants { participant: sender }) ERR-NOT-PARTICIPANT))
    (pool        (var-get rewards-pool))
    (total       (var-get total-contributions))
  )
    (asserts! (> pool  u0) ERR-NO-REWARDS)
    (asserts! (> total u0) ERR-INSUFFICIENT-BALANCE)
    (asserts! (> (get contribution participant) u0) ERR-NOT-PARTICIPANT)
    (let (
      (total-entitlement (/ (* (get contribution participant) pool) total))
      (already-claimed   (get rewards-claimed participant))
      (unclaimed         (if (> total-entitlement already-claimed)
                            (- total-entitlement already-claimed)
                            u0))
    )
      (asserts! (> unclaimed u0) ERR-NO-REWARDS)
      (asserts! (<= unclaimed (stx-get-balance SELF)) ERR-INSUFFICIENT-BALANCE)
      (try! (as-contract (stx-transfer? unclaimed tx-sender sender)))
      (map-set participants { participant: sender }
        (merge participant
          { rewards-claimed: (+ already-claimed unclaimed) }
        )
      )
      (ok unclaimed)
    )
  )
)

;; ============================================================
;; Public Functions - Admin
;; ============================================================

;; Replace the oracle address (contract owner only).
(define-public (set-oracle (new-oracle principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (var-set oracle-address new-oracle)
    (ok true)
  )
)

;; ============================================================
;; Read-Only Functions
;; ============================================================

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (get-participant (participant principal))
  (map-get? participants { participant: participant })
)

(define-read-only (get-impact-metrics (proposal-id uint))
  (map-get? impact-metrics { proposal-id: proposal-id })
)

(define-read-only (get-allocation (proposal-id uint))
  (map-get? allocations { proposal-id: proposal-id })
)

;; Current STX balance held by the vault contract
(define-read-only (get-vault-balance)
  (stx-get-balance SELF)
)

(define-read-only (get-oracle)
  (var-get oracle-address)
)

(define-read-only (get-proposal-count)
  (var-get proposal-counter)
)

(define-read-only (get-total-contributions)
  (var-get total-contributions)
)

(define-read-only (get-total-allocated)
  (var-get total-allocated)
)

(define-read-only (get-rewards-pool)
  (var-get rewards-pool)
)

;; Returns true if the given address has already voted on a proposal
(define-read-only (has-voted (proposal-id uint) (voter principal))
  (is-some (map-get? votes { proposal-id: proposal-id, voter: voter }))
)

;; Returns true while a proposal's voting window is open
(define-read-only (is-proposal-active (proposal-id uint))
  (is-voting-active proposal-id)
)

;; Returns a numeric status code for a proposal:
;;   u0 = cancelled
;;   u1 = executed / funded
;;   u2 = active (voting open)
;;   u3 = approved, pending execution
;;   u4 = rejected (quorum or threshold not met)
(define-read-only (get-proposal-status (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    proposal
      (ok (if (get cancelled proposal)
            u0
            (if (get executed proposal)
              u1
              (if (<= stacks-block-height (get end-block proposal))
                u2
                (if (and
                      (check-quorum   (get yes-votes proposal) (get no-votes proposal))
                      (check-approval (get yes-votes proposal) (get no-votes proposal)))
                  u3
                  u4
                )
              )
            )
          ))
    ERR-PROPOSAL-NOT-FOUND
  )
)

;; Computes the unclaimed rewards available to a given participant.
(define-read-only (get-participant-reward-entitlement (participant principal))
  (let (
    (pool  (var-get rewards-pool))
    (total (var-get total-contributions))
  )
    (match (map-get? participants { participant: participant })
      p
        (if (> total u0)
          (let (
            (entitlement    (/ (* (get contribution p) pool) total))
            (already-claimed (get rewards-claimed p))
            (unclaimed      (if (> entitlement already-claimed)
                                (- entitlement already-claimed)
                                u0))
          )
            (ok unclaimed)
          )
          (ok u0)
        )
      ERR-NOT-PARTICIPANT
    )
  )
)
