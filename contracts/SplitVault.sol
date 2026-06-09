// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "./interfaces/IOpenFourVault.sol";
import "./interfaces/IOpenFourModuleSchema.sol";
import "./interfaces/ITagDescriptor.sol";

/// @title SplitVault — 多地址比例分配金库
/// @notice 按预设比例将税分配到多个接收地址
contract SplitVault is IOpenFourVault, IOpenFourModuleSchema, ITagDescriptor {
    struct SplitConfig {
        address[] recipients;   // 接收地址列表
        uint16[] shares;        // 分配比例(bps)，总和=10000
    }

    mapping(address => SplitConfig) internal _configs;
    mapping(address => uint256) internal _accumulated;
    address internal _fourCore;

    uint256 internal constant BPS_BASE = 10000;

    modifier onlyCore() { require(msg.sender == _fourCore, "!core"); _; }
    error AlreadyInitialized();

    function init(address token, address fourCore, bytes calldata params, string calldata) external {
        if (address(_fourCore) != address(0)) revert AlreadyInitialized();
        _fourCore = fourCore;
        SplitConfig memory cfg = abi.decode(params, (SplitConfig));
        require(cfg.recipients.length == cfg.shares.length, "length mismatch");
        uint256 total;
        for (uint256 i = 0; i < cfg.shares.length; i++) total += cfg.shares[i];
        require(total == BPS_BASE, "shares != 100%");
        _configs[token] = cfg;
    }

    function onBuy(address, uint256, uint256 payment, uint256, bytes calldata) external onlyCore {
        _splitAndForward(msg.sender, payment);
    }

    function onSell(address, uint256, uint256 payment, uint256, bytes calldata) external onlyCore {
        _splitAndForward(msg.sender, payment);
    }

    function vaultBalance() external view returns (uint256) {
        return _accumulated[msg.sender];
    }

    function _splitAndForward(address token, uint256 amount) internal {
        SplitConfig storage cfg = _configs[token];
        if (cfg.recipients.length == 0) {
            _accumulated[token] += amount;
            return;
        }
        for (uint256 i = 0; i < cfg.recipients.length; i++) {
            uint256 share = amount * cfg.shares[i] / BPS_BASE;
            if (share > 0 && cfg.recipients[i] != address(0)) {
                payable(cfg.recipients[i]).transfer(share);
            }
        }
    }

    function getInitParams() external pure returns (bytes memory) {
        address[] memory recipients = new address[](2);
        recipients[0] = address(0);
        recipients[1] = address(0);
        uint16[] memory shares = new uint16[](2);
        shares[0] = 5000;
        shares[1] = 5000;
        return abi.encode(SplitConfig({recipients: recipients, shares: shares}));
    }

    function moduleEncodeSchema() external pure returns (ModuleEncodeSchema memory) {
        ParamDescriptor[] memory params = new ParamDescriptor[](2);
        params[0] = ParamDescriptor("recipients", "接收地址列表", "按比例接收税的地址数组", "address[]", false, bytes32(0), bytes32(0), bytes32(0));
        params[1] = ParamDescriptor("shares", "分配比例(bps)", "每个地址的分配比例，总和=10000", "uint16[]", false, bytes32(0), bytes32(0), bytes32(0));
        return ModuleEncodeSchema(1, "module.vault.split", params);
    }

    function descriptor() external pure returns (bytes8 tagId, string memory tag, string memory version) {
        tagId = bytes8(keccak256(bytes("module.vault.split")));
        tag = "module.vault.split";
        version = "v1.0.0";
    }
}
