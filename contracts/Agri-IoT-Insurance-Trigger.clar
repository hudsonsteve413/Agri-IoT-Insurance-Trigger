(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_POLICY_NOT_FOUND (err u101))
(define-constant ERR_INSUFFICIENT_FUNDS (err u102))
(define-constant ERR_POLICY_EXPIRED (err u103))
(define-constant ERR_POLICY_ALREADY_CLAIMED (err u104))
(define-constant ERR_INVALID_ORACLE (err u105))
(define-constant ERR_THRESHOLD_NOT_MET (err u106))
(define-constant ERR_POLICY_ACTIVE (err u107))
(define-constant ERR_INSUFFICIENT_APPROVALS (err u108))
(define-constant ERR_VALIDATOR_NOT_FOUND (err u109))
(define-constant ERR_ALREADY_APPROVED (err u110))
(define-constant MULTISIG_THRESHOLD u1000000)

(define-constant ERR_NO_STAKE (err u111))
(define-constant ERR_INSUFFICIENT_STAKE (err u112))
(define-constant ERR_REWARDS_NOT_READY (err u113))
(define-constant MIN_STAKE_AMOUNT u50000)
(define-constant REWARD_RATE_PER_BLOCK u10)


(define-constant ERR_POLICY_NOT_EXPIRED (err u114))
(define-constant ERR_RENEWAL_WINDOW_CLOSED (err u115))
(define-constant RENEWAL_WINDOW_BLOCKS u144)

(define-data-var validator-counter uint u0)

(define-data-var policy-counter uint u0)
(define-data-var oracle-counter uint u0)

(define-map policies
  { policy-id: uint }
  {
    farmer: principal,
    premium-paid: uint,
    coverage-amount: uint,
    start-block: uint,
    end-block: uint,
    rainfall-threshold: uint,
    yield-threshold: uint,
    claimed: bool,
    active: bool
  }
)

(define-map oracles
  { oracle-id: uint }
  {
    oracle-address: principal,
    active: bool,
    data-type: (string-ascii 20)
  }
)

(define-map iot-data
  { oracle-id: uint, data-block: uint }
  {
    rainfall: uint,
    yield: uint,
    temperature: uint,
    timestamp: uint
  }
)

(define-map farmer-policies
  { farmer: principal }
  { policy-ids: (list 50 uint) }
)

