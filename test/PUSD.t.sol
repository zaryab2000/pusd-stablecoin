// SPDX-License-Identifier: MIT
pragma solidity 0.8.22;

import "forge-std/Test.sol";
import "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";
import "src/PUSD.sol";

contract PUSDTest is Test {
    PUSD public pusd;
    address public admin = makeAddr("admin");
    address public minter = makeAddr("minter");
    address public burner = makeAddr("burner");
    address public upgrader = makeAddr("upgrader");
    address public user = makeAddr("user");
    address public attacker = makeAddr("attacker");

    function setUp() public {
        PUSD implementation = new PUSD();
        bytes memory initData = abi.encodeCall(PUSD.initialize, (admin));
        ERC1967Proxy proxy = new ERC1967Proxy(address(implementation), initData);
        pusd = PUSD(address(proxy));

        vm.startPrank(admin);
        pusd.grantRole(pusd.MINTER_ROLE(), minter);
        pusd.grantRole(pusd.BURNER_ROLE(), burner);
        vm.stopPrank();
    }

    // ─────────────────────────────────────────────
    // Initialization
    // ─────────────────────────────────────────────

    function test_initialize_name() public view {
        assertEq(pusd.name(), "Push USD");
    }

    function test_initialize_symbol() public view {
        assertEq(pusd.symbol(), "PUSD");
    }

    function test_initialize_decimals() public view {
        assertEq(pusd.decimals(), 6);
    }

    function test_initialize_adminHasDefaultAdminRole() public view {
        assertTrue(pusd.hasRole(pusd.DEFAULT_ADMIN_ROLE(), admin));
    }

    function test_initialize_adminHasUpgraderRole() public view {
        assertTrue(pusd.hasRole(pusd.UPGRADER_ROLE(), admin));
    }

    function test_initialize_totalSupplyIsZero() public view {
        assertEq(pusd.totalSupply(), 0);
    }

    function test_initialize_cannotReinitialize() public {
        vm.expectRevert();
        pusd.initialize(admin);
    }

    // ─────────────────────────────────────────────
    // Decimals
    // ─────────────────────────────────────────────

    function test_decimals_returnsEight() public view {
        assertEq(pusd.decimals(), 6);
    }

    // ─────────────────────────────────────────────
    // Minting - happy path
    // ─────────────────────────────────────────────

    function test_mint_increasesBalance() public {
        uint256 amount = 1000e6;
        vm.prank(minter);
        pusd.mint(user, amount);
        assertEq(pusd.balanceOf(user), amount);
    }

    function test_mint_increasesTotalSupply() public {
        uint256 amount = 500e6;
        vm.prank(minter);
        pusd.mint(user, amount);
        assertEq(pusd.totalSupply(), amount);
    }

    function test_mint_emitsMintedEvent() public {
        uint256 amount = 100e6;
        vm.expectEmit(true, true, false, true);
        emit PUSD.Minted(user, amount, minter);
        vm.prank(minter);
        pusd.mint(user, amount);
    }

    function test_mint_multipleTimes() public {
        vm.startPrank(minter);
        pusd.mint(user, 100e6);
        pusd.mint(user, 200e6);
        vm.stopPrank();
        assertEq(pusd.balanceOf(user), 300e6);
    }

    function test_mint_fuzz(uint256 amount) public {
        amount = bound(amount, 1, type(uint128).max);
        vm.prank(minter);
        pusd.mint(user, amount);
        assertEq(pusd.balanceOf(user), amount);
    }

    // ─────────────────────────────────────────────
    // Minting - access control
    // ─────────────────────────────────────────────

    function test_mint_revertsIfNotMinter() public {
        vm.expectRevert();
        vm.prank(attacker);
        pusd.mint(user, 100e6);
    }

    function test_mint_revertsIfCalledByAdmin() public {
        vm.expectRevert();
        vm.prank(admin);
        pusd.mint(user, 100e6);
    }

    function test_mint_revertsIfCalledByBurner() public {
        vm.expectRevert();
        vm.prank(burner);
        pusd.mint(user, 100e6);
    }

    // ─────────────────────────────────────────────
    // Minting - validation
    // ─────────────────────────────────────────────

    function test_mint_revertsToZeroAddress() public {
        vm.expectRevert("PUSD: mint to zero address");
        vm.prank(minter);
        pusd.mint(address(0), 100e6);
    }

    function test_mint_revertsZeroAmount() public {
        vm.expectRevert("PUSD: mint amount must be greater than 0");
        vm.prank(minter);
        pusd.mint(user, 0);
    }

    // ─────────────────────────────────────────────
    // Burning - happy path
    // ─────────────────────────────────────────────

    function test_burn_decreasesBalance() public {
        uint256 amount = 1000e6;
        vm.prank(minter);
        pusd.mint(user, amount);

        vm.prank(burner);
        pusd.burn(user, 400e6);

        assertEq(pusd.balanceOf(user), 600e6);
    }

    function test_burn_decreasesTotalSupply() public {
        uint256 mintAmount = 1000e6;
        uint256 burnAmount = 300e6;

        vm.prank(minter);
        pusd.mint(user, mintAmount);

        vm.prank(burner);
        pusd.burn(user, burnAmount);

        assertEq(pusd.totalSupply(), mintAmount - burnAmount);
    }

    function test_burn_emitsBurnedEvent() public {
        vm.prank(minter);
        pusd.mint(user, 500e6);

        vm.expectEmit(true, true, false, true);
        emit PUSD.Burned(user, 200e6, burner);
        vm.prank(burner);
        pusd.burn(user, 200e6);
    }

    function test_burn_entireBalance() public {
        uint256 amount = 100e6;
        vm.prank(minter);
        pusd.mint(user, amount);

        vm.prank(burner);
        pusd.burn(user, amount);

        assertEq(pusd.balanceOf(user), 0);
        assertEq(pusd.totalSupply(), 0);
    }

    function test_burn_fuzz(uint256 mintAmount, uint256 burnAmount) public {
        mintAmount = bound(mintAmount, 1, type(uint128).max);
        burnAmount = bound(burnAmount, 1, mintAmount);

        vm.prank(minter);
        pusd.mint(user, mintAmount);

        vm.prank(burner);
        pusd.burn(user, burnAmount);

        assertEq(pusd.balanceOf(user), mintAmount - burnAmount);
    }

    // ─────────────────────────────────────────────
    // Burning - access control
    // ─────────────────────────────────────────────

    function test_burn_revertsIfNotBurner() public {
        vm.prank(minter);
        pusd.mint(user, 100e6);

        vm.expectRevert();
        vm.prank(attacker);
        pusd.burn(user, 100e6);
    }

    function test_burn_revertsIfCalledByMinter() public {
        vm.prank(minter);
        pusd.mint(user, 100e6);

        vm.expectRevert();
        vm.prank(minter);
        pusd.burn(user, 100e6);
    }

    function test_burn_revertsIfCalledByAdmin() public {
        vm.prank(minter);
        pusd.mint(user, 100e6);

        vm.expectRevert();
        vm.prank(admin);
        pusd.burn(user, 100e6);
    }

    // ─────────────────────────────────────────────
    // Burning - validation
    // ─────────────────────────────────────────────

    function test_burn_revertsFromZeroAddress() public {
        vm.expectRevert("PUSD: burn from zero address");
        vm.prank(burner);
        pusd.burn(address(0), 100e6);
    }

    function test_burn_revertsZeroAmount() public {
        vm.prank(minter);
        pusd.mint(user, 100e6);

        vm.expectRevert("PUSD: burn amount must be greater than 0");
        vm.prank(burner);
        pusd.burn(user, 0);
    }

    function test_burn_revertsInsufficientBalance() public {
        vm.prank(minter);
        pusd.mint(user, 100e6);

        vm.expectRevert("PUSD: burn amount exceeds balance");
        vm.prank(burner);
        pusd.burn(user, 101e6);
    }

    function test_burn_revertsWhenBalanceIsZero() public {
        vm.expectRevert("PUSD: burn amount exceeds balance");
        vm.prank(burner);
        pusd.burn(user, 1);
    }

    // ─────────────────────────────────────────────
    // Role management
    // ─────────────────────────────────────────────

    function test_grantMinterRole_allowsMinting() public {
        address newMinter = makeAddr("newMinter");
        bytes32 minterRole = pusd.MINTER_ROLE();
        vm.prank(admin);
        pusd.grantRole(minterRole, newMinter);

        vm.prank(newMinter);
        pusd.mint(user, 100e6);
        assertEq(pusd.balanceOf(user), 100e6);
    }

    function test_revokeMinterRole_preventsMinitng() public {
        bytes32 minterRole = pusd.MINTER_ROLE();
        vm.prank(admin);
        pusd.revokeRole(minterRole, minter);

        vm.expectRevert();
        vm.prank(minter);
        pusd.mint(user, 100e6);
    }

    // ─────────────────────────────────────────────
    // Upgrade authorization
    // ─────────────────────────────────────────────

    function test_upgradeAuthorization_revertsIfNotUpgrader() public {
        PUSD newImpl = new PUSD();

        vm.expectRevert();
        vm.prank(attacker);
        pusd.upgradeToAndCall(address(newImpl), "");
    }

    function test_upgradeAuthorization_succeedsForUpgrader() public {
        PUSD newImpl = new PUSD();

        vm.prank(admin);
        pusd.upgradeToAndCall(address(newImpl), "");
    }
}
