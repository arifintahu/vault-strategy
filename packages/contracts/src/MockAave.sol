// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "./VaultBTC.sol";

interface IPriceSource {
    function get() external view returns (int256 price, int256 ema20, int256 ema50, int256 ema200);
}

/**
 * @title MockAave (demo)
 * @notice Simplified Aave-like lending pool for demonstration.
 *         Supports supply, withdraw, borrow and repay. Collateral is valued at the oracle price, never a
 *         caller-supplied one. The stablecoin is an internal balance: strategies registered by the factory can
 *         spend it on simulated BTC buys and credit it from simulated BTC sales.
 */
contract MockAave {
    VaultBTC public immutable vaultBTC;
    IPriceSource public immutable oracle;
    address public immutable owner;

    // Mock stablecoin balances (8 decimals to match vBTC)
    mapping(address => uint256) public stablecoinBalance;

    // User deposits (collateral)
    mapping(address => uint256) public supplied;

    // User borrows (debt)
    mapping(address => uint256) public borrowed;

    // Simple interest rates (in basis points, 10000 = 100%)
    uint256 public supplyAPR = 300; // 3% APR for suppliers
    uint256 public borrowAPR = 500; // 5% APR for borrowers

    // Collateral factor: 75% (can borrow up to 75% of collateral value)
    uint256 public constant COLLATERAL_FACTOR = 7500; // in bps
    uint256 public constant LIQUIDATION_THRESHOLD = 8000; // 80%

    /// @notice StrategyFactory allowed to register strategies (set once by the owner).
    address public factory;
    /// @notice Vaults created by the factory; only they can use the simulated swap desk.
    mapping(address => bool) public isStrategy;

    event Supply(address indexed user, uint256 amount);
    event Withdraw(address indexed user, uint256 amount);
    event Borrow(address indexed user, uint256 amount);
    event Repay(address indexed user, uint256 amount);
    event FactorySet(address factory);
    event StrategyRegistered(address indexed strategy);

    constructor(VaultBTC _vbtc, IPriceSource _oracle) {
        vaultBTC = _vbtc;
        oracle = _oracle;
        owner = msg.sender;
    }

    /// @notice Sets the factory that registers strategies. Write-once.
    function setFactory(address _factory) external {
        require(msg.sender == owner, "ONLY_OWNER");
        require(factory == address(0), "FACTORY_SET");
        require(_factory != address(0), "ZERO_ADDRESS");
        factory = _factory;
        emit FactorySet(_factory);
    }

    /// @notice Called by the factory for every vault it deploys.
    function registerStrategy(address strategy) external {
        require(msg.sender == factory, "ONLY_FACTORY");
        isStrategy[strategy] = true;
        emit StrategyRegistered(strategy);
    }

    /**
     * @notice Supply vBTC as collateral to earn interest
     * @param amount Amount of vBTC to supply
     */
    function supply(uint256 amount) external {
        require(amount > 0, "ZERO");
        require(vaultBTC.transferFrom(msg.sender, address(this), amount), "XFER_FAIL");

        supplied[msg.sender] += amount;
        emit Supply(msg.sender, amount);
    }

    /**
     * @notice Withdraw supplied vBTC collateral. The remaining position must stay above the liquidation threshold.
     * @param amount Amount of vBTC to withdraw
     */
    function withdraw(uint256 amount) external {
        require(amount > 0 && supplied[msg.sender] >= amount, "AMT_INV");

        uint256 newSupplied = supplied[msg.sender] - amount;
        require(_isHealthy(newSupplied, borrowed[msg.sender], _price()), "UNHEALTHY");

        supplied[msg.sender] = newSupplied;
        require(vaultBTC.transfer(msg.sender, amount), "XFER_FAIL");

        emit Withdraw(msg.sender, amount);
    }

    /**
     * @notice Borrow stablecoin against vBTC collateral, up to 75% of its value at the oracle price
     * @param amount Amount of stablecoin to borrow (8 decimals)
     */
    function borrow(uint256 amount) external {
        require(amount > 0, "ZERO");
        require(supplied[msg.sender] > 0, "NO_COLLATERAL");

        uint256 newBorrowed = borrowed[msg.sender] + amount;
        uint256 collateralValue = (supplied[msg.sender] * _price()) / 1e8;
        uint256 maxBorrow = (collateralValue * COLLATERAL_FACTOR) / 10_000;
        require(newBorrowed <= maxBorrow, "BORROW_LIMIT");

        borrowed[msg.sender] = newBorrowed;
        stablecoinBalance[msg.sender] += amount;

        emit Borrow(msg.sender, amount);
    }

    /**
     * @notice Repay borrowed stablecoin
     * @param amount Amount of stablecoin to repay (8 decimals)
     */
    function repay(uint256 amount) external {
        require(amount > 0 && borrowed[msg.sender] >= amount, "AMT_INV");
        require(stablecoinBalance[msg.sender] >= amount, "BAL_LOW");

        borrowed[msg.sender] -= amount;
        stablecoinBalance[msg.sender] -= amount;

        emit Repay(msg.sender, amount);
    }

    /**
     * @notice Account data valued at the oracle price. Health factor is 1e18-scaled; max uint without debt.
     */
    function getUserAccountData(address user)
        external
        view
        returns (uint256 totalSupplied, uint256 totalBorrowed, uint256 availableToBorrow, uint256 healthFactor)
    {
        totalSupplied = supplied[user];
        totalBorrowed = borrowed[user];
        uint256 price = _price();
        uint256 collateralValue = (totalSupplied * price) / 1e8;

        uint256 maxBorrow = (collateralValue * COLLATERAL_FACTOR) / 10_000;
        availableToBorrow = maxBorrow > totalBorrowed ? maxBorrow - totalBorrowed : 0;
        healthFactor = _healthFactor(totalSupplied, totalBorrowed, price);
    }

    /// @notice Health factor (1e18 = liquidation threshold) for a collateral/debt pair at `price`.
    function healthFactorFor(uint256 collateral, uint256 debt) external view returns (uint256) {
        return _healthFactor(collateral, debt, _price());
    }

    // --- Simulated swap desk (registered strategies only) ---

    /// @notice Debits stablecoin spent on a simulated BTC buy.
    function spendStablecoin(uint256 amount) external {
        require(isStrategy[msg.sender], "ONLY_STRATEGY");
        require(stablecoinBalance[msg.sender] >= amount, "BAL_LOW");
        stablecoinBalance[msg.sender] -= amount;
    }

    /// @notice Credits stablecoin received from a simulated BTC sale. The strategy burns or drops the BTC it sold.
    function mintStablecoin(uint256 amount) external {
        require(isStrategy[msg.sender], "ONLY_STRATEGY");
        stablecoinBalance[msg.sender] += amount;
    }

    function _price() internal view returns (uint256) {
        (int256 price,,,) = oracle.get();
        require(price > 0, "INVALID_PRICE");
        return uint256(price);
    }

    function _healthFactor(uint256 collateral, uint256 debt, uint256 price) internal pure returns (uint256) {
        if (debt == 0) return type(uint256).max;
        uint256 liquidationValue = (((collateral * price) / 1e8) * LIQUIDATION_THRESHOLD) / 10_000;
        return (liquidationValue * 1e18) / debt;
    }

    function _isHealthy(uint256 collateral, uint256 debt, uint256 price) internal pure returns (bool) {
        return _healthFactor(collateral, debt, price) >= 1e18;
    }
}