(define-public (register-oracle (oracle-address principal) (data-type (string-ascii 20)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (let ((oracle-id (+ (var-get oracle-counter) u1)))
      (var-set oracle-counter oracle-id)
      (map-set oracles
        { oracle-id: oracle-id }
        {
          oracle-address: oracle-address,
          active: true,
          data-type: data-type
        }
      )
      (ok oracle-id)
    )
  )
)

(define-public (deactivate-oracle (oracle-id uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (match (map-get? oracles { oracle-id: oracle-id })
      oracle-data (begin
        (map-set oracles
          { oracle-id: oracle-id }
          (merge oracle-data { active: false })
        )
        (ok true)
      )
      ERR_INVALID_ORACLE
    )
  )
)

(define-public (submit-iot-data (oracle-id uint) (rainfall uint) (yield uint) (temperature uint))
  (begin
    (match (map-get? oracles { oracle-id: oracle-id })
      oracle-data (begin
        (asserts! (get active oracle-data) ERR_INVALID_ORACLE)
        (asserts! (is-eq tx-sender (get oracle-address oracle-data)) ERR_UNAUTHORIZED)
        (map-set iot-data
          { oracle-id: oracle-id, data-block: stacks-block-height }
          {
            rainfall: rainfall,
            yield: yield,
            temperature: temperature,
            timestamp: (unwrap-panic (get-stacks-block-info? time stacks-block-height))
          }
        )
        (ok true)
      )
      ERR_INVALID_ORACLE
    )
  )
)

(define-public (create-policy (coverage-amount uint) (duration-blocks uint) (rainfall-threshold uint) (yield-threshold uint))
  (let (
    (policy-id (+ (var-get policy-counter) u1))
    (premium (/ coverage-amount u10))
  )
    (asserts! (>= (stx-get-balance tx-sender) premium) ERR_INSUFFICIENT_FUNDS)
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    (var-set policy-counter policy-id)
    (map-set policies
      { policy-id: policy-id }
      {
        farmer: tx-sender,
        premium-paid: premium,
        coverage-amount: coverage-amount,
        start-block: stacks-block-height,
        end-block: (+ stacks-block-height duration-blocks),
        rainfall-threshold: rainfall-threshold,
        yield-threshold: yield-threshold,
        claimed: false,
        active: true
      }
    )
    (let ((current-policies (default-to { policy-ids: (list) } (map-get? farmer-policies { farmer: tx-sender }))))
      (map-set farmer-policies
        { farmer: tx-sender }
        { policy-ids: (unwrap-panic (as-max-len? (append (get policy-ids current-policies) policy-id) u50)) }
      )
    )
    (ok policy-id)
  )
)

(define-public (claim-insurance (policy-id uint) (oracle-id uint) (data-block uint))
  (match (map-get? policies { policy-id: policy-id })
    policy-data (begin
      (asserts! (is-eq tx-sender (get farmer policy-data)) ERR_UNAUTHORIZED)
      (asserts! (get active policy-data) ERR_POLICY_NOT_FOUND)
      (asserts! (not (get claimed policy-data)) ERR_POLICY_ALREADY_CLAIMED)
      (asserts! (<= stacks-block-height (get end-block policy-data)) ERR_POLICY_EXPIRED)
      (match (map-get? iot-data { oracle-id: oracle-id, data-block: data-block })
        iot-reading (begin
          (let (
            (rainfall-triggered (< (get rainfall iot-reading) (get rainfall-threshold policy-data)))
            (yield-triggered (< (get yield iot-reading) (get yield-threshold policy-data)))
          )
            (asserts! (or rainfall-triggered yield-triggered) ERR_THRESHOLD_NOT_MET)
            (map-set policies
              { policy-id: policy-id }
              (merge policy-data { claimed: true, active: false })
            )
            (try! (as-contract (stx-transfer? (get coverage-amount policy-data) tx-sender (get farmer policy-data))))
            (ok (get coverage-amount policy-data))
          )
        )
        ERR_INVALID_ORACLE
      )
    )
    ERR_POLICY_NOT_FOUND
  )
)

(define-public (cancel-policy (policy-id uint))
  (match (map-get? policies { policy-id: policy-id })
    policy-data (begin
      (asserts! (is-eq tx-sender (get farmer policy-data)) ERR_UNAUTHORIZED)
      (asserts! (get active policy-data) ERR_POLICY_NOT_FOUND)
      (asserts! (not (get claimed policy-data)) ERR_POLICY_ALREADY_CLAIMED)
      (map-set policies
        { policy-id: policy-id }
        (merge policy-data { active: false })
      )
      (let ((refund-amount (/ (get premium-paid policy-data) u2)))
        (try! (as-contract (stx-transfer? refund-amount tx-sender (get farmer policy-data))))
        (ok refund-amount)
      )
    )
    ERR_POLICY_NOT_FOUND
  )
)

(define-read-only (get-policy (policy-id uint))
  (map-get? policies { policy-id: policy-id })
)

(define-read-only (get-oracle (oracle-id uint))
  (map-get? oracles { oracle-id: oracle-id })
)

(define-read-only (get-iot-data (oracle-id uint) (data-block uint))
  (map-get? iot-data { oracle-id: oracle-id, data-block: data-block })
)

(define-read-only (get-farmer-policies (farmer principal))
  (map-get? farmer-policies { farmer: farmer })
)

(define-read-only (get-policy-count)
  (var-get policy-counter)
)

(define-read-only (get-oracle-count)
  (var-get oracle-counter)
)

(define-read-only (check-claim-eligibility (policy-id uint) (oracle-id uint) (data-block uint))
  (match (map-get? policies { policy-id: policy-id })
    policy-data (begin
      (match (map-get? iot-data { oracle-id: oracle-id, data-block: data-block })
        iot-reading (begin
          (let (
            (rainfall-triggered (< (get rainfall iot-reading) (get rainfall-threshold policy-data)))
            (yield-triggered (< (get yield iot-reading) (get yield-threshold policy-data)))
          )
            (ok {
              eligible: (or rainfall-triggered yield-triggered),
              rainfall-triggered: rainfall-triggered,
              yield-triggered: yield-triggered,
              current-rainfall: (get rainfall iot-reading),
              current-yield: (get yield iot-reading)
            })
          )
        )
        ERR_INVALID_ORACLE
      )
    )
    ERR_POLICY_NOT_FOUND
  )
)

(define-public (fund-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (stx-transfer? u1000000 tx-sender (as-contract tx-sender))
  )
)

(define-read-only (get-contract-balance)
  (stx-get-balance (as-contract tx-sender))
)

(define-read-only (get-current-block)
  stacks-block-height
)

(define-public (emergency-withdraw)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (let ((balance (stx-get-balance (as-contract tx-sender))))
      (try! (as-contract (stx-transfer? balance tx-sender CONTRACT_OWNER)))
      (ok balance)
    )
  )
)

(define-read-only (get-latest-iot-data (oracle-id uint))
  (let ((current-block stacks-block-height))
    (map-get? iot-data { oracle-id: oracle-id, data-block: current-block })
  )
)

(define-public (batch-submit-data (oracle-id uint) (data-entries (list 10 { rainfall: uint, yield: uint, temperature: uint })))
  (begin
    (match (map-get? oracles { oracle-id: oracle-id })
      oracle-data (begin
        (asserts! (get active oracle-data) ERR_INVALID_ORACLE)
        (asserts! (is-eq tx-sender (get oracle-address oracle-data)) ERR_UNAUTHORIZED)
        (fold process-data-entry data-entries { oracle-id: oracle-id, block-offset: u0 })
        (ok true)
      )
      ERR_INVALID_ORACLE
    )
  )
)

(define-private (process-data-entry (entry { rainfall: uint, yield: uint, temperature: uint }) (context { oracle-id: uint, block-offset: uint }))
  (let (
    (target-block (+ stacks-block-height (get block-offset context)))
    (oracle-id (get oracle-id context))
  )
    (map-set iot-data
      { oracle-id: oracle-id, data-block: target-block }
      {
        rainfall: (get rainfall entry),
        yield: (get yield entry),
        temperature: (get temperature entry),
        timestamp: (unwrap-panic (get-stacks-block-info? time target-block))
      }
    )
    { oracle-id: oracle-id, block-offset: (+ (get block-offset context) u1) }
  )
)


(define-map validators
  { validator-id: uint }
  { validator-address: principal, active: bool, name: (string-ascii 30) }
)

(define-map policy-approvals
  { policy-id: uint }
  { required-approvals: uint, current-approvals: uint, approved-validators: (list 10 uint) }
)

(define-map validator-approvals
  { policy-id: uint, validator-id: uint }
  { approved: bool, approval-block: uint }
)

(define-public (add-validator (validator-address principal) (name (string-ascii 30)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (let ((validator-id (+ (var-get validator-counter) u1)))
      (var-set validator-counter validator-id)
      (map-set validators
        { validator-id: validator-id }
        { validator-address: validator-address, active: true, name: name }
      )
      (ok validator-id)
    )
  )
)

(define-public (approve-high-value-claim (policy-id uint) (validator-id uint))
  (begin
    (match (map-get? validators { validator-id: validator-id })
      validator-data (begin
        (asserts! (get active validator-data) ERR_VALIDATOR_NOT_FOUND)
        (asserts! (is-eq tx-sender (get validator-address validator-data)) ERR_UNAUTHORIZED)
        (match (map-get? policies { policy-id: policy-id })
          policy-data (begin
            (asserts! (>= (get coverage-amount policy-data) MULTISIG_THRESHOLD) ERR_THRESHOLD_NOT_MET)
            (asserts! (not (get approved (default-to { approved: false, approval-block: u0 } 
              (map-get? validator-approvals { policy-id: policy-id, validator-id: validator-id })))) ERR_ALREADY_APPROVED)
            (map-set validator-approvals
              { policy-id: policy-id, validator-id: validator-id }
              { approved: true, approval-block: stacks-block-height }
            )
            (let ((current-approval-data (default-to { required-approvals: u2, current-approvals: u0, approved-validators: (list) }
                    (map-get? policy-approvals { policy-id: policy-id }))))
              (map-set policy-approvals
                { policy-id: policy-id }
                { 
                  required-approvals: (get required-approvals current-approval-data),
                  current-approvals: (+ (get current-approvals current-approval-data) u1),
                  approved-validators: (unwrap-panic (as-max-len? (append (get approved-validators current-approval-data) validator-id) u10))
                }
              )
            )
            (ok true)
          )
          ERR_POLICY_NOT_FOUND
        )
      )
      ERR_VALIDATOR_NOT_FOUND
    )
  )
)

(define-read-only (check-multisig-approval (policy-id uint))
  (match (map-get? policy-approvals { policy-id: policy-id })
    approval-data (ok (>= (get current-approvals approval-data) (get required-approvals approval-data)))
    (ok false)
  )
)

(define-read-only (get-approval-status (policy-id uint))
  (map-get? policy-approvals { policy-id: policy-id })
)

(define-map farmer-reputation
  { farmer: principal }
  { 
    total-policies: uint,
    total-claims: uint,
    total-premiums: uint,
    successful-claims: uint,
    reputation-score: uint
  }
)

(define-map oracle-reputation
  { oracle-id: uint }
  {
    data-submissions: uint,
    disputed-submissions: uint,
    accuracy-score: uint,
    last-submission: uint
  }
)

(define-map policy-analytics
  { policy-id: uint }
  {
    risk-score: uint,
    actual-outcome: (optional bool),
    claim-timestamp: (optional uint),
    performance-rating: uint
  }
)

(define-public (update-farmer-reputation (farmer principal) (policy-claimed bool) (premium-amount uint))
  (let (
    (current-rep (default-to 
      { total-policies: u0, total-claims: u0, total-premiums: u0, successful-claims: u0, reputation-score: u1000 }
      (map-get? farmer-reputation { farmer: farmer })
    ))
  )
    (map-set farmer-reputation
      { farmer: farmer }
      {
        total-policies: (+ (get total-policies current-rep) u1),
        total-claims: (+ (get total-claims current-rep) (if policy-claimed u1 u0)),
        total-premiums: (+ (get total-premiums current-rep) premium-amount),
        successful-claims: (+ (get successful-claims current-rep) (if policy-claimed u1 u0)),
        reputation-score: (calculate-farmer-score 
          (+ (get total-policies current-rep) u1)
          (+ (get total-claims current-rep) (if policy-claimed u1 u0))
        )
      }
    )
    (ok true)
  )
)

(define-public (update-oracle-reputation (oracle-id uint))
  (let (
    (current-rep (default-to 
      { data-submissions: u0, disputed-submissions: u0, accuracy-score: u1000, last-submission: u0 }
      (map-get? oracle-reputation { oracle-id: oracle-id })
    ))
  )
    (map-set oracle-reputation
      { oracle-id: oracle-id }
      {
        data-submissions: (+ (get data-submissions current-rep) u1),
        disputed-submissions: (get disputed-submissions current-rep),
        accuracy-score: (get accuracy-score current-rep),
        last-submission: stacks-block-height
      }
    )
    (ok true)
  )
)

(define-private (calculate-farmer-score (total-policies uint) (total-claims uint))
  (if (is-eq total-policies u0)
    u1000
    (let ((claim-rate (/ (* total-claims u1000) total-policies)))
      (if (< claim-rate u200) u1200
        (if (< claim-rate u400) u1000
          (if (< claim-rate u600) u800 u600)
        )
      )
    )
  )
)

(define-read-only (get-farmer-reputation (farmer principal))
  (map-get? farmer-reputation { farmer: farmer })
)

(define-read-only (get-oracle-reputation (oracle-id uint))
  (map-get? oracle-reputation { oracle-id: oracle-id })
)

(define-read-only (calculate-dynamic-premium (coverage-amount uint) (farmer principal))
  (let (
    (base-premium (/ coverage-amount u10))
    (farmer-rep (get reputation-score 
      (default-to { total-policies: u0, total-claims: u0, total-premiums: u0, successful-claims: u0, reputation-score: u1000 }
        (map-get? farmer-reputation { farmer: farmer })
      )
    ))
  )
    (/ (* base-premium farmer-rep) u1000)
  )
)

(define-map policy-stakes
  { policy-id: uint }
  {
    staked-amount: uint,
    stake-block: uint,
    farmer: principal,
    last-reward-claim: uint
  }
)

(define-public (stake-policy (policy-id uint) (stake-amount uint))
  (begin
    (asserts! (>= stake-amount MIN_STAKE_AMOUNT) ERR_INSUFFICIENT_FUNDS)
    (match (map-get? policies { policy-id: policy-id })
      policy-data (begin
        (asserts! (is-eq tx-sender (get farmer policy-data)) ERR_UNAUTHORIZED)
        (asserts! (get active policy-data) ERR_POLICY_NOT_FOUND)
        (asserts! (>= (stx-get-balance tx-sender) stake-amount) ERR_INSUFFICIENT_FUNDS)
        (try! (stx-transfer? stake-amount tx-sender (as-contract tx-sender)))
        (map-set policy-stakes
          { policy-id: policy-id }
          {
            staked-amount: stake-amount,
            stake-block: stacks-block-height,
            farmer: tx-sender,
            last-reward-claim: stacks-block-height
          }
        )
        (ok stake-amount)
      )
      ERR_POLICY_NOT_FOUND
    )
  )
)

(define-public (unstake-policy (policy-id uint))
  (match (map-get? policy-stakes { policy-id: policy-id })
    stake-data (begin
      (asserts! (is-eq tx-sender (get farmer stake-data)) ERR_UNAUTHORIZED)
      (let ((staked-amount (get staked-amount stake-data)))
        (map-delete policy-stakes { policy-id: policy-id })
        (try! (as-contract (stx-transfer? staked-amount tx-sender (get farmer stake-data))))
        (ok staked-amount)
      )
    )
    ERR_NO_STAKE
  )
)

(define-public (claim-stake-rewards (policy-id uint))
  (match (map-get? policy-stakes { policy-id: policy-id })
    stake-data (begin
      (asserts! (is-eq tx-sender (get farmer stake-data)) ERR_UNAUTHORIZED)
      (let ((rewards (unwrap-panic (calculate-stake-rewards policy-id))))
        (asserts! (> rewards u0) ERR_REWARDS_NOT_READY)
        (map-set policy-stakes
          { policy-id: policy-id }
          (merge stake-data { last-reward-claim: stacks-block-height })
        )
        (try! (as-contract (stx-transfer? rewards tx-sender (get farmer stake-data))))
        (ok rewards)
      )
    )
    ERR_NO_STAKE
  )
)

(define-read-only (calculate-stake-rewards (policy-id uint))
  (match (map-get? policy-stakes { policy-id: policy-id })
    stake-data (let (
      (blocks-staked (- stacks-block-height (get last-reward-claim stake-data)))
      (staked-amount (get staked-amount stake-data))
    )
      (ok (/ (* staked-amount blocks-staked REWARD_RATE_PER_BLOCK) u1000000))
    )
    ERR_NO_STAKE
  )
)

(define-read-only (get-policy-stake (policy-id uint))
  (map-get? policy-stakes { policy-id: policy-id })
)

(define-read-only (get-total-staked-amount (policy-id uint))
  (match (map-get? policy-stakes { policy-id: policy-id })
    stake-data (ok (get staked-amount stake-data))
    (ok u0)
  )
)

(define-map policy-renewals
  { policy-id: uint }
  {
    renewed-from: (optional uint),
    renewal-count: uint,
    original-policy: uint,
    last-renewal-block: uint
  }
)

(define-public (renew-policy (policy-id uint) (duration-blocks uint) (new-rainfall-threshold uint) (new-yield-threshold uint))
  (match (map-get? policies { policy-id: policy-id })
    policy-data (begin
      (asserts! (is-eq tx-sender (get farmer policy-data)) ERR_UNAUTHORIZED)
      (asserts! (get active policy-data) ERR_POLICY_NOT_FOUND)
      (asserts! (not (get claimed policy-data)) ERR_POLICY_ALREADY_CLAIMED)
      (let (
        (blocks-until-expiry (if (> (get end-block policy-data) stacks-block-height)
          (- (get end-block policy-data) stacks-block-height)
          u0
        ))
        (renewal-premium (calculate-dynamic-premium (get coverage-amount policy-data) tx-sender))
      )
        (asserts! (<= blocks-until-expiry RENEWAL_WINDOW_BLOCKS) ERR_RENEWAL_WINDOW_CLOSED)
        (asserts! (>= (stx-get-balance tx-sender) renewal-premium) ERR_INSUFFICIENT_FUNDS)
        (try! (stx-transfer? renewal-premium tx-sender (as-contract tx-sender)))
        (let (
          (new-policy-id (+ (var-get policy-counter) u1))
          (current-renewal-data (default-to 
            { renewed-from: none, renewal-count: u0, original-policy: policy-id, last-renewal-block: u0 }
            (map-get? policy-renewals { policy-id: policy-id })
          ))
          (original-root (if (is-eq (get renewal-count current-renewal-data) u0) 
            policy-id 
            (get original-policy current-renewal-data)
          ))
        )
          (var-set policy-counter new-policy-id)
          (map-set policies
            { policy-id: new-policy-id }
            {
              farmer: tx-sender,
              premium-paid: renewal-premium,
              coverage-amount: (get coverage-amount policy-data),
              start-block: (get end-block policy-data),
              end-block: (+ (get end-block policy-data) duration-blocks),
              rainfall-threshold: new-rainfall-threshold,
              yield-threshold: new-yield-threshold,
              claimed: false,
              active: true
            }
          )
          (map-set policy-renewals
            { policy-id: new-policy-id }
            {
              renewed-from: (some policy-id),
              renewal-count: (+ (get renewal-count current-renewal-data) u1),
              original-policy: original-root,
              last-renewal-block: stacks-block-height
            }
          )
          (ok new-policy-id)
        )
      )
    )
    ERR_POLICY_NOT_FOUND
  )
)

(define-read-only (get-renewal-info (policy-id uint))
  (map-get? policy-renewals { policy-id: policy-id })
)

(define-read-only (is-renewable (policy-id uint))
  (match (map-get? policies { policy-id: policy-id })
    policy-data (let (
      (blocks-until-expiry (if (> (get end-block policy-data) stacks-block-height)
        (- (get end-block policy-data) stacks-block-height)
        u0
      ))
    )
      (ok (and 
        (get active policy-data)
        (not (get claimed policy-data))
        (<= blocks-until-expiry RENEWAL_WINDOW_BLOCKS)
      ))
    )
    ERR_POLICY_NOT_FOUND
  )
)


(define-public (claim-partial-insurance (policy-id uint) (oracle-id uint) (data-block uint))
  (match (map-get? policies { policy-id: policy-id })
    policy-data (begin
      (asserts! (is-eq tx-sender (get farmer policy-data)) ERR_UNAUTHORIZED)
      (asserts! (get active policy-data) ERR_POLICY_NOT_FOUND)
      (asserts! (not (get claimed policy-data)) ERR_POLICY_ALREADY_CLAIMED)
      (asserts! (<= stacks-block-height (get end-block policy-data)) ERR_POLICY_EXPIRED)
      (match (map-get? iot-data { oracle-id: oracle-id, data-block: data-block })
        iot-reading (begin
          (let (
            (rainfall-deficit (if (< (get rainfall iot-reading) (get rainfall-threshold policy-data))
              (- (get rainfall-threshold policy-data) (get rainfall iot-reading))
              u0
            ))
            (yield-deficit (if (< (get yield iot-reading) (get yield-threshold policy-data))
              (- (get yield-threshold policy-data) (get yield iot-reading))
              u0
            ))
            (rainfall-severity (if (> (get rainfall-threshold policy-data) u0)
              (/ (* rainfall-deficit u100) (get rainfall-threshold policy-data))
              u0
            ))
            (yield-severity (if (> (get yield-threshold policy-data) u0)
              (/ (* yield-deficit u100) (get yield-threshold policy-data))
              u0
            ))
            (max-severity (if (> rainfall-severity yield-severity) rainfall-severity yield-severity))
            (payout-percentage (if (> max-severity u100) u100 max-severity))
            (payout-amount (/ (* (get coverage-amount policy-data) payout-percentage) u100))
          )
            (asserts! (> payout-amount u0) ERR_THRESHOLD_NOT_MET)
            (map-set policies
              { policy-id: policy-id }
              (merge policy-data { claimed: true, active: false })
            )
            (try! (as-contract (stx-transfer? payout-amount tx-sender (get farmer policy-data))))
            (ok payout-amount)
          )
        )
        ERR_INVALID_ORACLE
      )
    )
    ERR_POLICY_NOT_FOUND
  )
)

(define-read-only (calculate-severity-payout (policy-id uint) (oracle-id uint) (data-block uint))
  (match (map-get? policies { policy-id: policy-id })
    policy-data (begin
      (match (map-get? iot-data { oracle-id: oracle-id, data-block: data-block })
        iot-reading (begin
          (let (
            (rainfall-deficit (if (< (get rainfall iot-reading) (get rainfall-threshold policy-data))
              (- (get rainfall-threshold policy-data) (get rainfall iot-reading))
              u0
            ))
            (yield-deficit (if (< (get yield iot-reading) (get yield-threshold policy-data))
              (- (get yield-threshold policy-data) (get yield iot-reading))
              u0
            ))
            (rainfall-severity (if (> (get rainfall-threshold policy-data) u0)
              (/ (* rainfall-deficit u100) (get rainfall-threshold policy-data))
              u0
            ))
            (yield-severity (if (> (get yield-threshold policy-data) u0)
              (/ (* yield-deficit u100) (get yield-threshold policy-data))
              u0
            ))
            (max-severity (if (> rainfall-severity yield-severity) rainfall-severity yield-severity))
            (payout-percentage (if (> max-severity u100) u100 max-severity))
          )
            (ok {
              rainfall-severity: rainfall-severity,
              yield-severity: yield-severity,
              payout-percentage: payout-percentage,
              estimated-payout: (/ (* (get coverage-amount policy-data) payout-percentage) u100)
            })
          )
        )
        ERR_INVALID_ORACLE
      )
    )
    ERR_POLICY_NOT_FOUND
  )
)