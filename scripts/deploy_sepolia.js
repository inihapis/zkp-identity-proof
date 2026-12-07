const hre = require("hardhat");

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  const secondAdmin = process.env.ADMIN2_ADDRESS || "0x425Be4A6B2AC837Aa2452213fCfDb7C4832cFcFd";

  console.log("Deploying with account:", deployer.address);
  console.log("Second Admin:", secondAdmin);

  const Verifier = await hre.ethers.getContractFactory("contracts/IdentityMerkleVerifier.sol:Groth16Verifier");
  const verifier = await Verifier.deploy();
  await verifier.waitForDeployment();
  const verifierAddress = await verifier.getAddress();
  console.log("IdentityMerkleVerifier deployed to:", verifierAddress);

  const ZKP = await hre.ethers.getContractFactory("IdentityMerkleZKP");
  const zkp = await ZKP.deploy(verifierAddress, secondAdmin);
  await zkp.waitForDeployment();
  const zkpAddress = await zkp.getAddress();
  console.log("IdentityMerkleZKP deployed to:", zkpAddress);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
