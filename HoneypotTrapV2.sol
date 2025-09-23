// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ITrap} from "contracts/interfaces/ITrap.sol";

/// @title Honeypot Trap (Testnet/Educational)
/// @notice Detects tokens that allow buys but block or revert transfers/sells.
/// @dev Testnet only. Do NOT deploy on mainnet with real funds.
///      Requires tester to approve this contract before collect() is called.
interface IERC20 {
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
}

contract HoneypotTrap is ITrap {
    struct TransferTest {
        address token;
        address tester;     // must approve this contract for amount
        address recipient;  // where the funds should land if transfer works
        uint256 amount;
        uint256 received;   // actual amount recipient received
        bool success;       // whether transferFrom returned true / didn't revert
        uint256 blockNumber;
    }

    /// @notice Collect transfer test data for Drosera
    function collect(
        address token,
        address tester,
        address recipient,
        uint256 amount
    ) external returns (bytes memory) {
        TransferTest memory t;
        t.token = token;
        t.tester = tester;
        t.recipient = recipient;
        t.amount = amount;
        t.blockNumber = block.number;

        uint256 before = 0;
        uint256 after = 0;

        // Try to read balance before
        try IERC20(token).balanceOf(recipient) returns (uint256 b) {
            before = b;
        } catch {
            before = 0;
        }

        bool ok = false;
        // Attempt transferFrom; catch reverts
        try IERC20(token).transferFrom(tester, recipient, amount) returns (bool ret) {
            ok = ret;
        } catch {
            ok = false;
        }

        // Try to read balance after
        try IERC20(token).balanceOf(recipient) returns (uint256 a) {
            after = a;
        } catch {
            after = before;
        }

        uint256 received = (after > before) ? after - before : 0;

        t.received = received;
        t.success = ok;

        return abi.encode(t);
    }

    /// @notice Decide if collected data indicates a honeypot
    function shouldRespond(bytes[] calldata data)
        external
        pure
        override
        returns (bool, bytes memory)
    {
        if (data.length == 0) {
            return (false, "");
        }

        TransferTest memory t = abi.decode(data[0], (TransferTest));

        bool honeypot = false;
        if (!t.success) honeypot = true;
        if (t.amount > 0 && t.received < t.amount) honeypot = true;

        if (honeypot) {
            return (true, abi.encode(t));
        }

        return (false, abi.encode(t));
    }
}
