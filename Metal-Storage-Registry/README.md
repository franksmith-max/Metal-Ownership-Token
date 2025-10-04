# Physical Metal Token Registry

A blockchain-based system for tokenizing physical precious metals stored in certified vaults. This smart contract enables secure ownership tracking, market valuation, auditing, and transfer management of gold, silver, platinum, and palladium backed by real physical assets.

## Overview

The Physical Metal Token Registry provides a trustworthy bridge between physical precious metals and blockchain technology. Each token represents actual metal stored in authorized vault facilities, with complete traceability and audit capabilities.

## Supported Metals

- Gold (Type ID: 1)
- Silver (Type ID: 2)
- Platinum (Type ID: 3)
- Palladium (Type ID: 4)

## Key Features

### Token Management
- Mint tokens representing physical metal deposits
- Burn tokens when metal is withdrawn from vaults
- Transfer ownership between principals
- Batch minting capabilities for efficient operations

### Vault System
- Register and authorize vault facilities
- Track vault capacity and current holdings
- Revoke vault authorization when needed
- Automatic vault holdings updates on mint/burn

### Auditing
- Register certified auditors
- Perform periodic token audits
- Update certificate hashes for verification
- Track last audit block height

### Market Pricing
- Update metal prices per gram (in cents)
- Calculate real-time token values
- Refresh token market values on demand
- Price history via block height timestamps

### Security Features
- Contract pause/unpause for emergencies
- Transfer restrictions with reason tracking
- Owner-only administrative functions
- Vault and auditor authorization checks

## Data Structures

### Token Registry
Each token stores:
- Owner principal
- Metal type identifier
- Weight in grams
- Purity in basis points (0-10000)
- Certificate hash (32 bytes)
- Vault location
- Minting block height
- Last audit block height
- Current market value in cents

### Vault Registry
Each vault stores:
- Name and location
- Authorization status
- Capacity in grams
- Current holdings in grams

### Auditor Registry
Each auditor stores:
- Organization name
- Credentials
- Active status

## Public Functions

### Administrative Functions

**pause-contract()**
- Pauses all platform operations
- Owner only

**unpause-contract()**
- Resumes platform operations
- Owner only

**register-vault(vault-address, name, location, capacity)**
- Registers a new authorized vault facility
- Owner only

**revoke-vault(vault-address)**
- Revokes vault authorization
- Owner only

**register-auditor(auditor-address, organization, credentials)**
- Registers a certified auditor
- Owner only

**update-metal-price(metal-type, price-per-gram)**
- Updates market price for a metal type
- Price in cents per gram
- Owner only

**restrict-transfer(token-id, reason)**
- Blocks transfers for a specific token
- Owner only

**unrestrict-transfer(token-id)**
- Removes transfer restriction
- Owner only

### Token Operations

**mint-token(recipient, metal-type, weight-grams, purity-bps, certificate-hash, vault-location)**
- Creates a new token for physical metal deposit
- Authorized vaults only
- Returns new token ID
- Automatically updates vault holdings

**transfer-token(token-id, sender, recipient)**
- Transfers token ownership
- Sender must be tx-sender
- Blocked if transfer is restricted

**burn-token(token-id)**
- Destroys token when metal is withdrawn
- Token owner or authorized vault only

**audit-token(token-id, new-certificate)**
- Updates audit certificate and timestamp
- Certified auditors only

**refresh-token-value(token-id)**
- Recalculates token market value
- Uses current metal prices
- Returns updated value

**batch-mint-tokens(recipients, metal-types, weights, purities, certificates, locations)**
- Mints up to 10 tokens in one transaction
- Accepts lists of parameters
- Authorized vaults only

**emergency-pause()**
- Immediately pauses contract
- Owner only

## Read-Only Functions

**get-token-info(token-id)**
- Returns complete token metadata

**get-balance(owner, token-id)**
- Returns balance (0 or 1) for owner

**get-metal-price(metal-type)**
- Returns current price data for metal type

**get-vault-info(vault-address)**
- Returns vault facility details

**get-auditor-info(auditor-address)**
- Returns auditor credentials

**is-transfer-restricted(token-id)**
- Checks if token has transfer restrictions

**get-platform-stats()**
- Returns total tokens minted, total weight, pause status

**calculate-token-value(token-id)**
- Calculates current market value based on weight, purity, and price

**is-valid-metal-type(metal-type)**
- Validates if metal type is supported

## Error Codes

- ERR-NOT-AUTHORIZED (100): Caller lacks permission
- ERR-NOT-FOUND (101): Resource does not exist
- ERR-ALREADY-EXISTS (102): Resource already exists
- ERR-INVALID-AMOUNT (103): Amount is invalid or zero
- ERR-INSUFFICIENT-BALANCE (104): Insufficient token balance
- ERR-INVALID-METAL-TYPE (105): Unsupported metal type
- ERR-VAULT-UNAUTHORIZED (106): Vault is not authorized
- ERR-CERTIFICATE-INVALID (107): Certificate hash is invalid
- ERR-PURITY-OUT-OF-RANGE (108): Purity must be 1-10000 bps
- ERR-TRANSFER-BLOCKED (109): Transfer is restricted
- ERR-INVALID-PRICE (110): Price must be greater than zero
- ERR-INVALID-INPUT (111): Invalid input parameter

## Usage Examples

### Register a Vault
```clarity
(contract-call? .metal-token-registry register-vault
  'SP1234...
  "Fort Knox Vault"
  "Kentucky, USA"
  u100000000)
```

### Update Gold Price
```clarity
(contract-call? .metal-token-registry update-metal-price
  u1
  u6500000)
```

### Mint a Gold Token
```clarity
(contract-call? .metal-token-registry mint-token
  'SP5678...
  u1
  u1000
  u9999
  0x1234...
  "Vault A")
```

### Transfer Token
```clarity
(contract-call? .metal-token-registry transfer-token
  u1
  tx-sender
  'SP9012...)
```

### Audit Token
```clarity
(contract-call? .metal-token-registry audit-token
  u1
  0x5678...)
```

## Security Considerations

1. Only the contract owner can perform administrative functions
2. Only authorized vaults can mint tokens
3. Only certified auditors can perform audits
4. Contract can be paused in emergencies
5. Individual tokens can be restricted from transfer
6. All operations validate input parameters
7. Vault holdings automatically tracked

## Deployment Notes

- Set metal prices before allowing minting operations
- Register and authorize vaults before they can mint
- Register auditors before auditing can occur
- Consider initial pause state for configuration
- Monitor vault capacity versus holdings

## Integration Guidelines

### For Vault Operators
1. Get authorized by contract owner
2. Ensure sufficient capacity
3. Update metal prices regularly
4. Mint tokens for deposited metal
5. Burn tokens for withdrawn metal
6. Maintain accurate holdings

### For Auditors
1. Get certified by contract owner
2. Perform regular token audits
3. Update certificate hashes
4. Report discrepancies to owner

### For Token Holders
1. Verify token authenticity via certificate
2. Check audit history
3. Monitor market values
4. Transfer tokens as needed
5. Redeem through authorized vaults