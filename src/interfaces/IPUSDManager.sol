// SPDX-License-Identifier: MIT
pragma solidity 0.8.22;

import {PUSDTypes} from "./PUSDTypes.sol";

/// @title IPUSDManager
/// @notice Interface for the PUSDManager reserve pool contract
interface IPUSDManager {
    // ─────────────────────────────────────────────
    // Admin functions
    // ─────────────────────────────────────────────

    /// @notice Initializes the PUSDManager proxy. Can only be called once.
    /// @param _pusd Address of the PUSD token proxy
    /// @param admin Address that receives DEFAULT_ADMIN_ROLE, ADMIN_ROLE, and UPGRADER_ROLE
    function initialize(address _pusd, address admin) external;

    /// @notice Registers a new reserve token. New tokens start with ENABLED status and zero haircut.
    /// @dev Reverts if the token is already registered or has invalid decimals.
    /// @param token ERC-20 token address
    /// @param name Human-readable token name
    /// @param chainNamespace Origin chain namespace identifier
    /// @param decimals Native decimals of the token (1–18)
    function addSupportedToken(address token, string memory name, string memory chainNamespace, uint8 decimals)
        external;

    /// @notice Changes the lifecycle status of a registered reserve token
    /// @dev Reverts if the token does not exist or the status is unchanged.
    /// @param token ERC-20 token address
    /// @param newStatus New TokenStatus to assign
    function setTokenStatus(address token, PUSDTypes.TokenStatus newStatus) external;

    /// @notice Sets the treasury address that receives swept surplus
    /// @param newTreasuryReserve Non-zero treasury address
    function setTreasuryReserve(address newTreasuryReserve) external;

    /// @notice Sets the flat base fee charged on all redemptions
    /// @param newBaseFee Fee in basis points (max 100 = 1%)
    function setBaseFee(uint256 newBaseFee) external;

    /// @notice Sets the dynamic preferred-asset fee range
    /// @dev Fee is interpolated between min and max based on the token's share of total reserve liquidity.
    /// @param newMin Minimum preferred fee in basis points
    /// @param newMax Maximum preferred fee in basis points (max 200 = 2%)
    function setPreferredFeeRange(uint256 newMin, uint256 newMax) external;

    /// @notice Sets the deposit haircut rate for a specific token
    /// @param token Reserve token address
    /// @param newBps Haircut in basis points (max 4000 = 40%)
    function setSurplusHaircutBps(address token, uint16 newBps) external;

    /// @notice Transfers all accrued fees and haircut surplus to the treasury for every token
    /// @dev Reverts if no treasury is set or no surplus exists across any token.
    function sweepAllSurplus() external;

    /// @notice Swaps one reserve token for another at exact 1:1 PUSD value, without touching surplus
    /// @dev Admin supplies tokenIn and receives tokenOut. Both tokens must be non-REMOVED.
    ///      Reverts if the PUSD-normalised values of amountIn and amountOut are not equal, or if
    ///      the swap would consume reserved surplus.
    /// @param tokenIn Token the admin is supplying to the contract
    /// @param amountIn Amount of tokenIn (in token's native decimals)
    /// @param tokenOut Token the admin is withdrawing from the contract
    /// @param amountOut Amount of tokenOut (in token's native decimals)
    function rebalance(address tokenIn, uint256 amountIn, address tokenOut, uint256 amountOut) external;

    // ─────────────────────────────────────────────
    // User functions
    // ─────────────────────────────────────────────

    /// @notice Deposits a supported stablecoin and mints PUSD to the caller
    /// @dev Token must have ENABLED status. A haircut (if configured) is retained as surplus.
    ///      PUSD is minted for the net amount after haircut, normalized to 6 decimals.
    /// @param token ERC-20 reserve token to deposit
    /// @param amount Amount to deposit in the token's native decimals
    function deposit(address token, uint256 amount) external;

