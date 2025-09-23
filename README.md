🛡 DeFi Traps (Testnet / Educational)

This repository contains smart-contract traps and utilities to detect and avoid honeypot-style tokens on testnets.  
All code here is for testnet / learning only — do not use on mainnet without careful review and audit.

Contents

HoneypotTrap.sol (Original — Standalone)  
- What it is: A simple, standalone detector that attempts a transferFrom(tester → recipient) and records whether the transfer succeeded and how many tokens arrived.  
- How to use: Call collect(token, tester, recipient, amount) after the tester has run approve(HoneypotTrap, amount). The contract emits TransferTestRecorded and HoneypotDetected events if suspicious behavior is observed.  
- Use case: Manual testing and quick checks in Remix or a testnet environment.  
- Notes: Easier to read and test; not directly compatible with Drosera automation.  

HoneypotTrapV2.sol (Drosera-Compatible)  
- What it is: The Drosera ITrap-style version of the honeypot detector. collect() returns bytes-encoded data and shouldRespond() accepts bytes[] time-series data and returns (bool, bytes).  
- How to use: Designed to be run in a Drosera operator loop (or simulated). Node operators call collect() each block and feed recent samples into shouldRespond(). When shouldRespond() returns true, Drosera can trigger a configured response.  
- Use case: Automated monitoring, simulation with foundry/forked mainnet/testnet, and contributions to Drosera-style trap libraries.  
- Notes: Matches Drosera trap interface and pattern; better for automation.  

SafeSwap.sol (Defensive Swap Wrapper)  
- What it is: A defensive wrapper for DEX buys. It buys tokens into the wrapper, then immediately attempts a small test sell. If the test sell reverts or returns less ETH than expected, the entire transaction reverts — preventing the buyer from being stuck in a honeypot.  
- How to use: Call safeBuyAndTestSell(path, deadline, sellTestAmount, minEthFromSell) and send ETH as msg.value. Use UniswapV2-style router addresses (or a compatible router on testnet).  
- Use case: Protects users who route their buys through this wrapper from buying honeypot tokens (in the same transaction).  
- Notes & limits: Works only if you use the wrapper; not a universal protection. Test thoroughly on testnet. Approval & router compatibility considerations apply.  

Quick Test (Remix / Testnet)

1. Open https://remix.ethereum.org  
2. Create contracts/ files and paste:  
   - HoneypotTrap.sol (original)  
   - HoneypotTrapV2.sol (Drosera-compatible)  
   - SafeSwap.sol  
3. Set compiler to 0.8.20.  
4. Connect MetaMask (Injected Web3) to a testnet (Sepolia/Goerli) and fund with test ETH.  
5. Deploy mock tokens (MockERC20.sol, TaxedTokenMock.sol) if you want safe simulations.  
6. For Honeypot traps:  
   - Fund a tester account with mock tokens and approve the trap for a small amount.  
   - Call collect(...) and inspect events/logs.  
7. For SafeSwap:  
   - Deploy router mock (or use known testnet router).  
   - Call safeBuyAndTestSell(...) with tiny amounts and permissive minEthFromSell = 1 while testing.  
8. Observe events (or tx revert reasons) in Remix logs.  

Security & Warnings

- Testnet only. Never test unknown mainnet tokens with real funds.  
- Approve minimal allowances and revoke after tests (approve(spender, 0)).  
- These contracts are not audited — if you plan production use, get professional review.  
- SafeSwap and the traps DO NOT prevent all MEV or sandwich attacks. They are additional safety tools, not a perfect solution.  

Contributing

1. Fork this repo.  
2. Add your trap (prefer ITrap-style if you want Drosera compatibility).  
3. Open a pull request with an explanation and tests or simulation steps.  

License

MIT
