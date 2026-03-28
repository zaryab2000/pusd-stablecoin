// SPDX-License-Identifier: MIT
pragma solidity 0.8.22;

/// @title PUSDTypes
/// @notice Shared types used across the PUSD protocol contracts
library PUSDTypes {
    /// @notice Lifecycle status of a reserve token in the PUSDManager
    /// @dev Status transitions control which operations a token participates in.
    ///      Tokens are never deleted from storage; only their status changes.
    enum TokenStatus {
        /// @dev Token is fully deactivated. Cannot deposit or redeem in any mode.
        REMOVED,
        /// @dev Normal operating state. Accepts deposits and participates in all redemption modes.
        ENABLED,
        /// @dev Deposit disabled. Token still participates in preferred and basket redemptions.
        REDEEM_ONLY,
        /// @dev Deposit disabled. Forces proportional emergency drain alongside the preferred asset.
        ///      While any EMERGENCY_REDEEM token holds available liquidity, all redemptions route
        ///      through the emergency path.
        EMERGENCY_REDEEM
    }

    /// @notice Metadata and configuration for a supported reserve token
    struct TokenInfo {
        /// @dev True once the token has been registered via addSupportedToken.
        bool exists;
        /// @dev Current lifecycle status (see TokenStatus).
        TokenStatus status;
        /// @dev Native decimals of the ERC-20 token (1–18).
        uint8 decimals;
        /// @dev Haircut applied to deposits in basis points (0–4000, i.e. 0–40%).
        ///      The haircut portion accrues as surplus and is excluded from PUSD minting.
        uint16 surplusHaircutBps;
        /// @dev Human-readable name for the token (e.g. "USD Coin").
        string name;
        /// @dev Chain namespace identifier indicating which chain the token originates from.
        string chainNamespace;
    }
}
