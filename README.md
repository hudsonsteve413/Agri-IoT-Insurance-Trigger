# 🌾 Agri IoT Insurance Smart Contract

An automated agricultural insurance system that triggers payouts based on real-time IoT sensor data from farms. Farmers can purchase insurance policies that automatically pay out when rainfall or crop yield falls below specified thresholds.

## 🚀 Features

- 📊 **IoT Data Integration**: Real-time agricultural data from registered oracles
- 🛡️ **Automated Payouts**: Insurance claims triggered automatically by sensor data  
- 🌧️ **Weather Protection**: Coverage for insufficient rainfall events
- 🌾 **Yield Protection**: Coverage for poor crop yield performance
- 👨‍🌾 **Farmer-Friendly**: Simple policy creation and management
- 🔒 **Secure Oracles**: Only authorized data providers can submit readings

## 📋 Contract Functions

### For Contract Owner
- `register-oracle` - Add new IoT data providers
- `deactivate-oracle` - Remove unreliable data sources
- `fund-contract` - Add STX to contract for payouts

### For Oracle Providers  
- `submit-iot-data` - Submit rainfall, yield, and temperature data

### For Farmers
- `create-policy` - Purchase insurance coverage
- `claim-insurance` - Request payout when thresholds are met
- `cancel-policy` - Cancel active policy for partial refund

### Read-Only Functions
- `get-policy` - View policy details
- `get-iot-data` - Check sensor readings
- `check-claim-eligibility` - Verify if claim conditions are met
- `get-farmer-policies` - List all policies for a farmer

## 💰 How It Works

1. **Oracle Registration**: Contract owner registers trusted IoT data providers
2. **Policy Creation**: Farmers pay premium (10% of coverage) to create policy
3. **Data Submission**: Oracles submit real-time agricultural data
4. **Automatic Triggers**: When rainfall/yield drops below thresholds, claims become eligible
5. **Instant Payouts**: Farmers receive full coverage amount automatically

## 🔧 Usage Examples

### Create Insurance Policy
```clarity
(contract-call? .agri-iot-insurance create-policy u100000 u1000 u50 u75)
```
- Coverage: 100,000 STX
- Duration: 1,000 blocks  
- Rainfall threshold: 50mm
- Yield threshold: 75%

### Submit IoT Data
```clarity
(contract-call? .agri-iot-insurance submit-iot-data u1 u45 u60 u25)
```
- Oracle ID: 1
- Rainfall: 45mm (below threshold triggers payout)
- Yield: 60% 
- Temperature: 25°C

### Claim Insurance
```clarity
(contract-call? .agri-iot-insurance claim-insurance u1 u1)
```

## 🛠️ Deployment

1. Deploy contract to Stacks blockchain
2. Fund contract with STX for payouts
3. Register trusted IoT oracles
4. Farmers can start purchasing policies

## ⚠️ Error Codes

- `u100` - Unauthorized access
- `u101` - Policy not found
- `u102` - Insufficient funds
- `u103` - Policy expired
- `u104` - Already claimed
- `u105` - Invalid oracle
- `u106` - Threshold not met

## 🌟 Benefits

- ✅ **Trustless**: No manual claim processing required
- ✅ **Transparent**: All data and payouts on-chain
- ✅ **Fast**: Instant payouts when conditions are met
- ✅ **Fair**: Objective IoT data determines payouts
- ✅ **Accessible**: Simple interface for farmers

Perfect for protecting agricultural investments against weather risks and crop failures! 🚜
```

**Git Commit Message:**
```
feat: implement agri IoT insurance contract with automated payouts
```

**GitHub Pull Request Title:**
```
🌾 Add Agricultural IoT Insurance Smart Contract with Automated Payouts
```

**GitHub Pull Request Description:**
```
## Summary
Implements a comprehensive agricultural insurance smart contract that automatically triggers payouts based on real-time IoT sensor data.

## What's Added
- Complete Clarity smart contract for agricultural insurance
- Oracle system for IoT data submission (rainfall, yield, temperature)
- Automated policy creation and management for farmers  
- Threshold-based claim triggering system
- Policy cancellation with partial refunds
- Comprehensive read-only functions for data access
- Full error handling and access controls

## Key Features
- 🌧️ Weather-based insurance triggers
- 🌾 Crop yield protection coverage
- 📊 Real-time IoT data integration
- 🔒 Secure oracle registration system
- 💰 Automatic STX payouts when thresholds are met
- 👨‍🌾 Farmer-friendly policy management

## Contract Functions
- Policy creation, claiming, and cancellation
- Oracle registration and data submission
- Eligibility checking and balance management
- Complete farmer policy tracking

Ready for deployment and testing on Stacks blockchain.
