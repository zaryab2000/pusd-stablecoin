// SPDX-License-Identifier: MIT
pragma solidity 0.8.22;

/// @title IPUSD
/// @notice Interface for the Push USD (PUSD) upgradeable ERC-20 stablecoin
interface IPUSD {
    // ─────────────────────────────────────────────
    // Functions
    // ─────────────────────────────────────────────

    /// @notice Initializes the PUSD proxy. Can only be called once.
    /// @param admin Address that receives DEFAULT_ADMIN_ROLE and UPGRADER_ROLE
    function initialize(address admin) external;

    /// @notice Returns the number of decimals used by PUSD
    /// @dev Always returns 6, matching USDC/USDT precision
    /// @return decimals_ The token decimal count
    function decimals() external view returns (uint8 decimals_);

    /// @notice Mints PUSD to a recipient
    /// @dev Caller must hold MINTER_ROLE. Reverts if `to` is the zero address or `amount` is zero.
    /// @param to Recipient address
    /// @param amount Amount to mint in PUSD units (6 decimals)
    function mint(address to, uint256 amount) external;

    /// @notice Burns PUSD from an address
    /// @dev Caller must hold BURNER_ROLE. Reverts if `from` is the zero address, `amount` is zero,
    ///      or `from` has insufficient balance.
    /// @param from Address to burn from
    /// @param amount Amount to burn in PUSD units (6 decimals)
    function burn(address from, uint256 amount) external;
}
