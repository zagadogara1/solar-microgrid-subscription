A decentralized electricity access platform enabling households and businesses to subscribe to local solar microgrids through tokenized micro-payments on the Stacks blockchain.

## Overview

This smart contract system manages subscriptions, energy credit allocations, and micro-payment settlements for community-operated solar microgrids. Users purchase energy credits upfront and consume electricity based on their usage, with automatic subscription renewals and transparent energy accounting.

## Core Features

### Subscription Management
- Tiered subscription plans (Basic, Standard, Premium) with different energy allocations
- Automatic subscription activation upon payment
- Grace period handling for expired subscriptions
- Subscription upgrade/downgrade capabilities
- Emergency suspension system for grid maintenance

### Energy Credit System
- Real-time energy credit tracking per subscriber
- Micro-payment deductions based on actual consumption
- Top-up functionality for additional energy needs
- Energy rollover for unused credits (up to limits)
- Credit expiration management

### Grid Operator Controls
- Multi-operator permission system
- Energy price adjustments based on grid conditions
- Subscription plan modifications
- Emergency grid shutdown capabilities
- Revenue withdrawal management

### Payment & Settlement
- STX-based micro-payments for energy consumption
- Transparent pricing per kilowatt-hour
- Automated billing cycles
- Refund system for overpayments
- Revenue tracking and distribution

## Technical Architecture

### Data Structures

**Subscriptions**: Maps subscriber principals to subscription details including plan tier, energy credits, renewal dates, and status.

**Grid Configuration**: Stores operator addresses, pricing information, plan details, and system-wide settings.

**Energy Consumption**: Tracks historical consumption patterns and payment records per subscriber.

### Key Functions

- `subscribe-to-plan`: Purchase a subscription plan and receive initial energy credits
- `consume-energy`: Record energy usage and deduct corresponding credits
- `top-up-energy`: Add additional energy credits to existing subscription
- `upgrade-subscription`: Move to a higher tier plan with immediate benefits
- `downgrade-subscription`: Switch to lower tier (effective next billing cycle)
- `renew-subscription`: Extend subscription for another billing period
- `record-consumption`: Grid operator records actual meter readings
- `adjust-energy-price`: Modify per-kWh pricing based on supply/demand
- `emergency-shutdown`: Suspend all grid operations temporarily
- `withdraw-revenue`: Grid operators extract collected payments

## Subscription Tiers

### Basic Plan
- 100 kWh monthly allocation
- Standard priority access
- Suitable for small households
- Lowest monthly cost

### Standard Plan
- 300 kWh monthly allocation
- Priority grid access during peak hours
- Suitable for average households
- Mid-tier pricing

### Premium Plan
- 600 kWh monthly allocation
- Priority access and battery backup eligibility
- Suitable for large households or small businesses
- Premium pricing with maximum benefits

## Usage Instructions

### For Subscribers

1. **Join the Microgrid**: Call `subscribe-to-plan` with desired tier (u1=Basic, u2=Standard, u3=Premium)
2. **Monitor Credits**: Check remaining energy credits regularly
3. **Top Up**: Add more credits before running out using `top-up-energy`
4. **Renew**: Renew subscription before expiration to maintain service
5. **Upgrade**: Switch to higher tiers for more allocation

### For Grid Operators

1. **Configure System**: Set initial pricing and plan parameters
2. **Record Usage**: Log subscriber consumption using `record-consumption`
3. **Adjust Pricing**: Modify rates based on solar production and demand
4. **Manage Subscribers**: Handle suspension/reactivation as needed
5. **Withdraw Funds**: Extract revenue for grid maintenance and expansion

## Security Considerations

- Only authorized grid operators can modify system parameters
- Subscribers cannot consume more energy than their available credits
- Emergency shutdown prevents unauthorized access during maintenance
- All payment transactions are atomic and verifiable on-chain
- Subscription status checks prevent service abuse

## Economic Model

The system operates on a prepaid model where subscribers pay upfront for energy credits. This ensures:
- Predictable revenue for grid operators
- No bad debt or collection issues
- Fair pricing based on actual consumption
- Incentives for energy conservation
- Transparent cost structure

## Future Enhancements

- Multi-grid federation support
- Peer-to-peer energy trading between subscribers
- Battery storage integration and scheduling
- Dynamic pricing based on time-of-use
- Renewable energy certificate generation
- Mobile wallet integration for payments

## Contract Deployment

The contract is designed for deployment on Stacks blockchain mainnet with the following considerations:
- Initial grid operator must be set during deployment
- Energy pricing should reflect local electricity costs
- Subscription tiers can be customized per community
- Grace periods should accommodate local payment cycles

## License

This smart contract is provided as-is for community microgrid deployment.
