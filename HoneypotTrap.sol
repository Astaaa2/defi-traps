// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title Honeypot Trap (Testnet/Educational)
/// @notice Detects tokens that allow buys but block or revert transfers/sells.
/// @dev Tester must approve this contract to spend amount before calling collect().
interface IERC20 {
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

contract HoneypotTrap {
    struct TransferTest {
        address token;
        address tester;     // must approve this contract for amount
        address recipient;  // where the funds should land if transfer works
        uint256 amount;
        uint256 received;   // actual amount recipient received
        bool success;       // whether transferFrom returned true / didn't revert
        uint256 blockNumber;
    }

    event TransferTestRecorded(address indexed token, address indexed tester, address indexed recipient, uint256 amount, bool success, uint256 received, uint256 blockNumber);
    event HoneypotDetected(address indexed token, address indexed tester, uint256 amount, uint256 received, uint256 blockNumber);

    /// @notice Attempt a small transferFrom(tester -> recipient) to test if token allows selling/transfers.
    /// @dev Tester must have balance and run token.approve(address(this), amount) first.
    function collect(address token, address tester, address recipient, uint256 amount) external returns (TransferTest memory) {
        TransferTest memory t;
        t.token = token;
        t.tester = tester;
        t.recipient = recipient;
        t.amount = amount;
        t.blockNumber = block.number;

        uint256 before = 0;
        uint256 after = 0;

        // read recipient balance before (best-effort)
        try IERC20(token).balanceOf(recipient) returns (uint256 b) {
            before = b;
        } catch {
            before = 0;
        }

        bool ok = false;
        // Try to perform transferFrom; catch revert to avoid bubbling.
        try IERC20(token).transferFrom(tester, recipient, amount) returns (bool ret) {
            ok = ret;
        } catch {
            ok = false;
        }

        // read recipient balance after (best-effort)
        try IERC20(token).balanceOf(recipient) returns (uint256 a) {
            after = a;
        } catch {
            after = before; // if balance call fails, assume no change
        }

        uint256 received = 0;
        if (after > before) {
            received = after - before;
        }

        t.received = received;
        t.success = ok;

        emit TransferTestRecorded(token, tester, recipient, amount, ok, received, t.blockNumber);

        // If the transfer either failed OR recipient received less than expected, emit HoneypotDetected
        if (!ok || received < amount) {
            emit HoneypotDetected(token, tester, amount, received, t.blockNumber);
        }

        return t;
    }

    /// @notice Quick helper to interpret results off-chain if you already have the struct returned.
    /// @dev Returns true if behavior looks like a honeypot (transfer failed or received < amount).
    function isHoneypot(TransferTest calldata t) external pure returns (bool) {
        if (!t.success) return true;
        if (t.amount == 0) return false;
        return t.received < t.amount;
    }
}