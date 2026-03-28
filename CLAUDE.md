# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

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

## Architecture and data flow

Both contracts are deployed as UUPS proxies using `ERC1967Proxy`. The deploy pattern used in tests is the canonical pattern:

```solidity
SomeImpl impl = new SomeImpl();
ERC1967Proxy proxy = new ERC1967Proxy(address(impl), abi.encodeCall(SomeImpl.initialize, (args)));
SomeImpl instance = SomeImpl(address(proxy));
```

`PUSDManager` holds custody of all reserve tokens and is granted `MINTER_ROLE` + `BURNER_ROLE` on `PUSD`. It never holds PUSD itself — it mints directly to users on deposit and burns from users on redeem.

**Surplus accounting** — fees (redemption) and haircut (deposit) are tracked in `accruedFees[token]` and `accruedHaircut[token]`. They sit in the contract balance but are excluded from available liquidity via `_getAvailableLiquidity()`. They are transferred to treasury only when `sweepAllSurplus()` is called.

**Preferred fee** (`_calculatePreferredFee`) is dynamically priced: tokens with ≥50% of total reserve liquidity pay `preferredFeeMin`; tokens with ≤10% pay `preferredFeeMax`; linear interpolation in between.

**Token list** uses a `tokenList[index] → address` mapping plus `tokenIndex[address] → index` for O(1) lookup. Tokens are never removed from the list — only their `status` changes. `tokenCount` is append-only.

**Decimal handling** — `_normalizeDecimalsToPUSD` converts any token amount to 6-decimal PUSD units; `_convertFromPUSD` does the reverse. 18-decimal tokens (DAI) are downscaled on deposit and upscaled on redemption.

## Key invariants

1. **Supply conservation**: `totalSupply(PUSD)` always equals the sum of available (non-surplus) stablecoin reserves normalized to 6 decimals.
2. **No haircut double-spend**: `_getAvailableLiquidity()` subtracts accrued fees and haircut from the raw balance; rebalance and redemptions operate only on available liquidity.
3. **Decimal normalization**: all amounts are normalized to 6 decimals (PUSD precision) for accounting; conversion back respects token-specific decimals.
4. **Preferred fee bounds**: preferred fee ∈ `[preferredFeeMin, preferredFeeMax]`; both ≤ 200 bps. Base fee ≤ 100 bps.
5. **Haircut bounds**: `surplusHaircutBps` ≤ 4000 (40%).
6. **Emergency isolation**: once any `EMERGENCY_REDEEM` token has liquidity, all redemptions go through `_executeEmergencyRedeem`, preventing single-asset full redemption.

## Test setup

Tests use `makeAddr("label")` for named actors (`admin`, `user`, `user2`, `attacker`, `treasury`). Mock tokens (`MockERC20` at `test/mocks/MockERC20.sol`) support arbitrary decimals — tests use 6-decimal USDC/USDT and 18-decimal DAI to exercise decimal normalization paths. After deploying both proxies in `setUp`, grant `MINTER_ROLE` and `BURNER_ROLE` to the manager before any deposit/redeem calls.

## Compiler and dependency notes

- Pinned to `solc 0.8.22`, optimizer enabled at 200 runs.
- OZ upgradeable contracts are remapped from `lib/openzeppelin-contracts-upgradeable/contracts/`.
- Non-upgradeable OZ utilities (e.g. `SafeERC20`, `IERC20`) are remapped from the nested `lib/openzeppelin-contracts-upgradeable/lib/openzeppelin-contracts/contracts/`.
