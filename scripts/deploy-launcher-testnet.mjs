// Deploy SealedLauncherFactory to BNB Chain Testnet (97), then create one
// sample Launcher THROUGH the official Pool Launch Portal newLauncher().
// Usage: KEY_FILE=/path/to/key node scripts/deploy-launcher-testnet.mjs
// Key is read from env/file only, never printed. Testnet wallet only.
import { readFileSync } from 'node:fs';
import solc from 'solc';
import { ethers } from 'ethers';
const RPC = process.env.BSC_TESTNET_RPC || 'https://bsc-testnet-rpc.publicnode.com';
const PORTAL = '0x000042108465206185A077Edc3F3fd2b49060000';
let key = process.env.PRIVATE_KEY;
if (!key && process.env.KEY_FILE) key = readFileSync(process.env.KEY_FILE, 'utf8').trim();
if (!key) { console.error('Set PRIVATE_KEY or KEY_FILE'); process.exit(1); }
if (!key.startsWith('0x')) key = '0x' + key;
const source = readFileSync(new URL('../contracts/SealedLauncher.sol', import.meta.url), 'utf8');
const out = JSON.parse(solc.compile(JSON.stringify({
  language: 'Solidity', sources: { 'SealedLauncher.sol': { content: source } },
  settings: { optimizer: { enabled: true, runs: 200 }, outputSelection: { '*': { '*': ['abi', 'evm.bytecode'] } } },
})));
if (out.errors?.some(e => e.severity === 'error')) { console.error(out.errors.map(e => e.formattedMessage).join('\n')); process.exit(1); }
const compiled = out.contracts['SealedLauncher.sol'];
const provider = new ethers.JsonRpcProvider(RPC, 97);
if ((await provider.getNetwork()).chainId !== 97n) { console.error('Wrong chain'); process.exit(1); }
const wallet = new ethers.Wallet(key, provider);
console.log('Deployer:', wallet.address, 'Balance:', ethers.formatEther(await provider.getBalance(wallet.address)), 'tBNB');
const f = compiled.SealedLauncherFactory;
const factory = await new ethers.ContractFactory(f.abi, f.evm.bytecode.object, wallet).deploy();
await factory.waitForDeployment();
const factoryAddr = await factory.getAddress();
console.log('SealedLauncherFactory:', factoryAddr, 'spec:', await factory.factorySpecVersion());
const now = Math.floor(Date.now() / 1000);
const coder = ethers.AbiCoder.defaultAbiCoder();
const data = coder.encode(
  ['tuple(string,string,string,uint256,uint256,uint256,uint256,uint256)'],
  [['Blind Launch Demo', 'BLIND', '', 3n, ethers.parseEther('0.01'), ethers.parseEther('0.1'), BigInt(now + 86400), BigInt(now + 172800)]]);
const portal = new ethers.Contract(PORTAL, ['function newLauncher(address,bytes) payable returns (address)'], wallet);
const tx = await portal.newLauncher(factoryAddr, data);
const receipt = await tx.wait();
console.log('Portal.newLauncher tx:', receipt.hash, 'status:', receipt.status);
console.log(JSON.stringify({ chainId: 97, factory: factoryAddr, tx: receipt.hash }));
