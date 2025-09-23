// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice Defensive swap wrapper: attempts a buy, then immediately attempts a small sell test.
/// If the sell test fails or returns much less than expected, the whole transaction reverts,
/// preventing the buyer from being stuck in a honeypot token.
/// @dev Testnet first. Use with caution. Works with Uniswap V2-style routers that support
///      fee-on-transfer tokens (swap...SupportingFeeOnTransferTokens).
interface IUniswapV2Router {
    function WETH() external pure returns (address);

    // buy: ETH -> tokens
    function swapExactETHForTokensSupportingFeeOnTransferTokens(
        uint amountOutMin, address[] calldata path, address to, uint deadline
    ) external payable;

    // sell: tokens -> ETH
    function swapExactTokensForETHSupportingFeeOnTransferTokens(
        uint amountIn, uint amountOutMin, address[] calldata path, address to, uint deadline
    ) external;

    function getAmountsOut(uint amountIn, address[] calldata path) external view returns (uint[] memory amounts);
}

interface IERC20Minimal {
    function balanceOf(address account) external view returns (uint);
    function approve(address spender, uint amount) external returns (bool);
    function transfer(address to, uint amount) external returns (bool);
}

/// @title SafeSwap
/// @notice Route buys through this contract to avoid buying honeypot tokens.
/// @dev This contract executes the buy and then immediately attempts to sell a small test amount.
///      If the sell reverts or yields less ETH than minEthFromSell, the transaction reverts.
contract SafeSwap {
    address public owner;
    IUniswapV2Router public immutable router;

    event SafeBuySucceeded(address indexed buyer, address token, uint boughtAmount, uint sellEthReceived);
    event SafeBuyBlocked(address indexed buyer, address token, string reason);

    constructor(address _router) {
        require(_router != address(0), "router=0");
        router = IUniswapV2Router(_router);
        owner = msg.sender;
    }

    modifier onlyOwner() {
        require(msg.sender == owner, "only owner");
        _;
    }

    /// @notice Emergency withdraw ETH (owner)
    function ownerWithdrawETH(address payable to) external onlyOwner {
        uint256 b = address(this).balance;
        require(b > 0, "no balance");
        to.transfer(b);
    }

    /// @notice Emergency withdraw ERC20 tokens (owner)
    function ownerWithdrawToken(address token, address to) external onlyOwner {
        uint256 b = IERC20Minimal(token).balanceOf(address(this));
        if (b > 0) IERC20Minimal(token).transfer(to, b);
    }

    /// @notice Safe buy wrapper
    /// @param path Uniswap path for buy (e.g. [WETH, token])
    /// @param deadline timestamp deadline for swaps
    /// @param sellTestAmount amount of tokens (in token units) to sell back as a test
    /// @param minEthFromSell minimum acceptable ETH to receive from selling sellTestAmount (in wei)
    ///
    /// Requirements:
    /// - caller sends ETH in msg.value that is used for the buy
    /// - this contract must be allowed to sell the token (we will approve router for sellTestAmount)
    ///
    /// Behavior:
    /// 1) Buy tokens using msg.value
    /// 2) Attempt to sell exactly sellTestAmount tokens immediately
    /// 3) If the sell call reverts or the ETH received < minEthFromSell -> revert entire tx
    /// 4) Otherwise: transfer remaining tokens to buyer and send any ETH from sell to buyer
    function safeBuyAndTestSell(
        address[] calldata path,
        uint deadline,
        uint sellTestAmount,
        uint minEthFromSell
    ) external payable {
        require(path.length >= 2, "invalid path");
        address token = path[path.length - 1];
        require(token != address(0), "token=0");
        require(msg.value > 0, "no ETH");

        // --- Snapshot token balance before buy ---
        uint beforeBal = IERC20Minimal(token).balanceOf(address(this));

        // --- 1) Execute buy (ETH -> token) into this contract ---
        // Use supporting-fee function so fee-on-transfer tokens work
        router.swapExactETHForTokensSupportingFeeOnTransferTokens{ value: msg.value }(
            0, // amountOutMin = 0 (we rely on sell test to validate safety). Caller may prefer to supply a slippage-protected version externally.
            path,
            address(this),
            deadline
        );

        // Determine how many tokens were bought
        uint afterBuyBal = IERC20Minimal(token).balanceOf(address(this));
        uint bought = 0;
        if (afterBuyBal > beforeBal) {
            bought = afterBuyBal - beforeBal;
        } else {
            revert("buy resulted in 0 tokens");
        }

        // If there's not enough for the test, block
        if (bought < sellTestAmount) {
            revert("not enough tokens for sell test");
        }

        // --- 2) Approve router to sell the test amount ---
        // Approve exact test amount for safety
        IERC20Minimal(token).approve(address(router), sellTestAmount);

        // --- 3) Attempt sell test (token -> ETH) ---
        // Build sell path: token -> WETH (or token->...->WETH)
        address;
        sellPath[0] = token;
        sellPath[1] = router.WETH();

        // Snapshot ETH balance before sell
        uint ethBefore = address(this).balance;

        // Perform sell in try/catch to detect reverts
        bool sellSucceeded = true;
        // We use the supporting-fee function for fee-on-transfer tokens
        try router.swapExactTokensForETHSupportingFeeOnTransferTokens(
            sellTestAmount,
            minEthFromSell, // require at least this much ETH from the sell
            sellPath,
            address(this),
            deadline
        ) {
            // success; check received amount
        } catch Error(string memory reason) {
            sellSucceeded = false;
            revert(reason); // bubble up revert to revert entire tx
        } catch {
            sellSucceeded = false;
            revert("sell test reverted");
        }

        // Check ETH received from the sell test
        uint ethAfter = address(this).balance;
        uint ethReceived = 0;
        if (ethAfter > ethBefore) ethReceived = ethAfter - ethBefore;

        // If ETH received is less than required, revert
        if (ethReceived < minEthFromSell) {
            revert("sell test returned insufficient ETH - possible honeypot/high-tax");
        }

        // --- 4) Success: send bought tokens (minus the sellTestAmount sold) to the buyer ---
        // Recompute remaining token balance
        uint remaining = IERC20Minimal(token).balanceOf(address(this));
        if (remaining > 0) {
            // transfer remaining tokens to the buyer (msg.sender)
            IERC20Minimal(token).transfer(msg.sender, remaining);
        }

        // If any ETH resulted from the sell beyond minEthFromSell, forward to buyer
        uint ethLeft = address(this).balance;
        if (ethLeft > 0) {
            payable(msg.sender).transfer(ethLeft);
        }

        emit SafeBuySucceeded(msg.sender, token, bought, ethReceived);
    }
}
