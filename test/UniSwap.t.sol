// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.13;

import {Test} from "forge-std/Test.sol";
import {UniSwap} from "../src/UniSwap.sol";

contract ERC20Mock {
    string public name;
    string public symbol;
    uint8 public decimals = 18;
    uint256 public totalSupply;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    constructor(string memory _name, string memory _symbol) {
        name = _name;
        symbol = _symbol;
    }

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        uint256 allowed = allowance[from][msg.sender];
        if (allowed != type(uint256).max) {
            allowance[from][msg.sender] = allowed - amount;
        }
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

contract UniSwapTest is Test {
    UniSwap public pool;
    ERC20Mock public tokenA;
    ERC20Mock public tokenB;

    address public alice = address(0xA11CE);
    address public bob = address(0xB0B);

    function setUp() public {
        tokenA = new ERC20Mock("Token A", "TKA");
        tokenB = new ERC20Mock("Token B", "TKB");
        pool = new UniSwap(address(tokenA), address(tokenB));

        tokenA.mint(alice, 1_000 ether);
        tokenB.mint(alice, 1_000 ether);
        tokenA.mint(bob, 1_000 ether);
        tokenB.mint(bob, 1_000 ether);

        vm.startPrank(alice);
        tokenA.approve(address(pool), type(uint256).max);
        tokenB.approve(address(pool), type(uint256).max);
        vm.stopPrank();

        vm.startPrank(bob);
        tokenA.approve(address(pool), type(uint256).max);
        tokenB.approve(address(pool), type(uint256).max);
        vm.stopPrank();
    }

    function test_AddLiquidityFirstTime() public {
        vm.prank(alice);
        uint256 minted = pool.addLiquidity(100 ether, 100 ether);

        assertEq(minted, 100 ether);
        assertEq(pool.reserve0(), 100 ether);
        assertEq(pool.reserve1(), 100 ether);
        assertEq(pool.totalShares(), 100 ether);
        assertEq(pool.shares(alice), 100 ether);
    }

    function test_AddLiquidityRevertInvalidRatio() public {
        vm.prank(alice);
        pool.addLiquidity(100 ether, 100 ether);

        vm.prank(bob);
        vm.expectRevert(UniSwap.InvalidRatio.selector);
        pool.addLiquidity(50 ether, 60 ether);
    }

    function test_AddLiquiditySecondProvider() public {
        vm.prank(alice);
        pool.addLiquidity(100 ether, 100 ether);

        vm.prank(bob);
        uint256 minted = pool.addLiquidity(50 ether, 50 ether);

        assertEq(minted, 50 ether);
        assertEq(pool.reserve0(), 150 ether);
        assertEq(pool.reserve1(), 150 ether);
        assertEq(pool.totalShares(), 150 ether);
        assertEq(pool.shares(bob), 50 ether);
    }

    function test_RemoveLiquidity() public {
        vm.prank(alice);
        pool.addLiquidity(100 ether, 100 ether);

        vm.prank(alice);
        (uint256 amount0, uint256 amount1) = pool.removeLiquidity(40 ether);

        assertEq(amount0, 40 ether);
        assertEq(amount1, 40 ether);
        assertEq(pool.reserve0(), 60 ether);
        assertEq(pool.reserve1(), 60 ether);
        assertEq(pool.totalShares(), 60 ether);
        assertEq(pool.shares(alice), 60 ether);
    }

    function test_SwapToken0ForToken1() public {
        vm.prank(alice);
        pool.addLiquidity(100 ether, 100 ether);

        uint256 bobTokenBBefore = tokenB.balanceOf(bob);

        vm.prank(bob);
        uint256 amountOut = pool.swapToken0ForToken1(10 ether, 0);

        assertEq(amountOut, 9.066108938801491315 ether);
        assertEq(tokenB.balanceOf(bob), bobTokenBBefore + amountOut);
        assertEq(pool.reserve0(), 110 ether);
        assertEq(pool.reserve1(), 100 ether - amountOut);
    }

    function test_SwapToken1ForToken0() public {
        vm.prank(alice);
        pool.addLiquidity(100 ether, 100 ether);

        uint256 bobTokenABefore = tokenA.balanceOf(bob);

        vm.prank(bob);
        uint256 amountOut = pool.swapToken1ForToken0(10 ether, 0);

        assertEq(amountOut, 9.066108938801491315 ether);
        assertEq(tokenA.balanceOf(bob), bobTokenABefore + amountOut);
        assertEq(pool.reserve1(), 110 ether);
        assertEq(pool.reserve0(), 100 ether - amountOut);
    }

    function test_SwapRevertSlippage() public {
        vm.prank(alice);
        pool.addLiquidity(100 ether, 100 ether);

        vm.prank(bob);
        vm.expectRevert(UniSwap.SlippageExceeded.selector);
        pool.swapToken0ForToken1(10 ether, 10 ether);
    }
}
