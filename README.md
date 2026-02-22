# EcoVault

Conservation funding governance with oracle-fed impact metrics and participatory green initiative allocation.

EcoVault is a decentralized autonomous organization (DAO) built on the Stacks blockchain that enables communities to collectively fund and govern environmental conservation initiatives. Participants deposit STX to gain voting power, submit and vote on green initiative grant proposals, track real-world environmental impact through an on-chain oracle, and earn proportional rewards from a shared pool.

---

## Table of Contents

- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions Documentation](#contract-functions-documentation)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

---

## Features

**Participatory Vault Deposits**
Community members deposit STX into the vault and receive voting power proportional to their contribution (1 unit of voting power per full STX deposited). A 14-day withdrawal lock period encourages long-term commitment and reduces governance manipulation through flash deposits.

**On-Chain Green Initiative Governance**
Any vault participant can submit a grant proposal specifying a beneficiary address, requested STX amount, and conservation initiative type (e.g., reforestation, ocean cleanup, wildlife protection). Proposals enter a 10-day voting window during which all registered participants may cast a single weighted vote.

**Quorum and Approval Thresholds**
Proposals pass only when at least 30% of total voting power participates and at least 51% of cast votes are in favor. This dual threshold prevents small coalitions from controlling fund allocation and ensures meaningful participation.

**Oracle-Fed Impact Metrics**
A designated oracle address publishes verifiable real-world environmental impact data for funded initiatives directly on-chain. Tracked metrics include CO2 offset (kg), trees planted, acres conserved, beneficiary count, water saved (liters), and a composite impact score (0-100). All data is timestamped by Stacks block height for full auditability.

**Proportional Rewards Distribution**
The contract owner can fund a separate rewards pool. Participants claim their share proportional to their contribution relative to the total vault balance. Already-claimed amounts are tracked to prevent double-claiming without requiring epoch resets.

**Transparent Fund Allocation Tracking**
Every approved disbursement is recorded in an on-chain allocations map with amount, block height, and disbursement status. The contract exposes aggregate totals for contributions and historical allocations.

**Proposal Lifecycle Management**
Proposals progress through a defined lifecycle: active voting, approved (pending execution), executed (funded), rejected, or cancelled. Both the original proposer and the contract owner may cancel a proposal before execution.

---

## Technical Specifications

| Parameter               | Value                                     |
|-------------------------|-------------------------------------------|
| Blockchain              | Stacks                                    |
| Smart Contract Language | Clarity 3                                 |
| Epoch                   | Latest                                    |
| Minimum Deposit         | 1 STX (1,000,000 microSTX)                |
| Voting Period           | 1,440 blocks (~10 days at 1 block/10 min) |
| Withdrawal Lock Period  | 2,016 blocks (~14 days)                   |
| Quorum Threshold        | 30% of total voting power                 |
| Approval Threshold      | 51% of cast votes                         |
| Voting Power Formula    | 1 unit per 1,000,000 microSTX deposited   |
| Impact Score Range      | 0 to 100 (oracle-supplied composite)      |
| Test Framework          | Vitest + Clarinet SDK                     |
| SDK Version             | @hirosystems/clarinet-sdk ^3.6.0          |

**Proposal Status Codes**

| Code | Meaning                               |
|------|---------------------------------------|
| u0   | Cancelled                             |
| u1   | Executed (funds disbursed)            |
| u2   | Active (voting window open)           |
| u3   | Approved, pending execution           |
| u4   | Rejected (quorum or threshold failed) |

**Error Codes**

| Code | Constant                  | Trigger Condition                                        |
|------|---------------------------|----------------------------------------------------------|
| u100 | ERR-NOT-AUTHORIZED        | Caller is not the contract owner or authorized role      |
| u101 | ERR-INVALID-AMOUNT        | Amount is zero or below the minimum deposit              |
| u102 | ERR-PROPOSAL-NOT-FOUND    | Proposal ID does not exist                               |
| u103 | ERR-ALREADY-VOTED         | Caller has already voted on this proposal                |
| u104 | ERR-VOTING-CLOSED         | Voting window has ended or proposal is resolved          |
| u105 | ERR-VOTING-ACTIVE         | Voting window is still open (execution attempted early)  |
| u106 | ERR-PROPOSAL-EXECUTED     | Proposal has already been executed                       |
| u107 | ERR-QUORUM-NOT-MET        | Insufficient total voting participation                  |
| u108 | ERR-INSUFFICIENT-BALANCE  | Vault balance too low or participant balance too low     |
| u109 | ERR-NOT-ORACLE            | Caller is not the designated oracle address              |
| u110 | ERR-INVALID-PROPOSAL      | Proposal is in an invalid state (e.g., already cancelled)|
| u111 | ERR-LOCK-PERIOD-ACTIVE    | Withdrawal attempted before lock period expires          |
| u112 | ERR-NOT-PARTICIPANT       | Caller has no recorded vault deposit                     |
| u113 | ERR-PROPOSAL-REJECTED     | Proposal did not meet approval threshold                 |
| u114 | ERR-NO-REWARDS            | No unclaimed rewards available                           |
| u115 | ERR-INVALID-SCORE         | Oracle impact score exceeds maximum of 100               |

---

## Installation

### Prerequisites

- [Clarinet](https://docs.hiro.so/clarinet/getting-started) v2 or later
- [Node.js](https://nodejs.org/) v18 or later
- npm v9 or later

### Clone the Repository

```bash
git clone <repository-url>
cd EcoVault
```

### Install Dependencies

Navigate to the contract directory and install Node.js dependencies for the test suite:

```bash
cd EcoVault_contract
npm install
```

### Verify the Contract

Check contract syntax and run static analysis using Clarinet:

```bash
clarinet check
```

### Run the Test Suite

```bash
npm test
```

For a full report with cost analysis and coverage:

```bash
npm run test:report
```

To watch for file changes during development:

```bash
npm run test:watch
```

---

## Usage Examples

All examples use the Clarinet console. Start it from the `EcoVault_contract` directory:

```bash
clarinet console
```

### Deposit STX into the Vault

Deposit 10 STX (10,000,000 microSTX) to receive 10 units of voting power:

```clarity
(contract-call? .EcoVault deposit u10000000)
```

Expected response: `(ok u10)` — the number of voting power units received.

### Submit a Grant Proposal

Any registered participant can submit a proposal for a reforestation initiative requesting 5 STX:

```clarity
(contract-call? .EcoVault submit-proposal
  u"Amazon Reforestation Phase 1"
  u"Plant 10,000 native trees in degraded Amazon basin areas over 6 months."
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
  u5000000
  u"reforestation")
```

Expected response: `(ok u1)` — the new proposal ID.

### Vote on a Proposal

Cast a vote in favor of proposal ID 1:

```clarity
(contract-call? .EcoVault vote u1 true)
```

Cast a vote against proposal ID 1:

```clarity
(contract-call? .EcoVault vote u1 false)
```

Expected response: `(ok true)`

### Execute an Approved Proposal

After the voting window closes and the proposal passes, anyone can trigger execution:

```clarity
(contract-call? .EcoVault execute-proposal u1)
```

Expected response: `(ok true)` — STX is transferred to the beneficiary.

### Cancel a Proposal

The original proposer or contract owner can cancel before execution:

```clarity
(contract-call? .EcoVault cancel-proposal u1)
```

### Withdraw STX from the Vault

Withdraw 5 STX after the lock period has elapsed:

```clarity
(contract-call? .EcoVault withdraw u5000000)
```

### Claim Rewards

Claim your proportional share of the rewards pool:

```clarity
(contract-call? .EcoVault claim-rewards)
```

Expected response: `(ok <unclaimed-microSTX-amount>)`

### Read Proposal Details

```clarity
(contract-call? .EcoVault get-proposal u1)
```

### Check Proposal Status

```clarity
(contract-call? .EcoVault get-proposal-status u1)
```

Returns a status code: u0 (cancelled), u1 (executed), u2 (active), u3 (approved), or u4 (rejected).

### Check Your Reward Entitlement

```clarity
(contract-call? .EcoVault get-participant-reward-entitlement tx-sender)
```

### View Current Vault Balance

```clarity
(contract-call? .EcoVault get-vault-balance)
```

---

## Contract Functions Documentation

### Vault Management

---

#### `deposit`

```clarity
(define-public (deposit (amount uint)) (response uint uint))
```

Transfers `amount` microSTX from the caller to the vault contract and increases the caller's voting power. The lock period resets with every deposit.

**Parameters**
- `amount` — microSTX to deposit. Must be at least 1,000,000 (1 STX).

**Returns**
- `(ok <voting-power-units>)` — units of voting power added (amount divided by 1,000,000).

**Errors**
- `ERR-INVALID-AMOUNT (u101)` — amount is below the 1 STX minimum.
- STX transfer failure if caller has insufficient balance.

---

#### `withdraw`

```clarity
(define-public (withdraw (amount uint)) (response bool uint))
```

Returns `amount` microSTX to the caller and reduces their voting power proportionally. Only callable after the 14-day lock period has elapsed since the caller's most recent deposit.

**Parameters**
- `amount` — microSTX to withdraw. Must be greater than zero and not exceed the caller's current contribution.

**Returns**
- `(ok true)` on success.

**Errors**
- `ERR-INVALID-AMOUNT (u101)` — amount is zero.
- `ERR-NOT-PARTICIPANT (u112)` — caller has no vault deposit.
- `ERR-INSUFFICIENT-BALANCE (u108)` — withdrawal exceeds contribution balance.
- `ERR-LOCK-PERIOD-ACTIVE (u111)` — lock period has not yet elapsed.

---

### Governance

---

#### `submit-proposal`

```clarity
(define-public (submit-proposal
    (title (string-utf8 100))
    (description (string-utf8 500))
    (beneficiary principal)
    (requested-amount uint)
    (initiative-type (string-utf8 50)))
  (response uint uint))
```

Creates a new green initiative grant proposal. The caller must be a registered vault participant. The requested amount must not exceed the current vault STX balance.

**Parameters**
- `title` — Short proposal title (max 100 UTF-8 characters).
- `description` — Full proposal description (max 500 UTF-8 characters).
- `beneficiary` — Stacks principal to receive funds if approved.
- `requested-amount` — STX amount requested in microSTX.
- `initiative-type` — Category string such as `"reforestation"`, `"ocean-cleanup"`, or `"wildlife"` (max 50 characters).

**Returns**
- `(ok <proposal-id>)` — the ID of the newly created proposal.

**Errors**
- `ERR-NOT-PARTICIPANT (u112)` — caller is not a registered participant.
- `ERR-INVALID-AMOUNT (u101)` — requested amount is zero.
- `ERR-INSUFFICIENT-BALANCE (u108)` — requested amount exceeds vault balance.

---

#### `vote`

```clarity
(define-public (vote (proposal-id uint) (vote-for bool)) (response bool uint))
```

Casts a weighted vote on an active proposal. Each address may only vote once per proposal. Voting power is read from the caller's current participant record at the time of voting.

**Parameters**
- `proposal-id` — ID of the proposal to vote on.
- `vote-for` — `true` to vote in favor, `false` to vote against.

**Returns**
- `(ok true)` on success.

**Errors**
- `ERR-PROPOSAL-NOT-FOUND (u102)` — proposal ID does not exist.
- `ERR-VOTING-CLOSED (u104)` — voting window has ended or proposal is resolved.
- `ERR-NOT-PARTICIPANT (u112)` — caller has zero voting power.
- `ERR-ALREADY-VOTED (u103)` — caller has already voted on this proposal.

---

#### `execute-proposal`

```clarity
(define-public (execute-proposal (proposal-id uint)) (response bool uint))
```

Executes a passed proposal by disbursing the requested STX amount to the beneficiary. Can be called by anyone once the voting window is closed and both the quorum and approval thresholds are satisfied.

**Parameters**
- `proposal-id` — ID of the proposal to execute.

**Returns**
- `(ok true)` on success.

**Errors**
- `ERR-PROPOSAL-NOT-FOUND (u102)` — proposal ID does not exist.
- `ERR-PROPOSAL-EXECUTED (u106)` — already executed.
- `ERR-INVALID-PROPOSAL (u110)` — proposal is cancelled.
- `ERR-VOTING-ACTIVE (u105)` — voting window has not yet closed.
- `ERR-QUORUM-NOT-MET (u107)` — quorum threshold not satisfied.
- `ERR-PROPOSAL-REJECTED (u113)` — approval threshold not satisfied.
- `ERR-INSUFFICIENT-BALANCE (u108)` — vault balance insufficient for disbursement.

---

#### `cancel-proposal`

```clarity
(define-public (cancel-proposal (proposal-id uint)) (response bool uint))
```

Cancels a proposal, preventing future execution. Only the original proposer or the contract owner may cancel. A proposal cannot be cancelled after it has been executed.

**Parameters**
- `proposal-id` — ID of the proposal to cancel.

**Returns**
- `(ok true)` on success.

**Errors**
- `ERR-PROPOSAL-NOT-FOUND (u102)` — proposal ID does not exist.
- `ERR-NOT-AUTHORIZED (u100)` — caller is neither the proposer nor the contract owner.
- `ERR-PROPOSAL-EXECUTED (u106)` — proposal has already been executed.
- `ERR-INVALID-PROPOSAL (u110)` — proposal is already cancelled.

---

### Oracle

---

#### `update-impact-metrics`

```clarity
(define-public (update-impact-metrics
    (proposal-id uint)
    (co2-offset-kg uint)
    (trees-planted uint)
    (acres-conserved uint)
    (beneficiaries-count uint)
    (water-saved-liters uint)
    (impact-score uint)
    (verified bool))
  (response bool uint))
```

Publishes or updates environmental impact data for a funded initiative. Only callable by the designated oracle address. Creates or overwrites the impact record for the specified proposal.

**Parameters**
- `proposal-id` — ID of the funded proposal being reported on.
- `co2-offset-kg` — Kilograms of CO2 offset by the initiative.
- `trees-planted` — Number of trees planted.
- `acres-conserved` — Acres of land conserved.
- `beneficiaries-count` — Number of people or species benefited.
- `water-saved-liters` — Liters of water preserved or restored.
- `impact-score` — Composite environmental impact score from 0 to 100.
- `verified` — Whether the data has been independently verified.

**Returns**
- `(ok true)` on success.

**Errors**
- `ERR-NOT-ORACLE (u109)` — caller is not the current oracle address.
- `ERR-PROPOSAL-NOT-FOUND (u102)` — proposal ID does not exist.
- `ERR-INVALID-SCORE (u115)` — impact score exceeds 100.

---

### Rewards

---

#### `fund-rewards-pool`

```clarity
(define-public (fund-rewards-pool (amount uint)) (response bool uint))
```

Transfers STX from the contract owner into the rewards pool to be claimed by vault participants. Only the contract owner may call this function.

**Parameters**
- `amount` — microSTX to add to the rewards pool. Must be greater than zero.

**Returns**
- `(ok true)` on success.

**Errors**
- `ERR-NOT-AUTHORIZED (u100)` — caller is not the contract owner.
- `ERR-INVALID-AMOUNT (u101)` — amount is zero.

---

#### `claim-rewards`

```clarity
(define-public (claim-rewards) (response uint uint))
```

Calculates the caller's unclaimed share of the rewards pool based on their proportional contribution and transfers it. Entitlement is computed as `(contribution / total-contributions) * rewards-pool`. Already-claimed amounts are tracked cumulatively so participants may claim incrementally as the pool grows.

**Returns**
- `(ok <unclaimed-microSTX>)` — the amount transferred to the caller.

**Errors**
- `ERR-NOT-PARTICIPANT (u112)` — caller is not a registered participant.
- `ERR-NO-REWARDS (u114)` — no unclaimed rewards available or pool is empty.
- `ERR-INSUFFICIENT-BALANCE (u108)` — vault balance insufficient to cover claim.

---

### Admin

---

#### `set-oracle`

```clarity
(define-public (set-oracle (new-oracle principal)) (response bool uint))
```

Updates the designated oracle address. Only the contract owner may call this function.

**Parameters**
- `new-oracle` — Stacks principal to authorize as the new oracle.

**Returns**
- `(ok true)` on success.

**Errors**
- `ERR-NOT-AUTHORIZED (u100)` — caller is not the contract owner.

---

### Read-Only Functions

| Function                                                      | Returns                    | Description                                                           |
|---------------------------------------------------------------|----------------------------|-----------------------------------------------------------------------|
| `get-proposal (proposal-id uint)`                             | `(optional proposal)`      | Full proposal data including vote tallies and lifecycle flags.        |
| `get-vote (proposal-id uint) (voter principal)`               | `(optional vote)`          | The vote cast by a specific address on a specific proposal.           |
| `get-participant (participant principal)`                      | `(optional participant)`   | Contribution, voting power, and rewards data for a participant.       |
| `get-impact-metrics (proposal-id uint)`                       | `(optional impact)`        | Oracle-reported environmental metrics for a funded initiative.        |
| `get-allocation (proposal-id uint)`                           | `(optional allocation)`    | Disbursement record for an executed proposal.                         |
| `get-vault-balance`                                           | `uint`                     | Current STX balance held by the vault contract in microSTX.          |
| `get-oracle`                                                  | `principal`                | Current oracle address.                                              |
| `get-proposal-count`                                          | `uint`                     | Total number of proposals ever submitted.                             |
| `get-total-contributions`                                     | `uint`                     | Total microSTX currently deposited in the vault.                     |
| `get-total-allocated`                                         | `uint`                     | Cumulative microSTX disbursed across all executed proposals.          |
| `get-rewards-pool`                                            | `uint`                     | Cumulative microSTX added to the rewards pool by the owner.          |
| `has-voted (proposal-id uint) (voter principal)`              | `bool`                     | Whether the given address has already voted on the proposal.         |
| `is-proposal-active (proposal-id uint)`                       | `bool`                     | Whether the proposal's voting window is currently open.              |
| `get-proposal-status (proposal-id uint)`                      | `(response uint uint)`     | Numeric status code for the proposal lifecycle stage.                |
| `get-participant-reward-entitlement (participant principal)`  | `(response uint uint)`     | Unclaimed reward amount available to the given participant.          |

---

## Deployment Guide

### Local Development (Devnet)

Start a local Stacks devnet environment from the `EcoVault_contract` directory:

```bash
clarinet integrate
```

The devnet configuration in `settings/Devnet.toml` provisions a deployer account and eight funded wallet accounts for end-to-end testing. The contract is deployed automatically when `clarinet integrate` starts.

For interactive exploration, open the Clarinet console instead:

```bash
clarinet console
```

### Testnet Deployment

1. Obtain testnet STX from the [Stacks Testnet Faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

2. Configure your deployer mnemonic in `settings/Testnet.toml`.

3. Generate a deployment plan:

```bash
clarinet deployments generate --testnet
```

4. Review the generated plan, then apply it:

```bash
clarinet deployments apply --testnet
```

5. Confirm the deployment on the [Stacks Testnet Explorer](https://explorer.hiro.so/?chain=testnet).

### Mainnet Deployment

1. Ensure the deployer wallet holds sufficient STX to cover the contract deployment fee.

2. Set your production deployer credentials in `settings/Mainnet.toml`.

3. Generate the mainnet deployment plan:

```bash
clarinet deployments generate --mainnet
```

4. Review the plan carefully, then apply:

```bash
clarinet deployments apply --mainnet
```

5. Immediately after deployment, rotate the oracle address from the default (contract owner) to a dedicated oracle principal:

```clarity
(contract-call? .EcoVault set-oracle '<oracle-principal>)
```

### Post-Deployment Checklist

- [ ] Verify successful deployment on the Stacks Explorer.
- [ ] Set the oracle address to the production oracle principal using `set-oracle`.
- [ ] Confirm the contract owner address matches the expected deployer principal.
- [ ] Run a test deposit and withdrawal on testnet before mainnet launch.
- [ ] Establish an oracle key management and rotation policy.
- [ ] Publish the deployer principal address for community transparency.
- [ ] Confirm the vault balance, rewards pool, and proposal counter all read zero at launch.

---

## Security Notes

**Immutable Contract Owner**
The `CONTRACT-OWNER` constant is set to `tx-sender` at deployment time and cannot be changed after deployment. The owner controls oracle rotation (`set-oracle`) and rewards pool funding (`fund-rewards-pool`). Use a dedicated hardware wallet or multi-sig arrangement for the deployer account in production.

**Oracle Trust Model**
Impact metric reporting depends on a single designated oracle principal. A compromised oracle cannot redirect funds, but can publish inaccurate environmental data, undermining the accountability that the metrics system is designed to provide. Rotate the oracle address promptly using `set-oracle` if the oracle key is suspected compromised. Consider running an oracle with transparent off-chain data sources and publishing the data pipeline methodology publicly.

**Withdrawal Lock Period Reset**
The 14-day lock period (2,016 blocks) resets on every deposit, not just the first. A participant who makes frequent small deposits will find their entire balance continuously locked. This behavior is intentional and protects against last-minute governance manipulation, but participants should plan deposit timing accordingly.

**Live Voting Power Snapshot**
Voting power is read from a participant's live balance at the moment `vote` is called, not snapshotted at proposal creation time. A participant who deposits additional STX after a proposal opens gains increased voting weight for that proposal. Governance participants should monitor for unusual deposit spikes during active voting windows.

**Integer Division Truncation**
Voting power is computed as `amount / 1,000,000` using Clarity's integer division. Deposits of less than 1,000,000 microSTX yield zero voting power. Rewards entitlement calculations also use integer division, which may cause small dust losses for participants with very small proportional shares.

**No Contract Upgrade Path**
Clarity contracts are immutable once deployed. There is no proxy pattern or upgrade mechanism in this contract. Any parameter changes or bug fixes require deploying a new contract and coordinating participant migration. Thorough auditing before mainnet deployment is strongly recommended.

**Shared Vault Balance**
The contract holds a single STX balance that services both proposal disbursements and reward claims. The `rewards-pool` variable tracks the cumulative amount deposited by the owner for rewards but does not reserve those funds separately. If large proposals are approved simultaneously with reward claims, the owner must ensure adequate STX remains in the vault to cover all obligations.

**Proposal Quorum at Low TVL**
Quorum is calculated as 30% of `total-voting-power`, which scales down with total vault deposits. At very low total value locked (TVL), the absolute number of votes needed for quorum may be small, making the governance system easier to influence. Communities should establish a minimum participation target before submitting high-value proposals.

**No Fee on Proposals**
Any registered participant can submit proposals at no cost beyond their initial deposit. To prevent proposal spam, governance participants should establish community norms and social processes for evaluating proposal quality before the on-chain voting stage.

**Reentrancy**
Clarity's execution model prevents reentrancy by design. The language does not support dynamic dispatch or recursive inter-contract calls that could be exploited in reentrancy attacks. All STX transfers use the native `stx-transfer?` built-in.
