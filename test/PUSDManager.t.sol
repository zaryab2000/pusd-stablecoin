// SPDX-License-Identifier: MIT
pragma solidity 0.8.22;

import "forge-std/Test.sol";
import "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import "src/PUSD.sol";
import "src/PUSDManager.sol";
import "src/interfaces/PUSDTypes.sol";
import "test/mocks/MockERC20.sol";

contract PUSDManagerTest is Test {
    PUSD public pusd;
    PUSDManager public manager;

    MockERC20 public usdc; // 6 decimals
    MockERC20 public usdt; // 6 decimals
    MockERC20 public dai; // 18 decimals

    address public admin = makeAddr("admin");
    address public user = makeAddr("user");
    address public user2 = makeAddr("user2");
    address public attacker = makeAddr("attacker");
    address public treasury = makeAddr("treasury");

    uint256 constant ONE_USDC = 1e6;
    uint256 constant ONE_DAI = 1e18;

    function setUp() public {
        // Deploy PUSD proxy
        PUSD pusdImpl = new PUSD();
        bytes memory pusdInit = abi.encodeCall(PUSD.initialize, (admin));
        ERC1967Proxy pusdProxy = new ERC1967Proxy(address(pusdImpl), pusdInit);
        pusd = PUSD(address(pusdProxy));

        // Deploy PUSDManager proxy
        PUSDManager managerImpl = new PUSDManager();
        bytes memory managerInit = abi.encodeCall(PUSDManager.initialize, (address(pusd), admin));
        ERC1967Proxy managerProxy = new ERC1967Proxy(address(managerImpl), managerInit);
        manager = PUSDManager(address(managerProxy));

        // Grant manager MINTER and BURNER roles on PUSD
        vm.startPrank(admin);
        pusd.grantRole(pusd.MINTER_ROLE(), address(manager));
        pusd.grantRole(pusd.BURNER_ROLE(), address(manager));
        vm.stopPrank();

        // Deploy mock tokens
        usdc = new MockERC20("USD Coin", "USDC", 6);
        usdt = new MockERC20("Tether USD", "USDT", 6);
        dai = new MockERC20("Dai Stablecoin", "DAI", 18);
    }

    // ─────────────────────────────────────────────
    // Initialization
    // ─────────────────────────────────────────────

    function test_initialize_pusdAddress() public view {
        assertEq(address(manager.pusd()), address(pusd));
    }

    function test_initialize_adminHasAdminRole() public view {
        assertTrue(manager.hasRole(manager.ADMIN_ROLE(), admin));
    }

    function test_initialize_adminHasDefaultAdminRole() public view {
        assertTrue(manager.hasRole(manager.DEFAULT_ADMIN_ROLE(), admin));
    }

    function test_initialize_adminHasUpgraderRole() public view {
        assertTrue(manager.hasRole(manager.UPGRADER_ROLE(), admin));
    }

    function test_initialize_tokenCountIsZero() public view {
        assertEq(manager.tokenCount(), 0);
    }

    function test_initialize_revertsZeroPusdAddress() public {
        PUSDManager impl = new PUSDManager();
        bytes memory initData = abi.encodeCall(PUSDManager.initialize, (address(0), admin));
        vm.expectRevert();
        new ERC1967Proxy(address(impl), initData);
    }

    function test_initialize_revertsZeroAdminAddress() public {
        PUSDManager impl = new PUSDManager();
        bytes memory initData = abi.encodeCall(PUSDManager.initialize, (address(pusd), address(0)));
        vm.expectRevert();
        new ERC1967Proxy(address(impl), initData);
    }

    function test_initialize_cannotReinitialize() public {
        vm.expectRevert();
        manager.initialize(address(pusd), admin);
    }

    // ─────────────────────────────────────────────
    // addSupportedToken
    // ─────────────────────────────────────────────

    function test_addSupportedToken_addsToken() public {
        vm.prank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);

        assertEq(manager.tokenCount(), 1);
        assertEq(manager.getSupportedTokenAt(0), address(usdc));
    }

    function test_addSupportedToken_tokenInfoStored() public {
        vm.prank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);

        PUSDTypes.TokenInfo memory info = manager.getTokenInfo(address(usdc));
        assertTrue(info.exists);
        assertEq(uint8(info.status), uint8(PUSDTypes.TokenStatus.ENABLED));
        assertEq(info.decimals, 6);
        assertEq(info.surplusHaircutBps, 0);
        assertEq(info.name, "USD Coin");
        assertEq(info.chainNamespace, "eip155:1");
    }

    function test_addSupportedToken_emitsEvent() public {
        vm.expectEmit(true, false, false, true);
        emit PUSDManager.TokenAdded(address(usdc), "USD Coin", "eip155:1", 6);
        vm.prank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
    }

    function test_addSupportedToken_multipleTokens() public {
        vm.startPrank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
        manager.addSupportedToken(address(usdt), "Tether USD", "eip155:1", 6);
        manager.addSupportedToken(address(dai), "Dai", "eip155:1", 18);
        vm.stopPrank();

        assertEq(manager.tokenCount(), 3);
    }

    function test_addSupportedToken_revertsZeroAddress() public {
        vm.expectRevert("PUSDManager: token address cannot be zero");
        vm.prank(admin);
        manager.addSupportedToken(address(0), "Test", "eip155:1", 6);
    }

    function test_addSupportedToken_reverseDuplicateToken() public {
        vm.startPrank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
        vm.expectRevert("PUSDManager: token already added");
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
        vm.stopPrank();
    }

    function test_addSupportedToken_revertsInvalidDecimalsZero() public {
        vm.expectRevert("PUSDManager: invalid decimals");
        vm.prank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 0);
    }

    function test_addSupportedToken_revertsInvalidDecimalsAbove18() public {
        vm.expectRevert("PUSDManager: invalid decimals");
        vm.prank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 19);
    }

    function test_addSupportedToken_revertsIfNotAdmin() public {
        vm.expectRevert();
        vm.prank(attacker);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
    }

    function test_isTokenSupported_trueForEnabledToken() public {
        vm.prank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
        assertTrue(manager.isTokenSupported(address(usdc)));
    }

    function test_isTokenSupported_falseForNonexistentToken() public view {
        assertFalse(manager.isTokenSupported(address(usdc)));
    }

    // ─────────────────────────────────────────────
    // setTokenStatus
    // ─────────────────────────────────────────────

    function test_setTokenStatus_changesStatus() public {
        vm.startPrank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
        manager.setTokenStatus(address(usdc), PUSDTypes.TokenStatus.REDEEM_ONLY);
        vm.stopPrank();

        assertEq(uint8(manager.getTokenStatus(address(usdc))), uint8(PUSDTypes.TokenStatus.REDEEM_ONLY));
    }

    function test_setTokenStatus_emitsEvent() public {
        vm.prank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);

        vm.expectEmit(true, false, false, true);
        emit PUSDManager.TokenStatusChanged(
            address(usdc), PUSDTypes.TokenStatus.ENABLED, PUSDTypes.TokenStatus.REMOVED
        );
        vm.prank(admin);
        manager.setTokenStatus(address(usdc), PUSDTypes.TokenStatus.REMOVED);
    }

    function test_setTokenStatus_revertsForNonexistentToken() public {
        vm.expectRevert("PUSDManager: token not added");
        vm.prank(admin);
        manager.setTokenStatus(address(usdc), PUSDTypes.TokenStatus.REMOVED);
    }

    function test_setTokenStatus_revertsIfStatusUnchanged() public {
        vm.startPrank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
        vm.expectRevert("PUSDManager: status unchanged");
        manager.setTokenStatus(address(usdc), PUSDTypes.TokenStatus.ENABLED);
        vm.stopPrank();
    }

    function test_setTokenStatus_revertsIfNotAdmin() public {
        vm.prank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);

        vm.expectRevert();
        vm.prank(attacker);
        manager.setTokenStatus(address(usdc), PUSDTypes.TokenStatus.REMOVED);
    }

    function test_isTokenSupported_falseForRemovedToken() public {
        vm.startPrank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
        manager.setTokenStatus(address(usdc), PUSDTypes.TokenStatus.REMOVED);
        vm.stopPrank();

        assertFalse(manager.isTokenSupported(address(usdc)));
    }

    function test_isTokenSupported_trueForRedeemOnlyToken() public {
        vm.startPrank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
        manager.setTokenStatus(address(usdc), PUSDTypes.TokenStatus.REDEEM_ONLY);
        vm.stopPrank();

        assertTrue(manager.isTokenSupported(address(usdc)));
    }

    // ─────────────────────────────────────────────
    // Admin setters
    // ─────────────────────────────────────────────

    function test_setTreasuryReserve_setsAddress() public {
        vm.prank(admin);
        manager.setTreasuryReserve(treasury);
        assertEq(manager.treasuryReserve(), treasury);
    }

    function test_setTreasuryReserve_emitsEvent() public {
        vm.expectEmit(true, true, false, false);
        emit PUSDManager.TreasuryReserveUpdated(address(0), treasury);
        vm.prank(admin);
        manager.setTreasuryReserve(treasury);
    }

    function test_setTreasuryReserve_revertsZeroAddress() public {
        vm.expectRevert("PUSDManager: treasury reserve cannot be zero address");
        vm.prank(admin);
        manager.setTreasuryReserve(address(0));
    }

    function test_setTreasuryReserve_revertsIfNotAdmin() public {
        vm.expectRevert();
        vm.prank(attacker);
        manager.setTreasuryReserve(treasury);
    }

    function test_setBaseFee_setsFee() public {
        vm.prank(admin);
        manager.setBaseFee(10);
        assertEq(manager.baseFee(), 10);
    }

    function test_setBaseFee_revertsAboveMax() public {
        vm.expectRevert("PUSDManager: base fee too high");
        vm.prank(admin);
        manager.setBaseFee(101);
    }

    function test_setPreferredFeeRange_setsRange() public {
        vm.prank(admin);
        manager.setPreferredFeeRange(5, 50);
        assertEq(manager.preferredFeeMin(), 5);
        assertEq(manager.preferredFeeMax(), 50);
    }

    function test_setPreferredFeeRange_revertsMinGreaterThanMax() public {
        vm.expectRevert("PUSDManager: min must be <= max");
        vm.prank(admin);
        manager.setPreferredFeeRange(50, 10);
    }

    function test_setPreferredFeeRange_revertsAboveMax() public {
        vm.expectRevert("PUSDManager: max fee too high");
        vm.prank(admin);
        manager.setPreferredFeeRange(0, 201);
    }

    function test_setSurplusHaircutBps_setsBps() public {
        vm.prank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
        vm.prank(admin);
        manager.setSurplusHaircutBps(address(usdc), 100);

        PUSDTypes.TokenInfo memory info = manager.getTokenInfo(address(usdc));
        assertEq(info.surplusHaircutBps, 100);
    }

    function test_setSurplusHaircutBps_revertsAbove4000() public {
        vm.prank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);

        vm.expectRevert("PUSDManager: haircut too high");
        vm.prank(admin);
        manager.setSurplusHaircutBps(address(usdc), 4001);
    }

    // ─────────────────────────────────────────────
    // Deposit - happy path
    // ─────────────────────────────────────────────

    function _addUSDC() internal {
        vm.prank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
    }

    function _mintAndApprove(address token, address to, uint256 amount) internal {
        MockERC20(token).mint(to, amount);
        vm.prank(to);
        MockERC20(token).approve(address(manager), amount);
    }

    function test_deposit_mintsCorrectPUSD() public {
        _addUSDC();
        _mintAndApprove(address(usdc), user, 100 * ONE_USDC);

        vm.prank(user);
        manager.deposit(address(usdc), 100 * ONE_USDC);

        assertEq(pusd.balanceOf(user), 100 * ONE_USDC);
    }

    function test_deposit_transfersTokenToManager() public {
        _addUSDC();
        _mintAndApprove(address(usdc), user, 100 * ONE_USDC);

        vm.prank(user);
        manager.deposit(address(usdc), 100 * ONE_USDC);

        assertEq(usdc.balanceOf(address(manager)), 100 * ONE_USDC);
        assertEq(usdc.balanceOf(user), 0);
    }

    function test_deposit_emitsDepositedEvent() public {
        _addUSDC();
        _mintAndApprove(address(usdc), user, 100 * ONE_USDC);

        vm.expectEmit(true, true, false, true);
        emit PUSDManager.Deposited(user, address(usdc), 100 * ONE_USDC, 100 * ONE_USDC, 0);
        vm.prank(user);
        manager.deposit(address(usdc), 100 * ONE_USDC);
    }

    function test_deposit_with18DecimalToken() public {
        vm.prank(admin);
        manager.addSupportedToken(address(dai), "Dai", "eip155:1", 18);

        _mintAndApprove(address(dai), user, 100 * ONE_DAI);

        vm.prank(user);
        manager.deposit(address(dai), 100 * ONE_DAI);

        // 100 DAI (18 decimals) should mint 100 PUSD (6 decimals)
        assertEq(pusd.balanceOf(user), 100 * ONE_USDC);
    }

    function test_deposit_fuzz(uint256 amount) public {
        amount = bound(amount, 1, 1e15); // reasonable range for 6-decimal stablecoin
        _addUSDC();
        _mintAndApprove(address(usdc), user, amount);

        vm.prank(user);
        manager.deposit(address(usdc), amount);

        assertEq(pusd.balanceOf(user), amount);
    }

    // ─────────────────────────────────────────────
    // Deposit - haircut
    // ─────────────────────────────────────────────

    function test_deposit_withHaircut_mintsLessPUSD() public {
        _addUSDC();
        vm.prank(admin);
        manager.setSurplusHaircutBps(address(usdc), 100); // 1% haircut

        _mintAndApprove(address(usdc), user, 1000 * ONE_USDC);

        vm.prank(user);
        manager.deposit(address(usdc), 1000 * ONE_USDC);

        // 1% haircut: 10 USDC taken, 990 USDC net -> 990 PUSD minted
        assertEq(pusd.balanceOf(user), 990 * ONE_USDC);
    }

    function test_deposit_withHaircut_accruesToManager() public {
        _addUSDC();
        vm.prank(admin);
        manager.setSurplusHaircutBps(address(usdc), 100); // 1%

        _mintAndApprove(address(usdc), user, 1000 * ONE_USDC);

        vm.prank(user);
        manager.deposit(address(usdc), 1000 * ONE_USDC);

        assertEq(manager.getAccruedHaircut(address(usdc)), 10 * ONE_USDC);
    }

    function test_deposit_withHaircut_haircutExcludedFromAvailableLiquidity() public {
        _addUSDC();
        vm.prank(admin);
        manager.setSurplusHaircutBps(address(usdc), 1000); // 10%

        _mintAndApprove(address(usdc), user, 100 * ONE_USDC);

        vm.prank(user);
        manager.deposit(address(usdc), 100 * ONE_USDC);

        // Available liquidity = 100 - 10 = 90 USDC
        // Total balance = 100, but 10 is reserved as haircut
        assertEq(usdc.balanceOf(address(manager)), 100 * ONE_USDC);
        assertEq(manager.getAccruedHaircut(address(usdc)), 10 * ONE_USDC);
    }

    // ─────────────────────────────────────────────
    // Deposit - reverts
    // ─────────────────────────────────────────────

    function test_deposit_revertsForDisabledToken() public {
        _addUSDC();
        vm.prank(admin);
        manager.setTokenStatus(address(usdc), PUSDTypes.TokenStatus.REDEEM_ONLY);

        _mintAndApprove(address(usdc), user, 100 * ONE_USDC);

        vm.expectRevert("PUSDManager: token not enabled for deposits");
        vm.prank(user);
        manager.deposit(address(usdc), 100 * ONE_USDC);
    }

    function test_deposit_revertsForRemovedToken() public {
        _addUSDC();
        vm.prank(admin);
        manager.setTokenStatus(address(usdc), PUSDTypes.TokenStatus.REMOVED);

        _mintAndApprove(address(usdc), user, 100 * ONE_USDC);

        vm.expectRevert("PUSDManager: token not enabled for deposits");
        vm.prank(user);
        manager.deposit(address(usdc), 100 * ONE_USDC);
    }

    function test_deposit_revertsForEmergencyToken() public {
        _addUSDC();
        vm.prank(admin);
        manager.setTokenStatus(address(usdc), PUSDTypes.TokenStatus.EMERGENCY_REDEEM);

        _mintAndApprove(address(usdc), user, 100 * ONE_USDC);

        vm.expectRevert("PUSDManager: token not enabled for deposits");
        vm.prank(user);
        manager.deposit(address(usdc), 100 * ONE_USDC);
    }

    function test_deposit_revertsZeroAmount() public {
        _addUSDC();

        vm.expectRevert("PUSDManager: amount must be greater than 0");
        vm.prank(user);
        manager.deposit(address(usdc), 0);
    }

    function test_deposit_revertsForNonexistentToken() public {
        _mintAndApprove(address(usdc), user, 100 * ONE_USDC);

        vm.expectRevert("PUSDManager: token not enabled for deposits");
        vm.prank(user);
        manager.deposit(address(usdc), 100 * ONE_USDC);
    }

    // ─────────────────────────────────────────────
    // Redeem - preferred asset
    // ─────────────────────────────────────────────

    function _setupDeposit(address token, address depositor, uint256 amount) internal {
        MockERC20(token).mint(depositor, amount);
        vm.prank(depositor);
        MockERC20(token).approve(address(manager), amount);
        vm.prank(depositor);
        manager.deposit(token, amount);
    }

    function test_redeem_preferredAsset_happyPath() public {
        _addUSDC();
        _setupDeposit(address(usdc), user, 1000 * ONE_USDC);

        vm.prank(user);
        pusd.approve(address(manager), 500 * ONE_USDC);
        vm.prank(user);
        manager.redeem(500 * ONE_USDC, address(usdc), false);

        assertEq(pusd.balanceOf(user), 500 * ONE_USDC);
        assertEq(usdc.balanceOf(user), 500 * ONE_USDC);
    }

    function test_redeem_preferredAsset_burnsPUSD() public {
        _addUSDC();
        _setupDeposit(address(usdc), user, 1000 * ONE_USDC);

        uint256 supplyBefore = pusd.totalSupply();

        vm.prank(user);
        manager.redeem(300 * ONE_USDC, address(usdc), false);

        assertEq(pusd.totalSupply(), supplyBefore - 300 * ONE_USDC);
    }

    function test_redeem_preferredAsset_emitsRedeemedEvent() public {
        _addUSDC();
        _setupDeposit(address(usdc), user, 1000 * ONE_USDC);

        vm.expectEmit(true, true, false, false);
        emit PUSDManager.Redeemed(user, address(usdc), 500 * ONE_USDC, 500 * ONE_USDC);
        vm.prank(user);
        manager.redeem(500 * ONE_USDC, address(usdc), false);
    }

    function test_redeem_withBaseFee_chargesFee() public {
        _addUSDC();
        _setupDeposit(address(usdc), user, 1000 * ONE_USDC);

        vm.prank(admin);
        manager.setBaseFee(10); // 0.1%

        vm.prank(user);
        manager.redeem(1000 * ONE_USDC, address(usdc), false);

        // 0.1% fee on 1000 USDC = 1 USDC
        assertEq(usdc.balanceOf(user), 999 * ONE_USDC);
        assertEq(manager.getAccruedFees(address(usdc)), 1 * ONE_USDC);
    }

    function test_redeem_revertsInsufficientPUSDBalance() public {
        _addUSDC();
        _setupDeposit(address(usdc), user, 1000 * ONE_USDC);

        vm.expectRevert("PUSDManager: insufficient PUSD balance");
        vm.prank(user2);
        manager.redeem(100 * ONE_USDC, address(usdc), false);
    }

    function test_redeem_revertsZeroAmount() public {
        _addUSDC();
        _setupDeposit(address(usdc), user, 1000 * ONE_USDC);

        vm.expectRevert("PUSDManager: amount must be greater than 0");
        vm.prank(user);
        manager.redeem(0, address(usdc), false);
    }

    function test_redeem_revertsPreferredUnavailableAndBasketNotAllowed() public {
        _addUSDC();
        _setupDeposit(address(usdc), user, 100 * ONE_USDC);

        // Try to redeem more than available
        // Deposit another 900 from user2 to get PUSD, then try to redeem with preferred
        MockERC20(address(usdc)).mint(user2, 900 * ONE_USDC);
        vm.prank(user2);
        usdc.approve(address(manager), 900 * ONE_USDC);
        vm.prank(user2);
        manager.deposit(address(usdc), 900 * ONE_USDC);

        // Give user additional PUSD so they can try to redeem more than available
        bytes32 minterRole = pusd.MINTER_ROLE();
        vm.prank(admin);
        pusd.grantRole(minterRole, admin);
        vm.prank(admin);
        pusd.mint(user, 5000 * ONE_USDC);

        // Set a second token with no liquidity, try to redeem from it
        vm.prank(admin);
        manager.addSupportedToken(address(usdt), "USDT", "eip155:1", 6);

        vm.expectRevert("PUSDManager: preferred asset unavailable and basket not allowed");
        vm.prank(user);
        manager.redeem(200 * ONE_USDC, address(usdt), false);
    }

    // ─────────────────────────────────────────────
    // Redeem - basket
    // ─────────────────────────────────────────────

    function test_redeem_basket_distributesProportionally() public {
        vm.startPrank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
        manager.addSupportedToken(address(usdt), "USDT", "eip155:1", 6);
        vm.stopPrank();

        // Deposit 500 USDC and 500 USDT from user2 to create liquidity
        MockERC20(address(usdc)).mint(user2, 500 * ONE_USDC);
        vm.prank(user2);
        usdc.approve(address(manager), 500 * ONE_USDC);
        vm.prank(user2);
        manager.deposit(address(usdc), 500 * ONE_USDC);

        MockERC20(address(usdt)).mint(user2, 500 * ONE_USDC);
        vm.prank(user2);
        usdt.approve(address(manager), 500 * ONE_USDC);
        vm.prank(user2);
        manager.deposit(address(usdt), 500 * ONE_USDC);

        // user gets PUSD by depositing
        MockERC20(address(usdc)).mint(user, 200 * ONE_USDC);
        vm.prank(user);
        usdc.approve(address(manager), 200 * ONE_USDC);
        vm.prank(user);
        manager.deposit(address(usdc), 200 * ONE_USDC);

        // User has 200 PUSD, set USDC to redeem only so basket is forced
        vm.prank(admin);
        manager.setTokenStatus(address(usdc), PUSDTypes.TokenStatus.REDEEM_ONLY);

        // Redeem 200 PUSD via basket (both tokens available)
        vm.prank(user);
        manager.redeem(200 * ONE_USDC, address(usdc), true);

        // User should receive some of each token
        uint256 usdcReceived = usdc.balanceOf(user);
        uint256 usdtReceived = usdt.balanceOf(user);
        assertGt(usdcReceived + usdtReceived, 0);
        // Total received ≈ 200 (no fees in this test)
        assertApproxEqAbs(usdcReceived + usdtReceived, 200 * ONE_USDC, 2);
    }

    function test_redeem_basket_revertsInsufficientTotalLiquidity() public {
        _addUSDC();
        _setupDeposit(address(usdc), user, 100 * ONE_USDC);

        // Give user more PUSD than exists in the pool
        bytes32 minterRole = pusd.MINTER_ROLE();
        vm.prank(admin);
        pusd.grantRole(minterRole, admin);
        vm.prank(admin);
        pusd.mint(user, 5000 * ONE_USDC);

        vm.prank(admin);
        manager.setTokenStatus(address(usdc), PUSDTypes.TokenStatus.REDEEM_ONLY);

        vm.expectRevert("PUSDManager: insufficient total liquidity");
        vm.prank(user);
        manager.redeem(5000 * ONE_USDC, address(usdc), true);
    }

    // ─────────────────────────────────────────────
    // Redeem - emergency
    // ─────────────────────────────────────────────

    function test_redeem_emergency_forcesProportionalRedeem() public {
        vm.startPrank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
        manager.addSupportedToken(address(usdt), "USDT", "eip155:1", 6);
        vm.stopPrank();

        // Deposit USDC
        MockERC20(address(usdc)).mint(user, 500 * ONE_USDC);
        vm.prank(user);
        usdc.approve(address(manager), 500 * ONE_USDC);
        vm.prank(user);
        manager.deposit(address(usdc), 500 * ONE_USDC);

        // user2 deposits USDT
        MockERC20(address(usdt)).mint(user2, 500 * ONE_USDC);
        vm.prank(user2);
        usdt.approve(address(manager), 500 * ONE_USDC);
        vm.prank(user2);
        manager.deposit(address(usdt), 500 * ONE_USDC);

        // Set USDT to emergency (draining it)
        vm.prank(admin);
        manager.setTokenStatus(address(usdt), PUSDTypes.TokenStatus.EMERGENCY_REDEEM);

        // User redeems: should get proportional amount from preferred (USDC) + emergency (USDT)
        vm.prank(user);
        manager.redeem(200 * ONE_USDC, address(usdc), false);

        // User should receive tokens from the emergency redeem
        assertGt(usdc.balanceOf(user), 0);
    }

    // ─────────────────────────────────────────────
    // Rebalance
    // ─────────────────────────────────────────────

    function test_rebalance_swapsTokensCorrectly() public {
        vm.startPrank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
        manager.addSupportedToken(address(usdt), "USDT", "eip155:1", 6);
        vm.stopPrank();

        // Fund manager with USDC
        MockERC20(address(usdc)).mint(user, 1000 * ONE_USDC);
        vm.prank(user);
        usdc.approve(address(manager), 1000 * ONE_USDC);
        vm.prank(user);
        manager.deposit(address(usdc), 1000 * ONE_USDC);

        // Admin wants to swap 500 USDT in for 500 USDC out
        MockERC20(address(usdt)).mint(admin, 500 * ONE_USDC);
        vm.prank(admin);
        usdt.approve(address(manager), 500 * ONE_USDC);

        vm.prank(admin);
        manager.rebalance(address(usdt), 500 * ONE_USDC, address(usdc), 500 * ONE_USDC);

        assertEq(usdc.balanceOf(admin), 500 * ONE_USDC);
        assertEq(usdt.balanceOf(address(manager)), 500 * ONE_USDC);
    }

    function test_rebalance_revertsIfSameToken() public {
        _addUSDC();
        _setupDeposit(address(usdc), user, 1000 * ONE_USDC);

        vm.expectRevert("PUSDManager: cannot swap same token");
        vm.prank(admin);
        manager.rebalance(address(usdc), 100 * ONE_USDC, address(usdc), 100 * ONE_USDC);
    }

    function test_rebalance_revertsUnequalPUSDValue() public {
        vm.startPrank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
        manager.addSupportedToken(address(usdt), "USDT", "eip155:1", 6);
        vm.stopPrank();

        _setupDeposit(address(usdc), user, 1000 * ONE_USDC);

        MockERC20(address(usdt)).mint(admin, 600 * ONE_USDC);
        vm.prank(admin);
        usdt.approve(address(manager), 600 * ONE_USDC);

        vm.expectRevert("PUSDManager: amounts must have equal PUSD value");
        vm.prank(admin);
        manager.rebalance(address(usdt), 600 * ONE_USDC, address(usdc), 500 * ONE_USDC);
    }

    function test_rebalance_revertsIfNotAdmin() public {
        vm.startPrank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
        manager.addSupportedToken(address(usdt), "USDT", "eip155:1", 6);
        vm.stopPrank();

        vm.expectRevert();
        vm.prank(attacker);
        manager.rebalance(address(usdt), 100 * ONE_USDC, address(usdc), 100 * ONE_USDC);
    }

    function test_rebalance_revertsIfSpendingReservedSurplus() public {
        vm.startPrank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
        manager.addSupportedToken(address(usdt), "USDT", "eip155:1", 6);
        manager.setBaseFee(10); // 0.1%
        vm.stopPrank();

        // user deposits USDC
        _setupDeposit(address(usdc), user, 1000 * ONE_USDC);

        // user redeems, generating fees
        vm.prank(user);
        manager.redeem(1000 * ONE_USDC, address(usdc), false);
        // 1 USDC in fees accrued

        // Try to rebalance out ALL USDC (which includes the 1 USDC fee)
        MockERC20(address(usdt)).mint(admin, 1000 * ONE_USDC);
        vm.prank(admin);
        usdt.approve(address(manager), 1000 * ONE_USDC);

        vm.expectRevert("PUSDManager: rebalance would spend reserved surplus");
        vm.prank(admin);
        manager.rebalance(address(usdt), 1000 * ONE_USDC, address(usdc), 1000 * ONE_USDC);
    }

    // ─────────────────────────────────────────────
    // Surplus sweep
    // ─────────────────────────────────────────────

    function test_sweepAllSurplus_transfersToTreasury() public {
        _addUSDC();
        vm.prank(admin);
        manager.setTreasuryReserve(treasury);
        vm.prank(admin);
        manager.setSurplusHaircutBps(address(usdc), 100); // 1%

        _setupDeposit(address(usdc), user, 1000 * ONE_USDC);
        // 10 USDC haircut accrued

        vm.prank(admin);
        manager.sweepAllSurplus();

        assertEq(usdc.balanceOf(treasury), 10 * ONE_USDC);
        assertEq(manager.getAccruedHaircut(address(usdc)), 0);
        assertEq(manager.getSweptHaircut(address(usdc)), 10 * ONE_USDC);
    }

    function test_sweepAllSurplus_revertsNoTreasurySet() public {
        _addUSDC();
        vm.prank(admin);
        manager.setSurplusHaircutBps(address(usdc), 100);
        _setupDeposit(address(usdc), user, 1000 * ONE_USDC);

        vm.expectRevert("PUSDManager: treasury not set");
        vm.prank(admin);
        manager.sweepAllSurplus();
    }

    function test_sweepAllSurplus_revertsNoSurplus() public {
        _addUSDC();
        vm.prank(admin);
        manager.setTreasuryReserve(treasury);
        _setupDeposit(address(usdc), user, 1000 * ONE_USDC);

        vm.expectRevert("PUSDManager: no surplus to sweep");
        vm.prank(admin);
        manager.sweepAllSurplus();
    }

    function test_sweepAllSurplus_revertsIfNotAdmin() public {
        _addUSDC();
        vm.prank(admin);
        manager.setTreasuryReserve(treasury);

        vm.expectRevert();
        vm.prank(attacker);
        manager.sweepAllSurplus();
    }

    function test_sweepAllSurplus_sweepsBothFeesAndHaircut() public {
        _addUSDC();
        vm.prank(admin);
        manager.setTreasuryReserve(treasury);
        vm.prank(admin);
        manager.setSurplusHaircutBps(address(usdc), 100); // 1% haircut
        vm.prank(admin);
        manager.setBaseFee(10); // 0.1% base fee

        _setupDeposit(address(usdc), user, 1000 * ONE_USDC);
        // 10 USDC haircut on deposit

        // Redeem 990 PUSD (all they have after haircut)
        vm.prank(user);
        manager.redeem(990 * ONE_USDC, address(usdc), false);
        // 0.99 USDC in fees on redemption

        uint256 accrued = manager.getAccruedSurplus(address(usdc));
        assertGt(accrued, 0);

        vm.prank(admin);
        manager.sweepAllSurplus();

        assertEq(usdc.balanceOf(treasury), accrued);
        assertEq(manager.getAccruedSurplus(address(usdc)), 0);
    }

    // ─────────────────────────────────────────────
    // getSurplusBreakdown
    // ─────────────────────────────────────────────

    function test_getSurplusBreakdown_returnsCorrectValues() public {
        _addUSDC();
        vm.prank(admin);
        manager.setTreasuryReserve(treasury);
        vm.prank(admin);
        manager.setSurplusHaircutBps(address(usdc), 100);
        vm.prank(admin);
        manager.setBaseFee(10);

        _setupDeposit(address(usdc), user, 1000 * ONE_USDC);

        vm.prank(user);
        manager.redeem(990 * ONE_USDC, address(usdc), false);

        (uint256 accruedFee, uint256 accruedHaircut,,) = manager.getSurplusBreakdown(address(usdc));

        assertEq(accruedHaircut, 10 * ONE_USDC);
        assertGt(accruedFee, 0);
    }

    // ─────────────────────────────────────────────
    // Preferred fee calculation
    // ─────────────────────────────────────────────

    function test_preferredFee_zeroWhenFeesNotSet() public {
        vm.startPrank(admin);
        manager.addSupportedToken(address(usdc), "USD Coin", "eip155:1", 6);
        manager.addSupportedToken(address(usdt), "USDT", "eip155:1", 6);
        vm.stopPrank();

        // Deposit into both tokens
        MockERC20(address(usdc)).mint(user, 500 * ONE_USDC);
        vm.prank(user);
        usdc.approve(address(manager), 500 * ONE_USDC);
        vm.prank(user);
        manager.deposit(address(usdc), 500 * ONE_USDC);

        MockERC20(address(usdt)).mint(user, 500 * ONE_USDC);
        vm.prank(user);
        usdt.approve(address(manager), 500 * ONE_USDC);
        vm.prank(user);
        manager.deposit(address(usdt), 500 * ONE_USDC);

        // No fee range set: preferred fee should be 0
        uint256 usdcBefore = usdc.balanceOf(user);
        vm.prank(user);
        manager.redeem(100 * ONE_USDC, address(usdc), false);

        assertEq(usdc.balanceOf(user), usdcBefore + 100 * ONE_USDC);
    }

    // ─────────────────────────────────────────────
    // Upgrade authorization
    // ─────────────────────────────────────────────

    function test_upgradeAuthorization_revertsIfNotUpgrader() public {
        PUSDManager newImpl = new PUSDManager();

        vm.expectRevert();
        vm.prank(attacker);
        manager.upgradeToAndCall(address(newImpl), "");
    }

    function test_upgradeAuthorization_succeedsForUpgrader() public {
        PUSDManager newImpl = new PUSDManager();

        vm.prank(admin);
        manager.upgradeToAndCall(address(newImpl), "");
    }

    // ─────────────────────────────────────────────
    // getSupportedTokenAt
    // ─────────────────────────────────────────────

    function test_getSupportedTokenAt_revertsOutOfBounds() public {
        vm.expectRevert("PUSDManager: index out of bounds");
        manager.getSupportedTokenAt(0);
    }
}
