# PUSD Stablecoin

## Project description

PUSD (Push USD) is an upgradeable stablecoin system on Push Chain. Users deposit supported stablecoins (USDT, USDC, and others across chains) to mint PUSD 1:1, and redeem PUSD to withdraw their underlying assets. The system supports multiple redemption strategies: single preferred asset, proportional basket, and emergency drain.

## Foundry commands

```bash
# Build contracts
forge build

# Run all tests
forge test

# Run tests with verbosity
forge test -vvv

# Run a specific test file
forge test --match-path test/PUSD.t.sol -vvv
forge test --match-path test/PUSDManager.t.sol -vvv

# Run a specific test
forge test --match-test test_deposit_withHaircut_mintsLessPUSD -vvv

# Gas report
forge test --gas-report

# Format contracts
forge fmt

# Static analysis (requires slither installed)
slither .

# Coverage
forge coverage
```

## Contract overview

### `src/PUSD.sol`

Upgradeable ERC20 token (UUPS) representing Push USD with 6 decimals.

- Only addresses with `MINTER_ROLE` can mint tokens.
- Only addresses with `BURNER_ROLE` can burn tokens.
- Only addresses with `UPGRADER_ROLE` can upgrade the implementation.
- `DEFAULT_ADMIN_ROLE` manages role assignment.

### `src/PUSDManager.sol`

Upgradeable contract (UUPS) that manages the reserve backing PUSD.

Holds a pool of supported stablecoins and enforces the mint/burn lifecycle:

- `deposit(token, amount)` — transfer stablecoins in, mint PUSD out (minus any haircut).
- `redeem(pusdAmount, preferredAsset, allowBasket)` — burn PUSD, receive stablecoins:
  - **Preferred**: if preferred asset has sufficient liquidity and no emergency tokens exist.
  - **Basket**: proportional distribution across all non-removed tokens.
  - **Emergency**: when at least one token is in `EMERGENCY_REDEEM` status; forces proportional drain of preferred + emergency tokens only.
- `rebalance(tokenIn, amountIn, tokenOut, amountOut)` — admin-only swap to rebalance reserves.
- `sweepAllSurplus()` — admin-only transfer of accrued fees + haircut to treasury.

**Token statuses:**

| Status           | Deposit | Preferred Redeem | Basket | Emergency drain |
|------------------|---------|------------------|--------|-----------------|
| `ENABLED`        | yes     | yes              | yes    | no              |
| `REDEEM_ONLY`    | no      | yes              | yes    | no              |
| `EMERGENCY_REDEEM` | no    | no               | no     | yes             |
| `REMOVED`        | no      | no               | no     | no              |

## Key invariants

1. **Supply conservation**: `totalSupply(PUSD)` always equals the sum of available (non-surplus) stablecoin reserves normalized to 6 decimals.
2. **No haircut double-spend**: `_getAvailableLiquidity()` subtracts accrued fees and haircut from the raw balance; rebalance and redemptions operate only on available liquidity.
3. **Decimal normalization**: all amounts are normalized to 6 decimals (PUSD precision) for accounting; conversion back respects token-specific decimals.
4. **Preferred fee bounds**: preferred fee ∈ `[preferredFeeMin, preferredFeeMax]`; both ≤ 200 bps. Base fee ≤ 100 bps.
5. **Haircut bounds**: `surplusHaircutBps` ≤ 4000 (40%).
6. **Emergency isolation**: once any `EMERGENCY_REDEEM` token has liquidity, all redemptions go through `_executeEmergencyRedeem`, preventing single-asset full redemption.
