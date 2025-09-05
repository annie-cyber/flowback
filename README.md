# Flowback - Automated Return/Refund System

Flowback is a smart contract-based automated return and refund system built on the Stacks blockchain. It enables merchants to set up automated refund policies and allows customers to request refunds in a trustless, transparent manner.

## Features

- **Automated Refund Processing**: Set auto-approval limits for instant refunds
- **Flexible Merchant Settings**: Customizable refund percentages and approval limits
- **Delegation System**: Merchants can authorize delegates to handle refund requests
- **Time-bound Requests**: Automatic expiry system for refund requests
- **Comprehensive History Tracking**: Track refund history per user-merchant pair
- **Emergency Controls**: Owner emergency withdrawal capabilities
- **Gas Efficient**: Optimized Clarity code with minimal storage footprint

## Prerequisites

- Stacks blockchain node access
- Clarity CLI for testing and deployment
- STX tokens for contract deployment and transactions

## Installation & Deployment

1. **Clone the repository**
```bash
git clone https://github.com/annie-cyber/flowback.git
cd flowback
```

2. **Install Stacks CLI** (if not already installed)
```bash
npm install -g @stacks/cli
```

3. **Deploy the contract**
```bash
stx deploy_contract flowback flowback.clar --testnet
```

## Usage Guide

### For Merchants

#### 1. Register as a Merchant
```clarity
(contract-call? .flowback register-merchant u1000000 u100)
;; Parameters: auto-approve-limit (in microSTX), refund-percentage (0-100)
```

#### 2. Deposit Refund Reserves
```clarity
(contract-call? .flowback deposit-funds u5000000)
;; Deposit STX to cover future refunds
```

#### 3. Set Up Delegates (Optional)
```clarity
(contract-call? .flowback set-delegate 'SP1234...DELEGATE true)
;; Authorize another address to handle refunds
```

#### 4. Review Manual Refund Requests
```clarity
(contract-call? .flowback review-refund-request u1 true)
;; Approve or reject pending requests
```

### For Customers

#### 1. Submit Refund Request
```clarity
(contract-call? .flowback submit-refund-request 'SP1234...MERCHANT u500000 "Defective product")
;; Request refund from merchant with reason
```

#### 2. Check Request Status
```clarity
(contract-call? .flowback get-refund-request u1)
;; Get details of your refund request
```

### Read-Only Functions

```clarity
;; Get merchant settings
(contract-call? .flowback get-merchant-settings 'SP1234...MERCHANT)

;; Check user refund history
(contract-call? .flowback get-user-history 'SP1234...USER 'SP1234...MERCHANT)

;; Check contract balance
(contract-call? .flowback get-contract-balance)

;; Check if request expired
(contract-call? .flowback is-request-expired u1)
```

## Configuration

### Status Codes
- `0` - Pending (awaiting merchant review)
- `1` - Approved (ready for processing)
- `2` - Rejected (denied by merchant)
- `3` - Processed (refund completed)

### Error Codes
- `u100` - Owner only function
- `u101` - Request not found
- `u102` - Already processed
- `u103` - Insufficient contract funds
- `u104` - Invalid amount
- `u105` - Unauthorized access
- `u106` - Request expired
- `u107` - Invalid status

### Default Settings
- **Refund Window**: 7 days (604800 seconds)
- **Auto-approve**: Based on merchant settings
- **Refund Percentage**: Configurable per merchant (0-100%)

## Contract Architecture

### Data Structures

#### Refund Requests
```clarity
{
  requester: principal,
  merchant: principal,
  amount: uint,
  reason: (string-ascii 256),
  timestamp: uint,
  expiry: uint,
  status: uint,
  auto-approve: bool
}
```

#### Merchant Settings
```clarity
{
  auto-approve-limit: uint,
  refund-percentage: uint,
  is-active: bool
}
```

#### User History
```clarity
{
  total-refunded: uint,
  request-count: uint
}
```

### Key Functions Flow

1. **Merchant Registration** → Configure auto-approval and refund policies
2. **Fund Deposit** → Merchants deposit STX for future refunds
3. **Refund Request** → Customers submit requests with reasons
4. **Auto-Processing** → Small amounts auto-approved and processed
5. **Manual Review** → Larger amounts require merchant approval
6. **Refund Execution** → Approved requests trigger STX transfers

## Testing

Run the test suite using Clarinet:

```bash
clarinet test
```

Example test scenarios:
- Merchant registration and settings
- Refund request submission
- Auto-approval functionality
- Manual review process
- Fund management
- Error handling

## Security Features

- **Access Control**: Role-based permissions for merchants, delegates, and contract owner
- **Input Validation**: Comprehensive parameter validation
- **Reentrancy Protection**: Safe STX transfer patterns
- **Time Bounds**: Automatic expiry prevents stale requests
- **Balance Checks**: Prevents overspending contract reserves

## Contributing

1. Fork the repository
2. Create a feature branch
3. Commit your changes
4. Push to the branch
5. Open a Pull Request