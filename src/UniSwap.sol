// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

interface IERC20 {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
}

contract UniSwap {
    error InvalidToken();
    error SameToken();
    error ZeroAmount();
    error ZeroShares();
    error InvalidRatio();
    error InsufficientLiquidity();
    error SlippageExceeded();
    error TransferFailed();

    address public immutable token0;
    address public immutable token1;

    uint256 public reserve0;
    uint256 public reserve1;

    uint256 public totalShares;
    mapping(address => uint256) public shares;

    uint256 private constant FEE_NUMERATOR = 997;
    uint256 private constant FEE_DENOMINATOR = 1000;

    constructor(address _token0, address _token1) {
        if (_token0 == _token1) revert SameToken();
        if (_token0 == address(0) || _token1 == address(0)) revert InvalidToken();
        token0 = _token0;
        token1 = _token1;
    }

    function addLiquidity(uint256 amount0, uint256 amount1) external returns (uint256 mintedShares) {
        if (amount0 == 0 || amount1 == 0) revert ZeroAmount();

        if (totalShares == 0) {
            mintedShares = _sqrt(amount0 * amount1);
            if (mintedShares == 0) revert ZeroShares();
        } else {
            if (amount0 * reserve1 != amount1 * reserve0) revert InvalidRatio();
            uint256 shares0 = (amount0 * totalShares) / reserve0;
            uint256 shares1 = (amount1 * totalShares) / reserve1;
            mintedShares = shares0 < shares1 ? shares0 : shares1;
            if (mintedShares == 0) revert ZeroShares();
        }

        _safeTransferFrom(token0, msg.sender, address(this), amount0);
        _safeTransferFrom(token1, msg.sender, address(this), amount1);

        reserve0 += amount0;
        reserve1 += amount1;
        totalShares += mintedShares;
        shares[msg.sender] += mintedShares;
    }

    function removeLiquidity(uint256 burnedShares) external returns (uint256 amount0, uint256 amount1) {
        if (burnedShares == 0) revert ZeroShares();
        uint256 userShares = shares[msg.sender];
        if (burnedShares > userShares) revert InsufficientLiquidity();

        amount0 = (burnedShares * reserve0) / totalShares;
        amount1 = (burnedShares * reserve1) / totalShares;
        if (amount0 == 0 || amount1 == 0) revert ZeroAmount();

        shares[msg.sender] = userShares - burnedShares;
        totalShares -= burnedShares;
        reserve0 -= amount0;
        reserve1 -= amount1;

        _safeTransfer(token0, msg.sender, amount0);
        _safeTransfer(token1, msg.sender, amount1);
    }

    function swapToken0ForToken1(uint256 amountIn, uint256 minAmountOut) external returns (uint256 amountOut) {
        if (amountIn == 0) revert ZeroAmount();
        if (reserve0 == 0 || reserve1 == 0) revert InsufficientLiquidity();

        amountOut = _getAmountOut(amountIn, reserve0, reserve1);
        if (amountOut < minAmountOut) revert SlippageExceeded();

        _safeTransferFrom(token0, msg.sender, address(this), amountIn);
        _safeTransfer(token1, msg.sender, amountOut);

        reserve0 += amountIn;
        reserve1 -= amountOut;
    }

    function swapToken1ForToken0(uint256 amountIn, uint256 minAmountOut) external returns (uint256 amountOut) {
        if (amountIn == 0) revert ZeroAmount();
        if (reserve0 == 0 || reserve1 == 0) revert InsufficientLiquidity();

        amountOut = _getAmountOut(amountIn, reserve1, reserve0);
        if (amountOut < minAmountOut) revert SlippageExceeded();

        _safeTransferFrom(token1, msg.sender, address(this), amountIn);
        _safeTransfer(token0, msg.sender, amountOut);

        reserve1 += amountIn;
        reserve0 -= amountOut;
    }

    function getAmountOutToken0ForToken1(uint256 amountIn) external view returns (uint256) {
        if (reserve0 == 0 || reserve1 == 0) revert InsufficientLiquidity();
        return _getAmountOut(amountIn, reserve0, reserve1);
    }

    function getAmountOutToken1ForToken0(uint256 amountIn) external view returns (uint256) {
        if (reserve0 == 0 || reserve1 == 0) revert InsufficientLiquidity();
        return _getAmountOut(amountIn, reserve1, reserve0);
    }

    function _getAmountOut(uint256 amountIn, uint256 reserveIn, uint256 reserveOut) internal pure returns (uint256) {
        uint256 amountInWithFee = amountIn * FEE_NUMERATOR;
        return (amountInWithFee * reserveOut) / ((reserveIn * FEE_DENOMINATOR) + amountInWithFee);
    }

    function _safeTransfer(address token, address to, uint256 amount) internal {
        (bool ok, bytes memory data) = token.call(abi.encodeWithSelector(IERC20.transfer.selector, to, amount));
        if (!ok || (data.length > 0 && !abi.decode(data, (bool)))) revert TransferFailed();
    }

    function _safeTransferFrom(address token, address from, address to, uint256 amount) internal {
        (bool ok, bytes memory data) = token.call(abi.encodeWithSelector(IERC20.transferFrom.selector, from, to, amount));
        if (!ok || (data.length > 0 && !abi.decode(data, (bool)))) revert TransferFailed();
    }

    function _sqrt(uint256 y) internal pure returns (uint256 z) {
        if (y > 3) {
            z = y;
            uint256 x = y / 2 + 1;
            while (x < z) {
                z = x;
                x = (y / x + x) / 2;
            }
        } else if (y != 0) {
            z = 1;
        }
    }
}
