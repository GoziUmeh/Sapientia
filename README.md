# Sapientia NFT Rental Protocol

A comprehensive NFT rental system for the Stacks blockchain that enables temporary NFT usage with automated return mechanisms, collateral management, and yield generation for lenders.

## Overview

Sapientia introduces a novel DeFi primitive that unlocks liquidity from illiquid NFT assets while providing utility access to users who can't afford full ownership. The protocol creates a secure marketplace where NFT owners can earn passive income from their digital assets, and renters can access exclusive utilities without the full purchase cost.

## Key Features

### Core Functionality
- **Time-based NFT Rentals**: Rent NFTs for specific durations with automatic expiry
- **Collateral Protection**: 150% over-collateralization requirement with automated slashing
- **Dynamic Pricing**: Market-driven rental rates based on collection floor prices and demand
- **Automated Returns**: Self-executing return mechanisms with penalty enforcement
- **Emergency Recovery**: Multi-day grace periods before forced asset recovery

### Advanced Features
- **Reputation System**: Credit scoring based on rental history for trust building
- **Cross-Collection Support**: Compatible with any SIP-009 compliant NFT collection
- **Yield Generation**: Passive income opportunities for NFT holders
- **Protocol Fees**: Sustainable revenue model with 5% protocol fees
- **Late Penalties**: Automatic penalty calculation for overdue returns

## Use Cases

### For NFT Owners (Lenders)
- **Passive Income**: Earn daily rental fees from idle NFT assets
- **Risk Management**: Over-collateralized loans with emergency recovery options
- **Flexible Terms**: Set custom rental duration limits and daily rates
- **Reputation Benefits**: Build lending history for premium rate opportunities

### For Renters
- **Utility Access**: Use expensive NFTs without full ownership costs
- **Gaming Assets**: Rent gaming NFTs for temporary gameplay access
- **Membership Tokens**: Access exclusive communities and benefits temporarily
- **Art Appreciation**: Display rare digital art for events or social media

### For Developers
- **Integration Ready**: Clean trait-based architecture for easy integration
- **Event-Driven**: Comprehensive event logging for off-chain applications
- **Read-Only Functions**: Rich query interface for building UIs and analytics

## Smart Contract Architecture

### Data Structures
- **NFT Listings**: Rental terms, collateral requirements, and availability status
- **Active Rentals**: Real-time rental agreements with timeline tracking
- **User Reputation**: Historical performance metrics and credit scoring
- **Collection Metadata**: Floor prices, volume data, and verification status

### Security Model
- **Multi-layer Validation**: Input validation, balance checks, and authorization controls
- **Collateral Slashing**: 80% penalty for non-compliance with rental terms
- **Emergency Mechanisms**: Lender protection after 3-day grace periods
- **Access Controls**: Owner-only administrative functions

### Gas Optimization
- **Efficient Storage**: Minimal on-chain data with strategic use of maps
- **Batch Operations**: Combined operations to reduce transaction costs
- **Event Logging**: Off-chain indexing support for reduced query costs

## Contract Functions

### Listing Management
```clarity
(list-nft-for-rental collection token-id daily-rate min-duration max-duration)
(update-listing collection token-id new-daily-rate new-min-duration new-max-duration)
(unlist-nft collection token-id)
```

### Rental Operations
```clarity
(rent-nft collection token-id duration)
(return-nft collection token-id)
(emergency-recover-nft collection token-id)
```

### Query Functions
```clarity
(get-nft-listing collection token-id)
(get-active-rental collection token-id)
(get-rental-quote collection token-id duration)
(get-user-reputation user)
(get-protocol-stats)
```

## Economic Model

### Fee Structure
- **Protocol Fee**: 5% of rental payments
- **Late Penalties**: 1% per day on collateral for overdue returns
- **Collateral Requirement**: 150% of NFT floor price

### Reputation System
- **Success Rate**: Weighted by completed vs failed rentals
- **Volume Bonus**: Additional points for high-value transactions
- **Score Range**: 0-1000 scale affecting rental terms and rates

### Dynamic Pricing
- **Base Rate**: Collection floor price × rental multiplier
- **Duration Discounts**: 10% discount for rentals >1 week
- **Reputation Premium**: Higher-rated users may receive better rates

## Deployment Guide

### Contract Deployment
```bash
# Deploy to testnet
clarinet deploy --testnet

# Deploy to mainnet
clarinet deploy --mainnet
```

