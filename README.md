# Trust Escrow - Smart Contract Documentation

## Overview
Trust Escrow is a decentralized escrow service built on Stacks blockchain that enables secure peer-to-peer transactions with optional arbitration for dispute resolution.

## Problem Solved
- **Trust Issues**: Eliminates trust requirements between unknown parties in online transactions
- **Payment Security**: Protects both buyers and sellers from fraud
- **Dispute Resolution**: Provides decentralized arbitration mechanism
- **Transaction Costs**: Reduces fees compared to traditional escrow services

## Key Features

### Core Functionality
- **Secure Escrow Creation**: Buyers lock funds with specified conditions
- **Automatic Refunds**: Time-based automatic refund mechanism
- **Dispute Resolution**: Optional third-party arbitration
- **Reputation System**: Tracks arbiter performance
- **Low Fees**: 0.25% platform fee (configurable)

### Security Features
- **Non-custodial**: Funds held by smart contract, not individuals
- **Time-locked**: Automatic refund after deadline
- **Access Control**: Only participants can interact with their escrows
- **Anti-spam**: Validation checks prevent invalid transactions

## Contract Functions

### Public Functions

#### `create-escrow`
Creates a new escrow transaction
- **Parameters**: seller, amount, deadline, description, arbiter (optional)
- **Returns**: escrow-id
- **Requirements**: Sufficient STX balance, valid deadline

#### `release-funds`
Buyer releases funds to seller
- **Parameters**: escrow-id
- **Requirements**: Must be buyer, escrow must be pending

#### `refund-buyer`
Refunds buyer (seller-initiated or after deadline)
- **Parameters**: escrow-id
- **Requirements**: Must be seller OR buyer after deadline

#### `raise-dispute`
Initiates dispute resolution
- **Parameters**: escrow-id, reason
- **Requirements**: Must be participant, arbiter must exist

#### `resolve-dispute`
Arbiter resolves disputed escrow
- **Parameters**: escrow-id, release-to-seller (boolean)
- **Requirements**: Must be assigned arbiter

### Read-Only Functions
- `get-escrow`: Retrieve escrow details
- `get-user-escrows`: List user's escrow IDs
- `get-arbiter-stats`: View arbiter reputation
- `get-platform-fee`: Current fee rate
- `get-arbiter-pool`: List of approved arbiters

## Usage Example

```clarity
;; Create escrow (buyer initiates)
(contract-call? .trust-escrow create-escrow 
    'SP2J6Y09JMFWWZCT4VJX0BA5W7A9HZP5EX96Y6VZY  ;; seller
    u1000000  ;; 1 STX in microSTX
    u144000   ;; ~30 days deadline
    u"Payment for digital artwork"
    (some 'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE)) ;; arbiter

;; Release funds (buyer satisfied)
(contract-call? .trust-escrow release-funds u1)

;; Raise dispute (if issues arise)
(contract-call? .trust-escrow raise-dispute u1 u"Item not as described")

;; Resolve dispute (arbiter decision)
(contract-call? .trust-escrow resolve-dispute u1 false) ;; refund buyer
```

## Fee Structure
- **Platform Fee**: 0.25% (25 basis points)
- **Collected by**: Contract owner
- **Adjustable**: Owner can modify (max 10%)

## Security Considerations
1. **Deadline Validation**: Prevents past deadlines
2. **Self-Escrow Prevention**: Cannot create escrow with yourself
3. **Balance Checks**: Verifies sufficient funds before transfer
4. **Status Management**: Prevents double-spending
5. **Access Control**: Role-based permissions

## Deployment Steps
1. Deploy contract to Stacks testnet/mainnet
2. Add trusted arbiters using `add-arbiter`
3. Configure platform fee if needed
4. Monitor contract through read-only functions

## Testing Recommendations
1. Test with small amounts first
2. Verify deadline calculations
3. Test dispute flow with trusted arbiter
4. Validate refund mechanisms
5. Check edge cases (zero amounts, expired deadlines)

## Future Enhancements
- Multi-signature escrows
- Partial release functionality
- Milestone-based payments
- NFT escrow support
- Decentralized arbiter selection
- Rating system for buyers/sellers

## License
Open source - customize for your needs

## Support
For issues or questions, consult Stacks documentation or community forums.