    /// @notice Burns PUSD and returns stablecoins to the caller
    /// @dev Redemption mode is selected automatically:
    ///      1. Preferred — if preferredAsset has sufficient liquidity and no emergency tokens exist.
    ///         Charges baseFee + dynamic preferredFee.
    ///      2. Emergency — if any EMERGENCY_REDEEM token has liquidity. Distributes proportionally
    ///         across preferredAsset and all emergency tokens. Charges baseFee per leg.
    ///      3. Basket — if preferred is unavailable and allowBasket is true. Distributes
    ///         proportionally across all non-REMOVED tokens. Charges baseFee per leg.
    /// @param pusdAmount Amount of PUSD to burn (6 decimals)
    /// @param preferredAsset Desired output token; must be ENABLED, REDEEM_ONLY, or EMERGENCY_REDEEM
    /// @param allowBasket If true, falls back to basket redemption when preferred is unavailable
    function redeem(uint256 pusdAmount, address preferredAsset, bool allowBasket) external;

    // ─────────────────────────────────────────────
    // View functions
    // ─────────────────────────────────────────────

    /// @notice Returns the total number of registered tokens (including REMOVED ones)
    /// @return count Total token count
    function getSupportedTokensCount() external view returns (uint256 count);

    /// @notice Returns the token address at a given index in the registration order
    /// @param index Zero-based index (must be < tokenCount)
    /// @return token Token address at that index
    function getSupportedTokenAt(uint256 index) external view returns (address token);

    /// @notice Returns whether a token is in an active (non-REMOVED) state
    /// @param token ERC-20 token address
    /// @return supported True if status is ENABLED, REDEEM_ONLY, or EMERGENCY_REDEEM
    function isTokenSupported(address token) external view returns (bool supported);

    /// @notice Returns the current lifecycle status of a token
    /// @param token ERC-20 token address
    /// @return status Current TokenStatus
    function getTokenStatus(address token) external view returns (PUSDTypes.TokenStatus status);

    /// @notice Returns the full metadata and configuration for a token
    /// @param token ERC-20 token address
    /// @return info TokenInfo struct
    function getTokenInfo(address token) external view returns (PUSDTypes.TokenInfo memory info);

    /// @notice Returns the redemption fees accrued for a token that have not yet been swept
    /// @param token ERC-20 token address
    /// @return amount Accrued fee amount in the token's native decimals
    function getAccruedFees(address token) external view returns (uint256 amount);

    /// @notice Returns the deposit haircut accrued for a token that has not yet been swept
    /// @param token ERC-20 token address
    /// @return amount Accrued haircut amount in the token's native decimals
    function getAccruedHaircut(address token) external view returns (uint256 amount);

    /// @notice Returns the total surplus (fees + haircut) accrued for a token
    /// @param token ERC-20 token address
    /// @return amount Total surplus in the token's native decimals
    function getAccruedSurplus(address token) external view returns (uint256 amount);

    /// @notice Returns the cumulative redemption fees swept to treasury for a token
    /// @param token ERC-20 token address
    /// @return amount Total fees swept historically
    function getSweptFees(address token) external view returns (uint256 amount);

    /// @notice Returns the cumulative deposit haircut swept to treasury for a token
    /// @param token ERC-20 token address
    /// @return amount Total haircut swept historically
    function getSweptHaircut(address token) external view returns (uint256 amount);

    /// @notice Returns the cumulative total surplus (fees + haircut) swept to treasury for a token
    /// @param token ERC-20 token address
    /// @return amount Total surplus swept historically
    function getTotalSwept(address token) external view returns (uint256 amount);

    /// @notice Returns a full surplus breakdown for a token
    /// @param token ERC-20 token address
    /// @return accruedFee Current unswept redemption fees
    /// @return accruedHaircutAmount Current unswept deposit haircut
    /// @return sweptFee Cumulative redemption fees swept to treasury
    /// @return sweptHaircutAmount Cumulative deposit haircut swept to treasury
    function getSurplusBreakdown(address token)
        external
        view
        returns (uint256 accruedFee, uint256 accruedHaircutAmount, uint256 sweptFee, uint256 sweptHaircutAmount);
}
