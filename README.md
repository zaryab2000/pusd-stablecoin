# PUSD — Push USD Stablecoin

PUSD is an upgradeable stablecoin on Push Chain. Users deposit supported stablecoins (USDC, USDT, DAI, and others) to mint PUSD 1:1, and burn PUSD to withdraw their underlying assets.

## Contracts

### `src/PUSD.sol`

Upgradeable ERC20 token (UUPS, 6 decimals) representing Push USD.

| Role | Permission |
|------|-----------|
| `MINTER_ROLE` | Mint PUSD |
| `BURNER_ROLE` | Burn PUSD |
| `UPGRADER_ROLE` | Upgrade implementation |
| `DEFAULT_ADMIN_ROLE` | Manage roles |

### `src/PUSDManager.sol`

Upgradeable contract that holds the reserve pool and enforces the mint/burn lifecycle.

**Deposit** — transfer a supported stablecoin in, receive PUSD minus an optional haircut. Haircut accrues in-contract until swept to treasury.

**Redeem** — burn PUSD, receive stablecoins. Three modes, chosen automatically:

| Mode | Condition | Fee |
|------|-----------|-----|
| **Preferred** | Requested token has sufficient liquidity and no emergency tokens exist | `baseFee + preferredFee` |
| **Basket** | Preferred unavailable and `allowBasket = true` | `baseFee` per leg |
| **Emergency** | Any token is in `EMERGENCY_REDEEM` status with liquidity | `baseFee` per leg |

**Token statuses:**

| Status | Deposit | Preferred | Basket | Emergency drain |
|--------|---------|-----------|--------|-----------------|
| `ENABLED` | yes | yes | yes | no |
| `REDEEM_ONLY` | no | yes | yes | no |
| `EMERGENCY_REDEEM` | no | no | no | yes |
| `REMOVED` | no | no | no | no |

**Fees** — `baseFee` (≤100 bps, applies to all redemptions) and a dynamic `preferredFee` (between `preferredFeeMin` and `preferredFeeMax`, both ≤200 bps). The preferred fee scales inversely with the token's share of total reserve liquidity: ≥50% share → `preferredFeeMin`; ≤10% share → `preferredFeeMax`; linear interpolation in between.

**Surplus** — redemption fees (`accruedFees`) and deposit haircut (`accruedHaircut`) accumulate in the contract. They are excluded from available liquidity and transferred to treasury only via `sweepAllSurplus()`.

**Rebalance** — admin-only operation that swaps one reserve token for another at exact 1:1 PUSD value, without touching surplus.

## Key invariants

1. `totalSupply(PUSD)` equals the sum of available (non-surplus) stablecoin reserves normalized to 6 decimals.
2. `_getAvailableLiquidity(token)` always subtracts `accruedFees + accruedHaircut` from raw balance.
3. All internal accounting uses 6-decimal PUSD units; `_normalizeDecimalsToPUSD` / `_convertFromPUSD` handle the conversion.
4. Once any `EMERGENCY_REDEEM` token holds liquidity, all redemptions route through `_executeEmergencyRedeem`.

## Development

**Prerequisites:** [Foundry](https://getfoundry.sh/)

```bash
# Install dependencies
forge install

# Build
forge build

# Run all tests
forge test

# Run tests with traces
forge test -vvv

# Run a specific test file
forge test --match-path test/PUSDManager.t.sol -vvv

# Run a single test
forge test --match-test test_deposit_withHaircut_mintsLessPUSD -vvv

# Gas report
forge test --gas-report

# Coverage
forge coverage

# Format
forge fmt

# Static analysis (requires slither)
slither .
```

## Deployment

Both contracts are deployed as UUPS proxies via `ERC1967Proxy`. After deploying, grant `MINTER_ROLE` and `BURNER_ROLE` on `PUSD` to the `PUSDManager` address.

```solidity
PUSD pusdImpl = new PUSD();
ERC1967Proxy pusdProxy = new ERC1967Proxy(
    address(pusdImpl),
    abi.encodeCall(PUSD.initialize, (admin))
);

PUSDManager managerImpl = new PUSDManager();
ERC1967Proxy managerProxy = new ERC1967Proxy(
    address(managerImpl),
    abi.encodeCall(PUSDManager.initialize, (address(pusdProxy), admin))
);

PUSD(address(pusdProxy)).grantRole(MINTER_ROLE, address(managerProxy));
PUSD(address(pusdProxy)).grantRole(BURNER_ROLE, address(managerProxy));
```
