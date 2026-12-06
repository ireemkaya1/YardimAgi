/**
 * Kontratı zincire kurar ve adresini yazdırır.
 *
 *   npx hardhat run scripts/deploy.js --network localhost
 *
 * Çıktıdaki adresi backend/.env dosyasındaki CHAIN_CONTRACT_ADDRESS
 * satırına yazın.
 *
 * DİKKAT: `npx hardhat node` her yeniden başlatıldığında zincir sıfırlanır
 * ve kontratı yeniden kurmanız gerekir; adres de değişir. Demo sırasında
 * düğümü kapatmayın.
 */
const { ethers } = require("hardhat");

async function main() {
  const [kuran] = await ethers.getSigners();
  const ag = await ethers.provider.getNetwork();

  console.log("Ağ        :", ag.name, "(chainId", ag.chainId.toString() + ")");
  console.log("Kuran     :", kuran.address);

  const fabrika = await ethers.getContractFactory("YardimAgiAnchor");
  const kontrat = await fabrika.deploy();
  await kontrat.waitForDeployment();

  const adres = await kontrat.getAddress();
  console.log("");
  console.log("KONTRAT ADRESI:", adres);
  console.log("");
  console.log("backend/.env dosyanıza yazın:");
  console.log("  CHAIN_RPC_URL=http://127.0.0.1:8545");
  console.log("  CHAIN_CONTRACT_ADDRESS=" + adres);
}

main().catch((hata) => {
  console.error(hata);
  process.exitCode = 1;
});
