require("@nomicfoundation/hardhat-toolbox");

/**
 * Hardhat yapılandırması.
 *
 * localhost : `npx hardhat node` ile açılan yerel Ethereum ağı.
 *             chainId 31337, hesaplar kilitli değil, ücretsiz ve anında.
 *             Demo burada çalışacak.
 *
 * sepolia   : gerçek bir test ağı. Sunum öncesi TEK bir çapalama işlemi
 *             gönderip Etherscan bağlantısını slayta koymak için.
 *             Faucet'ten ücretsiz test ETH almanız gerekir.
 *             Kullanmayacaksanız .env'deki iki satırı boş bırakın.
 */
module.exports = {
  solidity: {
    version: "0.8.24",
    settings: {
      optimizer: { enabled: true, runs: 200 },
    },
  },
  networks: {
    localhost: {
      url: "http://127.0.0.1:8545",
      chainId: 31337,
    },
    sepolia: {
      url: process.env.SEPOLIA_RPC_URL || "",
      accounts: process.env.SEPOLIA_PRIVATE_KEY
        ? [process.env.SEPOLIA_PRIVATE_KEY]
        : [],
    },
  },
};
