// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./VaultBTC.sol";
import "./MockAave.sol";

interface IOracleEMA {
    function get() external view returns (int256 price, int256 ema20, int256 ema50, int256 ema200);
    function getSignal() external view returns (int8 signal);
    function isBullish() external view returns (bool);
    function lastUpdate() external view returns (uint256);
}

/**
 * @title LeverageStrategy (demo)
 * @notice Per-user isolated vault with automated leverage management
 *         - User deposits stay as vault balance (idle, earning no yield)
 *         - The owner supplies vault balance to Aave as collateral (moves from vaultBalance to suppliedToAave)
 *         - On bullish EMA signals: borrows stablecoin, buys BTC (simulated), increases position
 *         - On bearish signals: sells BTC (simulated), repays debt, deleverages; at 1.0x all debt is cleared
 *         - User can only withdraw from vaultBalance (must withdraw from Aave first if needed)
 *         - Tracks average BTC purchase price for portfolio management
 * @dev    Simulated swaps settle through MockAave's swap desk: buys spend the borrowed stablecoin, sales credit
 *         stablecoin and burn the vBTC that was sold. Purchased BTC is tracked in `btcPosition` only.
 */
contract LeverageStrategy {
    VaultBTC public immutable vaultBTC;
    MockAave public immutable aave;
    IOracleEMA public oracle;
    address public immutable owner;

    uint256 internal constant ONE_X_BPS = 10_000;
    /// @notice Prices older than this are rejected.
    uint256 public constant MAX_ORACLE_AGE = 1 days;
    /// @notice Minimum time between leverage increases.
    uint256 public constant REBALANCE_COOLDOWN = 1 hours;
    /// @notice A leverage increase must leave the Aave health factor at or above 1.5.
    uint256 public constant MIN_HEALTH_FACTOR = 1.5e18;

    enum Risk {
        Low,
        Medium,
        High
    }

    struct Config {
        uint16 maxBps; // 10000 = 1.0x, 15000 = 1.5x
        uint16 stepBps; // 1000 = 0.1x step
    }

    mapping(Risk => Config) public riskCfg;

    // Vault accounting
    uint256 public vaultBalance; // Idle balance in vault (not earning yield, can be withdrawn)
    uint256 public suppliedToAave; // Amount supplied to Aave as collateral (earning yield)
    uint256 public borrowedFromAave; // Stablecoin debt from Aave (8 decimals)
    uint256 public btcPosition; // Total BTC position (supplied + purchased with borrowed funds)

    // Portfolio tracking
    uint256 public totalBtcPurchased; // Total BTC bought with borrowed funds
    uint256 public totalUsdSpent; // Total USD spent on BTC purchases (8 decimals)
    uint256 public targetLeverageBps = 10_000; // starts at 1.0x

    Risk public risk;

    /// @notice Timestamp of the last leverage increase.
    uint256 public lastLeverageIncrease;

    event Deposit(address indexed owner, uint256 amount);
    event Withdraw(address indexed owner, uint256 amount);
    event SupplyToAave(uint256 amount);
    event WithdrawFromAave(uint256 amount);
    event BorrowAndBuy(uint256 borrowAmount, uint256 btcBought, uint256 price);
    event SellAndRepay(uint256 btcSold, uint256 repayAmount, uint256 price);
    event Rebalance(uint256 oldLevBps, uint256 newLevBps, int256 price, int8 signal);
    event RiskSet(Risk newRisk);
    event Skim(uint256 amount);

    modifier onlyOwner() {
        require(msg.sender == owner, "ONLY_OWNER");
        _;
    }

    constructor(VaultBTC _vbtc, MockAave _aave, IOracleEMA _oracle, address _owner, Risk _risk) {
        vaultBTC = _vbtc;
        aave = _aave;
        oracle = _oracle;
        owner = _owner;
        risk = _risk;
        // defaults
        riskCfg[Risk.Low] = Config({ maxBps: 11_000, stepBps: 500 }); // up to 1.1x, 0.05x steps
        riskCfg[Risk.Medium] = Config({ maxBps: 13_000, stepBps: 1000 }); // up to 1.3x, 0.1x steps
        riskCfg[Risk.High] = Config({ maxBps: 15_000, stepBps: 1000 }); // up to 1.5x, 0.1x steps
    }

    /// @notice Changes the risk tier. Delever below the new tier's cap first.
    function setRisk(Risk r) external onlyOwner {
        require(targetLeverageBps <= riskCfg[r].maxBps, "LEVERAGE_ABOVE_TIER");
        risk = r;
        emit RiskSet(r);
    }

    /**
     * @notice Deposit vBTC to vault (stays as vault balance, not immediately collateral)
     */
    function deposit(uint256 amount) external onlyOwner {
        require(amount > 0, "ZERO");
        vaultBalance += amount;
        require(vaultBTC.transferFrom(msg.sender, address(this), amount), "XFER_FAIL");
        emit Deposit(msg.sender, amount);
    }

    /**
     * @notice Withdraw vBTC from vault (only from free vault balance, not from Aave)
     */
    function withdraw(uint256 amount) external onlyOwner {
        require(amount > 0, "ZERO");
        require(vaultBalance >= amount, "INSUFFICIENT_VAULT_BALANCE");

        vaultBalance -= amount;
        require(vaultBTC.transfer(msg.sender, amount), "XFER_FAIL");
        emit Withdraw(msg.sender, amount);
    }

    /**
     * @notice Withdraw from Aave back to vault balance. Only without debt.
     */
    function withdrawFromAave(uint256 amount) external onlyOwner {
        require(amount > 0, "ZERO");
        require(suppliedToAave >= amount, "INSUFFICIENT_SUPPLIED");
        require(borrowedFromAave == 0, "MUST_REPAY_DEBT_FIRST");

        suppliedToAave -= amount;
        btcPosition -= amount;
        vaultBalance += amount;

        aave.withdraw(amount);
        emit WithdrawFromAave(amount);
    }

    /**
     * @notice Repay debt. Uses, in order: stablecoin credit, the BTC the debt bought (simulated), idle vBTC, and
     *         only then collateral from Aave. Sells at most what clears the debt at the oracle price; sold vBTC is
     *         burned. Once the debt is clear the vault is unlevered: target 1.0x, no purchased position left.
     * @param btcAmount Most BTC the owner is willing to sell
     */
    function repayDebt(uint256 btcAmount) external onlyOwner {
        require(btcAmount > 0, "ZERO");
        require(borrowedFromAave > 0, "NO_DEBT");
        require(vaultBalance + btcPosition >= btcAmount, "INSUFFICIENT_BTC");

        uint256 btcPrice = _price();
        uint256 repaid = _repayFromCredit();
        uint256 sell;

        if (borrowedFromAave > 0) {
            uint256 needed = _ceilDiv(borrowedFromAave * 1e8, btcPrice);
            sell = btcAmount < needed ? btcAmount : needed;

            uint256 purchased = btcPosition - suppliedToAave;
            uint256 fromPurchased = sell < purchased ? sell : purchased;
            uint256 rest = sell - fromPurchased;
            uint256 fromVault = rest < vaultBalance ? rest : vaultBalance;
            uint256 fromSupplied = rest - fromVault;

            // Effects. Purchased BTC and supplied collateral are part of btcPosition; idle balance is not.
            btcPosition -= fromPurchased + fromSupplied;
            vaultBalance -= fromVault;
            suppliedToAave -= fromSupplied;

            // Interactions: settle the simulated sale, repay, then release sold collateral and burn real vBTC.
            aave.mintStablecoin((sell * btcPrice) / 1e8);
            repaid += _repayFromCredit();
            if (fromSupplied > 0) aave.withdraw(fromSupplied);
            if (fromVault + fromSupplied > 0) vaultBTC.burn(fromVault + fromSupplied);
        }

        _settleIfDebtFree(btcPrice);
        emit SellAndRepay(sell, repaid, btcPrice);
    }

    /**
     * @notice Supply vault balance to Aave as collateral
     */
    function supplyToAave(uint256 amount) external onlyOwner {
        require(amount > 0, "ZERO");
        require(vaultBalance >= amount, "INSUFFICIENT_VAULT_BALANCE");

        vaultBalance -= amount;
        suppliedToAave += amount;
        btcPosition += amount;

        vaultBTC.approve(address(aave), amount);
        aave.supply(amount);
        emit SupplyToAave(amount);
    }

    /// @notice Credits vBTC sent to the vault directly (outside deposit) to the idle balance.
    function skim() external onlyOwner {
        uint256 held = vaultBTC.balanceOf(address(this));
        require(held > vaultBalance, "NOTHING_TO_SKIM");
        uint256 excess = held - vaultBalance;
        vaultBalance += excess;
        emit Skim(excess);
    }

    function _clamp(uint256 x, uint256 lo, uint256 hi) internal pure returns (uint256) {
        if (x < lo) return lo;
        if (x > hi) return hi;
        return x;
    }

    /**
     * @notice Rebalance strategy based on EMA signals. Callable by anyone (keepers).
     *         Bullish: borrow stablecoin, buy BTC, step leverage up (at most once per REBALANCE_COOLDOWN, and only
     *         while the health factor stays above MIN_HEALTH_FACTOR).
     *         Bearish: sell BTC, repay debt, step leverage down (no cooldown: reducing risk is never delayed).
     */
    function rebalance() external {
        require(suppliedToAave > 0, "NO_COLLATERAL");

        uint256 btcPrice = _price();
        int8 signal = oracle.getSignal();
        uint256 old = targetLeverageBps;
        Config memory cfg = riskCfg[risk];

        if (signal > 0 && targetLeverageBps < cfg.maxBps) {
            require(block.timestamp >= lastLeverageIncrease + REBALANCE_COOLDOWN, "REBALANCE_COOLDOWN");
            lastLeverageIncrease = block.timestamp;
            targetLeverageBps = _clamp(old + cfg.stepBps, ONE_X_BPS, cfg.maxBps);
            _borrowAndBuy(btcPrice);
        } else if (signal < 0 && targetLeverageBps > ONE_X_BPS) {
            uint256 next = old > cfg.stepBps ? old - cfg.stepBps : ONE_X_BPS;
            targetLeverageBps = _clamp(next, ONE_X_BPS, cfg.maxBps);
            _sellAndRepay(btcPrice);
        }

        emit Rebalance(old, targetLeverageBps, int256(btcPrice), signal);
    }

    /**
     * @notice Borrow stablecoin from Aave and simulate buying BTC
     */
    function _borrowAndBuy(uint256 btcPrice) internal {
        uint256 targetPosition = (suppliedToAave * targetLeverageBps) / ONE_X_BPS;
        if (targetPosition <= btcPosition) return;

        uint256 additionalBtcNeeded = targetPosition - btcPosition;
        uint256 borrowAmount = (additionalBtcNeeded * btcPrice) / 1e8;
        if (borrowAmount == 0) return;

        uint256 newDebt = borrowedFromAave + borrowAmount;
        require(aave.healthFactorFor(suppliedToAave, newDebt) >= MIN_HEALTH_FACTOR, "HEALTH_FLOOR");

        borrowedFromAave = newDebt;
        btcPosition += additionalBtcNeeded;
        totalBtcPurchased += additionalBtcNeeded;
        totalUsdSpent += borrowAmount;

        aave.borrow(borrowAmount);
        aave.spendStablecoin(borrowAmount); // simulated buy
        emit BorrowAndBuy(borrowAmount, additionalBtcNeeded, btcPrice);
    }

    /**
     * @notice Sell purchased BTC down to the target and repay debt. At 1.0x, also sell collateral to clear any
     *         debt left after a price drop, so a 1.0x vault never carries debt.
     */
    function _sellAndRepay(uint256 btcPrice) internal {
        uint256 targetPosition = (suppliedToAave * targetLeverageBps) / ONE_X_BPS;
        if (btcPosition > targetPosition) {
            // targetPosition >= suppliedToAave, so this only sells purchased (simulated) BTC.
            uint256 btcToSell = btcPosition - targetPosition;
            uint256 proceeds = (btcToSell * btcPrice) / 1e8;
            btcPosition -= btcToSell;
            aave.mintStablecoin(proceeds); // simulated sale
            uint256 repaid = _repayFromCredit();
            emit SellAndRepay(btcToSell, repaid, btcPrice);
        }

        if (targetLeverageBps == ONE_X_BPS && borrowedFromAave > 0) {
            uint256 sell = _ceilDiv(borrowedFromAave * 1e8, btcPrice);
            require(sell <= suppliedToAave, "INSOLVENT");
            uint256 proceeds = (sell * btcPrice) / 1e8;
            suppliedToAave -= sell;
            btcPosition -= sell;
            aave.mintStablecoin(proceeds); // simulated sale of collateral
            uint256 repaid = _repayFromCredit();
            aave.withdraw(sell);
            vaultBTC.burn(sell);
            emit SellAndRepay(sell, repaid, btcPrice);
        }

        _settleIfDebtFree(btcPrice);
    }

    /**
     * @dev Once a vault owes nothing it is unlevered: purchased (simulated) BTC left over, which is profit when the
     *      price rose, is sold into stablecoin credit that offsets future debt, and the target returns to 1.0x.
     *      Keeps the invariant: no debt => btcPosition == suppliedToAave and targetLeverageBps == 1.0x.
     */
    function _settleIfDebtFree(uint256 btcPrice) internal {
        if (borrowedFromAave > 0) return;
        if (btcPosition > suppliedToAave) {
            uint256 leftover = btcPosition - suppliedToAave;
            btcPosition = suppliedToAave;
            aave.mintStablecoin((leftover * btcPrice) / 1e8);
            emit SellAndRepay(leftover, 0, btcPrice);
        }
        targetLeverageBps = ONE_X_BPS;
    }

    /// @dev Repays as much debt as the vault's stablecoin credit covers.
    function _repayFromCredit() internal returns (uint256 repaid) {
        uint256 credit = aave.stablecoinBalance(address(this));
        repaid = credit > borrowedFromAave ? borrowedFromAave : credit;
        if (repaid == 0) return 0;
        borrowedFromAave -= repaid;
        aave.repay(repaid);
    }

    /// @dev Oracle price, rejecting non-positive and stale values.
    function _price() internal view returns (uint256) {
        (int256 price,,,) = oracle.get();
        require(price > 0, "INVALID_PRICE");
        require(block.timestamp - oracle.lastUpdate() <= MAX_ORACLE_AGE, "STALE_PRICE");
        return uint256(price);
    }

    function _ceilDiv(uint256 a, uint256 b) internal pure returns (uint256) {
        return a == 0 ? 0 : (a - 1) / b + 1;
    }

    /**
     * @notice Get current leverage in basis points
     */
    function currentLeverageBps() external view returns (uint256) {
        if (suppliedToAave == 0) return 0;
        return (btcPosition * 10_000) / suppliedToAave;
    }

    /**
     * @notice Get average BTC purchase price
     */
    function averageBtcPrice() external view returns (uint256) {
        if (totalBtcPurchased == 0) return 0;
        return (totalUsdSpent * 1e8) / totalBtcPurchased;
    }

    /**
     * @notice Get vault state
     */
    function getVaultState()
        external
        view
        returns (
            uint256 _vaultBalance,
            uint256 _suppliedToAave,
            uint256 _borrowedFromAave,
            uint256 _btcPosition,
            uint256 _targetLeverageBps,
            uint256 _currentLeverageBps,
            uint256 _avgBtcPrice,
            Risk _risk
        )
    {
        _vaultBalance = vaultBalance;
        _suppliedToAave = suppliedToAave;
        _borrowedFromAave = borrowedFromAave;
        _btcPosition = btcPosition;
        _targetLeverageBps = targetLeverageBps;
        _currentLeverageBps = suppliedToAave > 0 ? (btcPosition * 10_000) / suppliedToAave : 0;
        _avgBtcPrice = totalBtcPurchased > 0 ? (totalUsdSpent * 1e8) / totalBtcPurchased : 0;
        _risk = risk;
    }
}