### Initial Configuration
```clarity
;; Set collection metadata
(contract-call? .sapientia update-collection-metadata 
    .nft-collection 
    u1000000    ;; floor price (1 STX)
    u5000000    ;; 24h volume (5 STX)
    u100        ;; rental multiplier (1%)
    true        ;; verified status
)
```

## Integration Examples

### List an NFT for Rental
```clarity
(contract-call? .sapientia list-nft-for-rental 
    .my-nft-collection
    u1              ;; token ID
    u100000         ;; 0.1 STX daily rate
    u1440           ;; 1 day minimum
    u10080          ;; 1 week maximum
)
```

### Rent an NFT
```clarity
;; Get quote first
(contract-call? .sapientia get-rental-quote .my-nft-collection u1 u4320)

;; Execute rental
(contract-call? .sapientia rent-nft 
    .my-nft-collection
    u1              ;; token ID
    u4320           ;; 3 day rental period
)
```

### Return NFT
```clarity
(contract-call? .sapientia return-nft .my-nft-collection u1)
```

## Event System

The contract emits comprehensive events for off-chain indexing:

```clarity
;; Listing Events
{event: "nft-listed", collection: principal, token-id: uint, lender: principal, daily-rate: uint}
{event: "nft-unlisted", collection: principal, token-id: uint, lender: principal}

;; Rental Events  
{event: "nft-rented", collection: principal, token-id: uint, renter: principal, lender: principal, duration: uint, price: uint}
{event: "nft-returned", collection: principal, token-id: uint, renter: principal, on-time: bool, penalty: uint}

;; Emergency Events
{event: "emergency-recovery", collection: principal, token-id: uint, lender: principal, slashed-amount: uint}
```

## Security Considerations

### Risk Management
- **Over-collateralization**: 150% collateral requirement protects lenders
- **Time Limits**: Maximum 2-week rental periods prevent indefinite holdings
- **Emergency Recovery**: 3-day grace period allows forced recovery
- **Reputation Tracking**: Historical data prevents repeat offenders

### Best Practices
- **Always verify NFT ownership** before listing
- **Set appropriate collateral levels** based on NFT value
- **Monitor rental expiration dates** to avoid penalties
- **Use emergency recovery** only after grace periods expire

## Governance and Upgrades

### Administrative Functions
- **Contract Pausing**: Emergency stop functionality for critical issues
- **Collection Metadata**: Update floor prices and verification status
- **Fee Adjustments**: Modify protocol fees and penalty rates (future versions)

### Decentralization Roadmap
- **DAO Governance**: Community-controlled parameter updates
- **Multi-sig Controls**: Distributed administrative access
- **Upgrade Mechanisms**: Transparent contract migration processes

## Economic Impact

### Market Creation
- **New Asset Class**: Rental derivatives for NFT markets
- **Liquidity Unlock**: Monetize illiquid NFT holdings
- **Utility Access**: Democratize expensive NFT utilities

### Network Effects
- **Trust Building**: Reputation system encourages good behavior
- **Market Efficiency**: Price discovery through rental rates
- **Innovation Driver**: Foundation for advanced NFT financial products

## Technical Specifications

### Blockchain Compatibility
- **Stacks Blockchain**: Built for Bitcoin-secured smart contracts
- **SIP-009 Standard**: Compatible with all standard Stacks NFTs
- **Clarity Language**: Decidable smart contract language for security

### Performance Metrics
- **Gas Efficiency**: Optimized for low-cost transactions
- **Scalability**: Minimal on-chain storage footprint
- **Reliability**: Comprehensive error handling and validation

## Community and Support

### Documentation
- **Smart Contract Documentation**: Inline comments and function descriptions
- **Integration Guides**: Developer resources and examples
- **Economic Analysis**: Tokenomics and incentive mechanism details

### Development
- **Open Source**: MIT license for community contributions
- **Testing Suite**: Comprehensive unit and integration tests
- **Audit Ready**: Security-focused architecture and practices

## Future Developments

### Planned Features
- **Multi-token Collateral**: Support for various Stacks tokens as collateral
- **Insurance Products**: Optional rental insurance for high-value assets
- **Automated Market Making**: Dynamic pricing algorithms
- **Cross-chain Expansion**: Integration with other blockchain ecosystems

### Research Areas
- **Fractional Rentals**: Multiple renters for single NFTs
- **Synthetic Assets**: Rental-backed derivative tokens
- **Governance Tokens**: Protocol ownership and fee sharing
