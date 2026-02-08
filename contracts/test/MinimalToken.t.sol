// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/MinimalToken.sol";

contract MinimalTokenTest is Test {
    MinimalToken token;
    uint256 signerPk = 0xA11CE;
    address signer;
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");
    uint256 SUPPLY = 1_000_000e18;

    function setUp() public {
        signer = vm.addr(signerPk);
        token = new MinimalToken("Test", "TST", SUPPLY);
    }

    // ─── Constructor ─────────────────────────────────────────────────
    function test_constructor() public view {
        assertEq(token.name(), "Test");
        assertEq(token.symbol(), "TST");
        assertEq(token.decimals(), 18);
        assertEq(token.totalSupply(), SUPPLY);
        assertEq(token.balanceOf(address(this)), SUPPLY);
        assertEq(token.owner(), address(this));
    }

    function test_constructor_zeroSupply() public {
        MinimalToken t = new MinimalToken("X", "X", 0);
        assertEq(t.totalSupply(), 0);
    }

    // ─── Transfer ────────────────────────────────────────────────────
    function test_transfer() public {
        token.transfer(alice, 100e18);
        assertEq(token.balanceOf(alice), 100e18);
        assertEq(token.balanceOf(address(this)), SUPPLY - 100e18);
    }

    function test_transfer_zero_address() public {
        vm.expectRevert(bytes("zero address"));
        token.transfer(address(0), 100e18);
    }

    function test_transfer_insufficient() public {
        vm.prank(alice);
        vm.expectRevert(bytes("balance"));
        token.transfer(bob, 1);
    }

    // ─── Approve/TransferFrom ────────────────────────────────────────
    function test_approve() public {
        token.approve(alice, 500e18);
        assertEq(token.allowance(address(this), alice), 500e18);
    }

    function test_transferFrom() public {
        token.approve(alice, 500e18);
        vm.prank(alice);
        token.transferFrom(address(this), bob, 200e18);
        assertEq(token.balanceOf(bob), 200e18);
        assertEq(token.allowance(address(this), alice), 300e18);
    }

    function test_transferFrom_maxAllowance() public {
        token.approve(alice, type(uint256).max);
        vm.prank(alice);
        token.transferFrom(address(this), bob, 100e18);
        assertEq(token.allowance(address(this), alice), type(uint256).max); // not decreased
    }

    function test_transferFrom_noAllowance() public {
        vm.prank(alice);
        vm.expectRevert(bytes("allowance"));
        token.transferFrom(address(this), bob, 1);
    }

    // ─── Mint/Burn ───────────────────────────────────────────────────
    function test_mint() public {
        token.mint(alice, 500e18);
        assertEq(token.balanceOf(alice), 500e18);
        assertEq(token.totalSupply(), SUPPLY + 500e18);
    }

    function test_mint_notOwner() public {
        vm.prank(alice);
        vm.expectRevert(bytes("not owner"));
        token.mint(alice, 1);
    }

    function test_mint_zeroAddress() public {
        vm.expectRevert(bytes("zero address"));
        token.mint(address(0), 100e18);
    }

    function test_burn() public {
        token.burn(100e18);
        assertEq(token.balanceOf(address(this)), SUPPLY - 100e18);
        assertEq(token.totalSupply(), SUPPLY - 100e18);
    }

    function test_burn_insufficient() public {
        vm.prank(alice);
        vm.expectRevert(bytes("balance"));
        token.burn(1);
    }

    // ─── Permit (EIP-2612) ───────────────────────────────────────────
    function _signPermit(address _owner, address _spender, uint256 _value, uint256 _nonce, uint256 _deadline, uint256 _pk) internal view returns (uint8 v, bytes32 r, bytes32 s) {
        bytes32 structHash = keccak256(abi.encode(
            keccak256("Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)"),
            _owner, _spender, _value, _nonce, _deadline
        ));
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", token.DOMAIN_SEPARATOR(), structHash));
        (v, r, s) = vm.sign(_pk, digest);
    }

    function test_permit() public {
        token.mint(signer, 1000e18);
        uint256 deadline = block.timestamp + 1 hours;

        (uint8 v, bytes32 r, bytes32 s) = _signPermit(signer, bob, 500e18, 0, deadline, signerPk);
        token.permit(signer, bob, 500e18, deadline, v, r, s);

        assertEq(token.allowance(signer, bob), 500e18);
        assertEq(token.nonces(signer), 1);
    }

    function test_permit_expired() public {
        uint256 deadline = block.timestamp - 1;
        (uint8 v, bytes32 r, bytes32 s) = _signPermit(signer, bob, 500e18, 0, deadline, signerPk);
        vm.expectRevert(bytes("expired"));
        token.permit(signer, bob, 500e18, deadline, v, r, s);
    }

    function test_permit_wrongSigner() public {
        uint256 deadline = block.timestamp + 1 hours;
        uint256 wrongPk = 0xBEEF;
        (uint8 v, bytes32 r, bytes32 s) = _signPermit(signer, bob, 500e18, 0, deadline, wrongPk);
        vm.expectRevert(bytes("invalid permit"));
        token.permit(signer, bob, 500e18, deadline, v, r, s);
    }

    function test_permit_replayFails() public {
        uint256 deadline = block.timestamp + 1 hours;
        (uint8 v, bytes32 r, bytes32 s) = _signPermit(signer, bob, 500e18, 0, deadline, signerPk);
        token.permit(signer, bob, 500e18, deadline, v, r, s);

        vm.expectRevert(bytes("invalid permit"));
        token.permit(signer, bob, 500e18, deadline, v, r, s);
    }

    function test_permit_thenTransferFrom() public {
        token.mint(signer, 1000e18);
        uint256 deadline = block.timestamp + 1 hours;

        (uint8 v, bytes32 r, bytes32 s) = _signPermit(signer, bob, 500e18, 0, deadline, signerPk);
        token.permit(signer, bob, 500e18, deadline, v, r, s);

        vm.prank(bob);
        token.transferFrom(signer, bob, 500e18);
        assertEq(token.balanceOf(bob), 500e18);
    }
}
