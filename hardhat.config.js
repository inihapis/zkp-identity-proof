require("dotenv").config();
require("@nomicfoundation/hardhat-ethers");
require("@nomicfoundation/hardhat-verify");
// import "@nomicfoundation/hardhat-verify";

const {
  PRIVATE_KEY,
  POLYGON_AMOY_RPC,
  POLYGON_MAINNET_RPC,
  POLYGONSCAN_API_KEY,
} = process.env;

module.exports = {
  solidity: "0.8.20",
  networks: {
    polygonAmoy: {
      url: POLYGON_AMOY_RPC || "",
      accounts: PRIVATE_KEY ? [PRIVATE_KEY] : [],
    },
    sepolia: {
      url: process.env.SEPOLIA_RPC_URL || "",
      accounts: PRIVATE_KEY ? [PRIVATE_KEY] : [],
      chainId: 11155111,
    },
    polygonMainnet: {
      url: POLYGON_MAINNET_RPC || "",
      accounts: PRIVATE_KEY ? [PRIVATE_KEY] : [],
      chainId: 137,
    },
  },
  etherscan: {
    apiKey: process.env.ETHERSCAN_API_KEY || POLYGONSCAN_API_KEY || "",
  },
};
